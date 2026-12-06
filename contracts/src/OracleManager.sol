// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AegisAccess, Roles, IOracleManager, IClaimSettlement} from "./interfaces/IAegis.sol";

/// @title OracleManager
/// @notice Controlled (SIMULATED) event-oracle adapter with an explicit state machine:
///   Registered -> Reported -> Finalized
///                    |-> Disputed -> Finalized | Voided
///   Registered -> Voided   (no report by deadline + grace, or emergency void)
///   Finalized and Voided are terminal.
/// @dev TRUST MODEL: the REPORTER is a trusted party. This contract does NOT provide independent real-world
///      verification. The dispute window delays damage from a wrong report; it does not remove the trust.
///      The interface is shaped so an independent oracle network adapter can replace the reporter later (PLANNED).
contract OracleManager is AegisAccess, IOracleManager {
    uint64 public disputeWindow; // seconds
    uint64 public voidGrace;     // seconds after reportDeadline before anyone may void
    address public settlement;   // ClaimSettlement: books pool accounting atomically with finality (set once)
    uint256 public unresolvedReports; // events in Reported/Disputed; LP withdrawals are frozen while > 0

    mapping(bytes32 => EventInfo) private _events;
    bytes32[] private _eventIds;

    event EventRegistered(bytes32 indexed eventId, uint64 startTime, uint64 reportDeadline);
    event OutcomeReported(bytes32 indexed eventId, address indexed reporter, bool triggered, uint256 observedValue, uint64 disputeEnd);
    event EventDisputed(bytes32 indexed eventId, address indexed disputer);
    event DisputeResolved(bytes32 indexed eventId, bool triggered, bool voided);
    event EventFinalized(bytes32 indexed eventId, bool triggered);
    event EventVoided(bytes32 indexed eventId, string reason);
    event WindowsUpdated(uint64 disputeWindow, uint64 voidGrace);

    error EventExists();
    error InvalidTimes();
    error WrongStatus(Status current);
    error EventNotStarted();
    error ReportDeadlinePassed();
    error DisputeWindowClosed();
    error DisputeWindowOpen();
    error TooEarlyToVoid();
    error InvalidWindows();
    error SettlementAlreadySet();

    constructor(address treasury_, uint64 disputeWindow_, uint64 voidGrace_) AegisAccess(treasury_) {
        _setWindows(disputeWindow_, voidGrace_);
    }

    // ───── views ─────
    function getEvent(bytes32 eventId) external view returns (EventInfo memory) {
        return _events[eventId];
    }

    function status(bytes32 eventId) external view returns (Status) {
        return _events[eventId].status;
    }

    function eventCount() external view returns (uint256) {
        return _eventIds.length;
    }

    function eventIdAt(uint256 i) external view returns (bytes32) {
        return _eventIds[i];
    }

    // ───── lifecycle ─────

    function registerEvent(bytes32 eventId, uint64 startTime, uint64 reportDeadline)
        external
        onlyAegisRole(Roles.EVENT_ADMIN)
        whenOperational
    {
        if (_events[eventId].status != Status.None) revert EventExists();
        if (startTime <= block.timestamp || reportDeadline <= startTime) revert InvalidTimes();
        EventInfo storage e = _events[eventId];
        e.status = Status.Registered;
        e.startTime = startTime;
        e.reportDeadline = reportDeadline;
        _eventIds.push(eventId);
        emit EventRegistered(eventId, startTime, reportDeadline);
    }

    /// @notice One report per event. Rejected before the event starts or after the deadline.
    function submitReport(bytes32 eventId, bool triggered, uint256 observedValue)
        external
        onlyAegisRole(Roles.REPORTER)
        whenOperational
    {
        EventInfo storage e = _events[eventId];
        if (e.status != Status.Registered) revert WrongStatus(e.status);
        if (block.timestamp < e.startTime) revert EventNotStarted();
        if (block.timestamp > e.reportDeadline) revert ReportDeadlinePassed();
        e.status = Status.Reported;
        e.triggered = triggered;
        e.observedValue = observedValue;
        e.reporter = msg.sender;
        e.disputeEnd = uint64(block.timestamp) + disputeWindow;
        unresolvedReports++;
        emit OutcomeReported(eventId, msg.sender, triggered, observedValue, e.disputeEnd);
    }

    function dispute(bytes32 eventId) external onlyAegisRole(Roles.DISPUTER) {
        EventInfo storage e = _events[eventId];
        if (e.status != Status.Reported) revert WrongStatus(e.status);
        if (block.timestamp >= e.disputeEnd) revert DisputeWindowClosed();
        e.status = Status.Disputed;
        emit EventDisputed(eventId, msg.sender);
    }

    /// @notice Resolver (a timelock in production) decides a disputed event.
    function resolveDispute(bytes32 eventId, bool triggered, bool voidEvent) external onlyAegisRole(Roles.RESOLVER) {
        EventInfo storage e = _events[eventId];
        if (e.status != Status.Disputed) revert WrongStatus(e.status);
        if (voidEvent) {
            e.status = Status.Voided;
            emit EventVoided(eventId, "dispute");
        } else {
            e.status = Status.Finalized;
            e.triggered = triggered;
            emit EventFinalized(eventId, triggered);
        }
        unresolvedReports--;
        emit DisputeResolved(eventId, triggered, voidEvent);
        _account(eventId);
    }

    /// @notice Permissionless once the dispute window has passed with no dispute. Blocked while paused so a
    ///         guardian can stop a suspicious report from finalizing.
    function finalize(bytes32 eventId) external whenOperational {
        EventInfo storage e = _events[eventId];
        if (e.status != Status.Reported) revert WrongStatus(e.status);
        if (block.timestamp < e.disputeEnd) revert DisputeWindowOpen();
        e.status = Status.Finalized;
        unresolvedReports--;
        emit EventFinalized(eventId, e.triggered);
        _account(eventId);
    }

    /// @notice Oracle-failure path: no report by deadline + grace => void => premiums refunded.
    function voidIfUnreported(bytes32 eventId) external {
        EventInfo storage e = _events[eventId];
        if (e.status != Status.Registered) revert WrongStatus(e.status);
        if (block.timestamp <= e.reportDeadline + voidGrace) revert TooEarlyToVoid();
        e.status = Status.Voided;
        emit EventVoided(eventId, "unreported");
        _account(eventId);
    }

    /// @notice Guardian can void any NOT-yet-final event (safe direction: refunds, never payouts).
    function emergencyVoid(bytes32 eventId) external onlyAegisRole(Roles.GUARDIAN) {
        EventInfo storage e = _events[eventId];
        if (e.status == Status.None || e.status == Status.Finalized || e.status == Status.Voided) {
            revert WrongStatus(e.status);
        }
        if (e.status == Status.Reported || e.status == Status.Disputed) unresolvedReports--;
        e.status = Status.Voided;
        emit EventVoided(eventId, "emergency");
        _account(eventId);
    }

    /// @notice One-time wiring (ClaimSettlement is deployed after this contract).
    function setSettlement(address settlement_) external onlyAegisRole(Roles.PARAM_ADMIN) {
        if (settlement != address(0)) revert SettlementAlreadySet();
        if (settlement_ == address(0)) revert ZeroAddress();
        settlement = settlement_;
    }

    /// @dev Pool accounting is booked in the SAME transaction that makes the outcome final, so no LP can exit
    ///      at a stale NAV between finality and accounting. Hard call on purpose (no try/catch).
    function _account(bytes32 eventId) internal {
        if (settlement != address(0)) IClaimSettlement(settlement).finalizeAccounting(eventId);
    }

    function setWindows(uint64 disputeWindow_, uint64 voidGrace_) external onlyAegisRole(Roles.PARAM_ADMIN) {
        _setWindows(disputeWindow_, voidGrace_);
    }

    function _setWindows(uint64 d, uint64 g) internal {
        if (d > 7 days || g > 30 days) revert InvalidWindows();
        disputeWindow = d;
        voidGrace = g;
        emit WindowsUpdated(d, g);
    }
}
