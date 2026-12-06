// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {
    AegisAccess,
    Roles,
    IPolicyManager,
    IOracleManager,
    IRiskPool,
    IPremiumCalculator
} from "./interfaces/IAegis.sol";

/// @title PolicyManager
/// @notice Policies are plain structs (non-transferable). Status transitions are one-way and only
///         ClaimSettlement may change them: Active -> Paid | Lapsed | Refunded.
/// @dev Price is computed on-chain by PremiumCalculator; the frontend is never trusted for money.
contract PolicyManager is AegisAccess, ReentrancyGuard, IPolicyManager {
    using SafeERC20 for IERC20;

    struct Product {
        bool active;
        uint32 cutoffSecs; // purchases close this long before event start (blocks "buy after outcome is knowable")
        string name;
    }

    IERC20 public immutable asset;
    IRiskPool public immutable pool;
    IOracleManager public immutable oracle;
    IPremiumCalculator public immutable calculator;

    mapping(uint32 => Product) public products;
    mapping(uint256 => Policy) private _policies;
    mapping(address => uint256[]) private _byHolder;
    uint256 public policyCount;

    event ProductRegistered(uint32 indexed productId, string name, uint32 cutoffSecs, bool active);
    event PolicyPurchased(
        uint256 indexed policyId,
        address indexed holder,
        uint32 indexed productId,
        bytes32 eventId,
        uint256 coverage,
        uint256 netPremium,
        uint256 fee
    );
    event PolicySettled(uint256 indexed policyId, PolicyStatus status);

    error ProductInactive();
    error EventNotOpen();
    error PurchaseWindowClosed();
    error PremiumTooHigh(uint256 quoted, uint256 max);
    error InvalidPolicy();
    error InvalidTransition();

    constructor(
        address treasury_,
        IERC20 asset_,
        IRiskPool pool_,
        IOracleManager oracle_,
        IPremiumCalculator calculator_
    ) AegisAccess(treasury_) {
        asset = asset_;
        pool = pool_;
        oracle = oracle_;
        calculator = calculator_;
    }

    function registerProduct(uint32 productId, string calldata name, uint32 cutoffSecs, bool active)
        external
        onlyAegisRole(Roles.PRODUCT_ADMIN)
    {
        products[productId] = Product(active, cutoffSecs, name);
        emit ProductRegistered(productId, name, cutoffSecs, active);
    }

    /// @param maxPremium slippage guard: reverts if a parameter change raised the price after the user signed.
    function buyPolicy(uint32 productId, bytes32 eventId, uint256 coverage, uint256 maxPremium)
        external
        nonReentrant
        whenOperational
        returns (uint256 id)
    {
        Product memory pr = products[productId];
        if (!pr.active) revert ProductInactive();

        IOracleManager.EventInfo memory ev = oracle.getEvent(eventId);
        if (ev.status != IOracleManager.Status.Registered) revert EventNotOpen();
        if (block.timestamp + pr.cutoffSecs > ev.startTime) revert PurchaseWindowClosed();

        (uint256 risk, uint256 fee, uint256 total) =
            calculator.quote(productId, coverage, ev.startTime - block.timestamp);
        if (total > maxPremium) revert PremiumTooHigh(total, maxPremium);

        // effects
        id = ++policyCount;
        _policies[id] = Policy({
            holder: msg.sender,
            productId: productId,
            eventId: eventId,
            coverage: coverage,
            netPremium: risk,
            fee: fee,
            purchasedAt: uint64(block.timestamp),
            expiresAt: ev.reportDeadline,
            status: PolicyStatus.Active
        });
        _byHolder[msg.sender].push(id);

        // interactions (trusted token + trusted pool; pool re-checks that premium arrived)
        asset.safeTransferFrom(msg.sender, address(pool), risk);
        if (fee > 0) {
            asset.safeTransferFrom(msg.sender, address(treasury), fee);
            treasury.recordFee(fee);
        }
        pool.reserve(eventId, coverage, risk); // reverts on utilization / per-event cap

        emit PolicyPurchased(id, msg.sender, productId, eventId, coverage, risk, fee);
    }

    function markSettled(uint256 policyId, PolicyStatus s) external onlyAegisRole(Roles.SETTLEMENT) {
        Policy storage p = _policies[policyId];
        if (p.holder == address(0)) revert InvalidPolicy();
        if (p.status != PolicyStatus.Active || s == PolicyStatus.Active) revert InvalidTransition();
        p.status = s;
        emit PolicySettled(policyId, s);
    }

    function getPolicy(uint256 policyId) external view returns (Policy memory) {
        return _policies[policyId];
    }

    function policiesOf(address holder) external view returns (uint256[] memory) {
        return _byHolder[holder];
    }
}
