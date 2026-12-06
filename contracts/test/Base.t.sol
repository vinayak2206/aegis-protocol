// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {AegisTreasury} from "../src/AegisTreasury.sol";
import {PremiumCalculator} from "../src/PremiumCalculator.sol";
import {RiskPool} from "../src/RiskPool.sol";
import {OracleManager} from "../src/OracleManager.sol";
import {PolicyManager} from "../src/PolicyManager.sol";
import {ClaimSettlement} from "../src/ClaimSettlement.sol";
import {Roles, IRiskPool, IOracleManager, IPolicyManager, IPremiumCalculator} from "../src/interfaces/IAegis.sol";

/// @dev Shared fixture. Parameters mirror docs/economics/accounting.md.
abstract contract AegisBase is Test {
    MockUSDC usdc;
    AegisTreasury treasury;
    PremiumCalculator calc;
    RiskPool pool;
    OracleManager oracle;
    PolicyManager pm;
    ClaimSettlement cs;

    address admin = makeAddr("admin");
    address guardian = makeAddr("guardian");
    address reporter = makeAddr("reporter");
    address disputer = makeAddr("disputer");
    address lp1 = makeAddr("lp1");
    address lp2 = makeAddr("lp2");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address attacker = makeAddr("attacker");

    uint256 constant USDC = 1e6;
    uint256 constant SEED = 100_000e6;
    bytes32 constant EV1 = keccak256("FLIGHT-KE123-2026-12-24");
    uint64 startTime;
    uint64 deadline;

    function _deployToken() internal virtual returns (MockUSDC) {
        return new MockUSDC();
    }

    function setUp() public virtual {
        usdc = _deployToken();
        vm.startPrank(admin);
        treasury = new AegisTreasury(IERC20(address(usdc)), admin);
        calc = new PremiumCalculator(address(treasury));
        oracle = new OracleManager(address(treasury), 1 hours, 1 days);
        pool = new RiskPool(IERC20(address(usdc)), address(treasury), IOracleManager(address(oracle)), 8_000, 2_000, 1 days);
        pm = new PolicyManager(
            address(treasury), IERC20(address(usdc)), IRiskPool(address(pool)), IOracleManager(address(oracle)), IPremiumCalculator(address(calc))
        );
        cs = new ClaimSettlement(address(treasury), IOracleManager(address(oracle)), IRiskPool(address(pool)), IPolicyManager(address(pm)));

        treasury.grantRole(Roles.PARAM_ADMIN, admin);
        oracle.setSettlement(address(cs));
        treasury.grantRole(Roles.POLICY_MANAGER, address(pm));
        treasury.grantRole(Roles.SETTLEMENT, address(cs));
        treasury.grantRole(Roles.GUARDIAN, guardian);
        treasury.grantRole(Roles.PARAM_ADMIN, admin);
        treasury.grantRole(Roles.PRODUCT_ADMIN, admin);
        treasury.grantRole(Roles.EVENT_ADMIN, admin);
        treasury.grantRole(Roles.REPORTER, reporter);
        treasury.grantRole(Roles.DISPUTER, disputer);
        treasury.grantRole(Roles.RESOLVER, admin);
        treasury.grantRole(Roles.TREASURER, admin);

        calc.setParams(
            1,
            PremiumCalculator.RiskParams({
                probBps: 500, multiplierBps: 13_000, feeBps: 1_000, durationBpsPerDay: 0, minCoverage: 10e6, maxCoverage: 1_000e6
            })
        );
        pm.registerProduct(1, "Flight delay (SIMULATED)", 1 hours, true);
        startTime = uint64(block.timestamp + 2 days);
        deadline = startTime + 1 days;
        oracle.registerEvent(EV1, startTime, deadline);
        vm.stopPrank();

        _fund(lp1, 1_000_000e6);
        _fund(lp2, 1_000_000e6);
        _fund(alice, 100_000e6);
        _fund(bob, 100_000e6);
        _fund(attacker, 100_000e6);
        _deposit(lp1, SEED);
    }

    function _fund(address who, uint256 amt) internal {
        usdc.mint(who, amt);
        vm.startPrank(who);
        usdc.approve(address(pool), type(uint256).max);
        usdc.approve(address(pm), type(uint256).max);
        vm.stopPrank();
    }

    function _deposit(address who, uint256 amt) internal returns (uint256 shares) {
        vm.prank(who);
        shares = pool.deposit(amt, who);
    }

    function _buy(address who, bytes32 ev, uint256 cov) internal returns (uint256 id) {
        vm.prank(who);
        id = pm.buyPolicy(1, ev, cov, type(uint256).max);
    }

    function _reportAndFinalize(bytes32 ev, bool triggered) internal {
        vm.warp(startTime + 1);
        vm.prank(reporter);
        oracle.submitReport(ev, triggered, triggered ? 240 : 20);
        vm.warp(block.timestamp + 1 hours + 1);
        oracle.finalize(ev);
    }
}
