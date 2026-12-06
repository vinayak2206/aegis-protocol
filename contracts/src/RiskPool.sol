// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC4626} from "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {AegisAccess, Roles, IRiskPool, IOracleManager} from "./interfaces/IAegis.sol";

/// @title RiskPool
/// @notice ERC-4626 vault holding LP capital. Shares are the LP token (no separate governance token).
///
/// Accounting (all in asset units):
///   balance          = stablecoin actually held
///   U unearnedPremium: net premiums of open policies (NOT LP-owned yet)
///   P pendingPayouts : finalized claims + refunds not yet transferred
///   L reservedLiabilities: 100% of coverage of open policies (no netting against premium)
///   NAV = totalAssets() = balance - U - P         <- prices LP shares
///   freeCapital = NAV - ceil(L * 10_000 / utilCapBps)
///
/// Conservative rules: purchases require L' <= utilCap * NAV; withdrawals cannot take NAV below L/utilCap.
/// Premium becomes LP-owned only when its event resolves. Triggered events move coverage into P *at finalization*,
/// so NAV drops for everybody before anyone can exit.
contract RiskPool is ERC4626, AegisAccess, ReentrancyGuard, IRiskPool {
    using SafeERC20 for IERC20;

    IOracleManager public immutable oracle;

    uint256 public reservedLiabilities;
    uint256 public unearnedPremium;
    uint256 public pendingPayouts;

    uint256 public totalEarnedPremium;
    uint256 public totalClaimsPaid;
    uint256 public totalRefundsPaid;

    uint16 public utilCapBps;     // max L / NAV
    uint16 public perEventCapBps; // max coverage on one event / NAV
    uint32 public depositLock;    // seconds an LP must wait after depositing before withdrawing

    mapping(bytes32 => uint256) public eventCoverage;
    mapping(bytes32 => uint256) public eventPremium;
    mapping(bytes32 => bool) public override eventResolved;
    mapping(address => uint64) public lockedUntil;

    event Reserved(bytes32 indexed eventId, uint256 coverage, uint256 netPremium, uint256 totalLiabilities);
    event EventResolved(bytes32 indexed eventId, Resolution resolution, uint256 coverage, uint256 premium);
    event PayoutSent(address indexed to, uint256 amount);
    event RefundSent(address indexed to, uint256 amount);
    event LimitsUpdated(uint16 utilCapBps, uint16 perEventCapBps, uint32 depositLock);

    error UtilizationCapExceeded();
    error EventCapExceeded();
    error EventAlreadyResolved();
    error PremiumNotReceived();
    error InvalidLimits();
    error ReceiverMustBeCaller();

    constructor(
        IERC20 asset_,
        address treasury_,
        IOracleManager oracle_,
        uint16 utilCapBps_,
        uint16 perEventCapBps_,
        uint32 depositLock_
        ) ERC20("AEGIS LP Share", "aLP") ERC4626(asset_) AegisAccess(treasury_) {
        oracle = oracle_;
        _setLimits(utilCapBps_, perEventCapBps_, depositLock_);
    }

    // ───────────── views ─────────────

    /// @notice NAV: assets that belong to LPs.
    function totalAssets() public view override returns (uint256) {
        uint256 bal = IERC20(asset()).balanceOf(address(this));
        uint256 owed = unearnedPremium + pendingPayouts;
        return bal > owed ? bal - owed : 0;
    }

    function nav() public view returns (uint256) {
        return totalAssets();
    }

    function requiredNav() public view returns (uint256) {
        return Math.mulDiv(reservedLiabilities, 10_000, utilCapBps, Math.Rounding.Ceil);
    }

    /// @notice NAV that can leave the pool without breaking the utilization rule.
    function freeCapital() public view returns (uint256) {
        uint256 n = totalAssets();
        uint256 req = requiredNav();
        return n > req ? n - req : 0;
    }

    function utilizationBps() external view returns (uint256) {
        uint256 n = totalAssets();
        return n == 0 ? 0 : Math.mulDiv(reservedLiabilities, 10_000, n);
    }

    /// @notice Solvency flag: all owed amounts are covered by cash AND NAV covers open liabilities.
    function isSolvent() external view returns (bool) {
        return IERC20(asset()).balanceOf(address(this)) >= unearnedPremium + pendingPayouts
            && totalAssets() >= reservedLiabilities;
    }

    // ───────────── ERC-4626 hardening ─────────────

    function _decimalsOffset() internal pure override returns (uint8) {
        return 6; // virtual shares: mitigates first-depositor inflation attack
    }

    /// @dev Withdrawals freeze while any outcome is public but not final (Reported/Disputed). Otherwise an LP could
    ///      exit at pre-loss NAV after seeing a 'triggered' report. Bounded by the dispute window (+ resolver time).
    function _frozen(address owner_) internal view returns (bool) {
        return block.timestamp < lockedUntil[owner_] || oracle.unresolvedReports() > 0;
    }

    function maxWithdraw(address owner_) public view override returns (uint256) {
        if (_frozen(owner_)) return 0;
        uint256 own = super.maxWithdraw(owner_);
        uint256 free = freeCapital();
        return own < free ? own : free;
    }

    function maxRedeem(address owner_) public view override returns (uint256) {
        if (_frozen(owner_)) return 0;
        uint256 bal = balanceOf(owner_);
        uint256 freeShares = _convertToShares(freeCapital(), Math.Rounding.Floor);
        return bal < freeShares ? bal : freeShares;
    }

    function maxDeposit(address) public view override returns (uint256) {
        return treasury.paused() ? 0 : type(uint256).max;
    }

    function maxMint(address) public view override returns (uint256) {
        return treasury.paused() ? 0 : type(uint256).max;
    }

    /// @dev Deposits are blocked while paused. Receiver must be caller so nobody can grief another LP's lock.
    function _deposit(address caller, address receiver, uint256 assets, uint256 shares)
        internal
        override
        nonReentrant
        whenOperational
    {
        if (caller != receiver) revert ReceiverMustBeCaller();
        lockedUntil[receiver] = uint64(block.timestamp) + depositLock;
        super._deposit(caller, receiver, assets, shares);
    }

    /// @dev Withdrawals stay open while paused (solvency rules still apply) so a pause never traps funds.
    function _withdraw(address caller, address receiver, address owner_, uint256 assets, uint256 shares)
        internal
        override
        nonReentrant
    {
        super._withdraw(caller, receiver, owner_, assets, shares);
    }

    /// @dev A fresh account that receives shares inherits the sender's lock (limits lock bypass by transfer).
    function _update(address from, address to, uint256 value) internal override {
        if (from != address(0) && to != address(0) && balanceOf(to) == 0 && lockedUntil[from] > lockedUntil[to]) {
            lockedUntil[to] = lockedUntil[from];
        }
        super._update(from, to, value);
    }

    // ───────────── protocol hooks ─────────────

    /// @notice Called by PolicyManager AFTER it transferred `netPremium` to this pool.
    function reserve(bytes32 eventId, uint256 coverage, uint256 netPremium)
        external
        onlyAegisRole(Roles.POLICY_MANAGER)
        whenOperational
    {
        if (eventResolved[eventId]) revert EventAlreadyResolved();

        unearnedPremium += netPremium; // premium is held, not yet LP-owned: keeps NAV unchanged
        if (IERC20(asset()).balanceOf(address(this)) < unearnedPremium + pendingPayouts) revert PremiumNotReceived();

        uint256 n = totalAssets();
        uint256 newL = reservedLiabilities + coverage;
        if (newL > Math.mulDiv(n, utilCapBps, 10_000)) revert UtilizationCapExceeded();
        uint256 newEv = eventCoverage[eventId] + coverage;
        if (newEv > Math.mulDiv(n, perEventCapBps, 10_000)) revert EventCapExceeded();

        reservedLiabilities = newL;
        eventCoverage[eventId] = newEv;
        eventPremium[eventId] += netPremium;
        emit Reserved(eventId, coverage, netPremium, newL);
    }

    /// @notice O(1) per-event accounting; no loop over policies. Called once by ClaimSettlement.
    function onEventResolved(bytes32 eventId, Resolution r) external onlyAegisRole(Roles.SETTLEMENT) {
        if (eventResolved[eventId]) revert EventAlreadyResolved();
        eventResolved[eventId] = true;

        uint256 cov = eventCoverage[eventId];
        uint256 prem = eventPremium[eventId];
        reservedLiabilities -= cov;
        unearnedPremium -= prem;

        if (r == Resolution.Triggered) {
            pendingPayouts += cov;      // NAV falls by (cov - prem), applied to all LPs at once
            totalEarnedPremium += prem;
        } else if (r == Resolution.NotTriggered) {
            totalEarnedPremium += prem; // NAV rises by prem
        } else {
            pendingPayouts += prem;     // refunds owed; NAV unchanged
        }
        emit EventResolved(eventId, r, cov, prem);
    }

    function payout(address to, uint256 amount) external onlyAegisRole(Roles.SETTLEMENT) nonReentrant {
        pendingPayouts -= amount;
        totalClaimsPaid += amount;
        IERC20(asset()).safeTransfer(to, amount);
        emit PayoutSent(to, amount);
    }

    function refund(address to, uint256 amount) external onlyAegisRole(Roles.SETTLEMENT) nonReentrant {
        pendingPayouts -= amount;
        totalRefundsPaid += amount;
        IERC20(asset()).safeTransfer(to, amount);
        emit RefundSent(to, amount);
    }

    // ───────────── parameters ─────────────

    function setLimits(uint16 utilCapBps_, uint16 perEventCapBps_, uint32 depositLock_)
        external
        onlyAegisRole(Roles.PARAM_ADMIN)
    {
        _setLimits(utilCapBps_, perEventCapBps_, depositLock_);
    }

    function _setLimits(uint16 u, uint16 e, uint32 l) internal {
        if (u < 1_000 || u > 9_500 || e < 100 || e > u || l > 30 days) revert InvalidLimits();
        utilCapBps = u;
        perEventCapBps = e;
        depositLock = l;
        emit LimitsUpdated(u, e, l);
    }
}
