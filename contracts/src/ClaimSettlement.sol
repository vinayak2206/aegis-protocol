// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {AegisAccess, IOracleManager, IRiskPool, IPolicyManager} from "./interfaces/IAegis.sol";

/// @title ClaimSettlement
/// @notice Permissionless, pull-based settlement. One call settles ONE policy (no loops => no DoS by a bad recipient).
///         Funds always go to the policy holder, regardless of who calls. No admin approval of claims exists.
contract ClaimSettlement is AegisAccess, ReentrancyGuard {
    IOracleManager public immutable oracle;
    IRiskPool public immutable pool;
    IPolicyManager public immutable policies;

    mapping(bytes32 => bool) public accounted;

    event EventAccounted(bytes32 indexed eventId, IRiskPool.Resolution resolution);
    event ClaimPaid(uint256 indexed policyId, address indexed holder, uint256 amount, address indexed caller);
    event PolicyLapsed(uint256 indexed policyId);
    event PremiumRefunded(uint256 indexed policyId, address indexed holder, uint256 amount);

    error EventNotFinal(IOracleManager.Status current);
    error PolicyNotActive();
    error UnknownPolicy();

    constructor(address treasury_, IOracleManager oracle_, IRiskPool pool_, IPolicyManager policies_)
        AegisAccess(treasury_)
    {
        oracle = oracle_;
        pool = pool_;
        policies = policies_;
    }

    /// @notice Idempotent O(1) accounting step; permissionless.
    function finalizeAccounting(bytes32 eventId) public {
        if (accounted[eventId]) return;
        IOracleManager.EventInfo memory ev = oracle.getEvent(eventId);
        IRiskPool.Resolution r;
        if (ev.status == IOracleManager.Status.Finalized) {
            r = ev.triggered ? IRiskPool.Resolution.Triggered : IRiskPool.Resolution.NotTriggered;
        } else if (ev.status == IOracleManager.Status.Voided) {
            r = IRiskPool.Resolution.Voided;
        } else {
            revert EventNotFinal(ev.status);
        }
        accounted[eventId] = true;
        pool.onEventResolved(eventId, r);
        emit EventAccounted(eventId, r);
    }

    /// @notice Settle one policy. Checks-effects-interactions: status is changed BEFORE funds move.
    function settle(uint256 policyId) external nonReentrant {
        IPolicyManager.Policy memory p = policies.getPolicy(policyId);
        if (p.holder == address(0)) revert UnknownPolicy();
        if (p.status != IPolicyManager.PolicyStatus.Active) revert PolicyNotActive();

        finalizeAccounting(p.eventId);
        IOracleManager.EventInfo memory ev = oracle.getEvent(p.eventId);

        if (ev.status == IOracleManager.Status.Voided) {
            policies.markSettled(policyId, IPolicyManager.PolicyStatus.Refunded);
            pool.refund(p.holder, p.netPremium);
            emit PremiumRefunded(policyId, p.holder, p.netPremium);
        } else if (ev.triggered) {
            policies.markSettled(policyId, IPolicyManager.PolicyStatus.Paid);
            pool.payout(p.holder, p.coverage);
            emit ClaimPaid(policyId, p.holder, p.coverage, msg.sender);
        } else {
            policies.markSettled(policyId, IPolicyManager.PolicyStatus.Lapsed);
            emit PolicyLapsed(policyId);
        }
    }
}
