// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title Roles
/// @notice Single source of role identifiers. All roles are stored in AegisTreasury.
library Roles {
    bytes32 internal constant GUARDIAN = keccak256("AEGIS_GUARDIAN");           // pause + emergency void (cannot unpause)
    bytes32 internal constant PARAM_ADMIN = keccak256("AEGIS_PARAM_ADMIN");     // risk/pool parameters (timelock in production)
    bytes32 internal constant PRODUCT_ADMIN = keccak256("AEGIS_PRODUCT_ADMIN"); // product registration
    bytes32 internal constant EVENT_ADMIN = keccak256("AEGIS_EVENT_ADMIN");     // event registration
    bytes32 internal constant REPORTER = keccak256("AEGIS_REPORTER");           // oracle outcome submission
    bytes32 internal constant DISPUTER = keccak256("AEGIS_DISPUTER");           // may freeze a reported event
    bytes32 internal constant RESOLVER = keccak256("AEGIS_RESOLVER");           // resolves disputes (timelock in production)
    bytes32 internal constant POLICY_MANAGER = keccak256("AEGIS_POLICY_MANAGER"); // contract role
    bytes32 internal constant SETTLEMENT = keccak256("AEGIS_SETTLEMENT");       // contract role
    bytes32 internal constant TREASURER = keccak256("AEGIS_TREASURER");         // treasury withdrawals
}

interface IAegisTreasury {
    function hasRole(bytes32 role, address account) external view returns (bool);
    function paused() external view returns (bool);
    function recordFee(uint256 amount) external;
}

interface IOracleManager {
    enum Status { None, Registered, Reported, Disputed, Finalized, Voided }

    struct EventInfo {
        Status status;
        uint64 startTime;
        uint64 reportDeadline;
        uint64 disputeEnd;
        bool triggered;
        uint256 observedValue;
        address reporter;
    }

    function getEvent(bytes32 eventId) external view returns (EventInfo memory);
    /// @notice Number of events currently in Reported/Disputed state (outcome public, not yet final).
    function unresolvedReports() external view returns (uint256);
}

interface IClaimSettlement {
    function finalizeAccounting(bytes32 eventId) external;
}

interface IRiskPool {
    enum Resolution { NotTriggered, Triggered, Voided }

    function reserve(bytes32 eventId, uint256 coverage, uint256 netPremium) external;
    function onEventResolved(bytes32 eventId, Resolution r) external;
    function payout(address to, uint256 amount) external;
    function refund(address to, uint256 amount) external;
    function eventResolved(bytes32 eventId) external view returns (bool);
}

interface IPolicyManager {
    enum PolicyStatus { Active, Paid, Lapsed, Refunded }

    struct Policy {
        address holder;
        uint32 productId;
        bytes32 eventId;
        uint256 coverage;
        uint256 netPremium; // risk premium paid to the pool
        uint256 fee;        // protocol fee paid to the treasury
        uint64 purchasedAt;
        uint64 expiresAt;   // oracle report deadline of the insured event
        PolicyStatus status;
    }

    function getPolicy(uint256 policyId) external view returns (Policy memory);
    function markSettled(uint256 policyId, PolicyStatus s) external;
}

interface IPremiumCalculator {
    function quote(uint32 productId, uint256 coverage, uint256 windowSecs)
        external
        view
        returns (uint256 riskPremium, uint256 protocolFee, uint256 total);
}

/// @dev Shared role/pause plumbing. Roles live in AegisTreasury so there is one place to audit.
abstract contract AegisAccess {
    IAegisTreasury public immutable treasury;

    error Unauthorized(bytes32 role, address account);
    error ProtocolPaused();
    error ZeroAddress();

    constructor(address treasury_) {
        if (treasury_ == address(0)) revert ZeroAddress();
        treasury = IAegisTreasury(treasury_);
    }

    modifier onlyAegisRole(bytes32 role) {
        if (!treasury.hasRole(role, msg.sender)) revert Unauthorized(role, msg.sender);
        _;
    }

    modifier whenOperational() {
        if (treasury.paused()) revert ProtocolPaused();
        _;
    }
}
