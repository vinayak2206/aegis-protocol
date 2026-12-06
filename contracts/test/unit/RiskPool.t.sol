// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AegisBase} from "../Base.t.sol";
import {RiskPool} from "../../src/RiskPool.sol";
import {PolicyManager} from "../../src/PolicyManager.sol";
import {Roles, AegisAccess, IRiskPool, IOracleManager} from "../../src/interfaces/IAegis.sol";
import {ERC4626} from "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";

contract RiskPoolTest is AegisBase {
    function test_deposit_issuesShares() public {
        assertGt(pool.balanceOf(lp1), 0);
        assertEq(pool.totalAssets(), SEED);
        assertEq(pool.nav(), SEED);
    }

    function test_purchase_reservesFullCoverage_andSplitsPremium() public {
        _buy(alice, EV1, 200e6);
        assertEq(pool.reservedLiabilities(), 200e6);       // 100% reserved, no netting
        assertEq(pool.unearnedPremium(), 13e6);            // net premium held, not yet LP-owned
        assertEq(pool.totalAssets(), SEED);                // NAV unchanged by purchase
        assertEq(treasury.totalFeesRecorded(), 1_300_000); // fee goes to treasury
        assertEq(usdc.balanceOf(address(treasury)), 1_300_000);
    }

    function test_purchase_revertsOverUtilizationCap() public {
        // cap 80% of 100k = 80k; per-event cap 20% = 20k. Use a 2nd event to isolate the util cap.
        vm.startPrank(admin);
        for (uint256 i; i < 5; i++) oracle.registerEvent(bytes32(i + 100), startTime, deadline);
        vm.stopPrank();
        // 4 events x 20k = 80k reached via per-event cap; 5th must hit utilization cap
        for (uint256 i; i < 4; i++) {
            for (uint256 j; j < 20; j++) _buy(alice, bytes32(i + 100), 1_000e6);
        }
        vm.prank(alice);
        vm.expectRevert(RiskPool.UtilizationCapExceeded.selector);
        pm.buyPolicy(1, bytes32(uint256(104)), 1_000e6, type(uint256).max);
    }

    function test_purchase_revertsOverPerEventCap() public {
        for (uint256 j; j < 20; j++) _buy(alice, EV1, 1_000e6); // 20k == 20% of 100k
        vm.prank(alice);
        vm.expectRevert(RiskPool.EventCapExceeded.selector);
        pm.buyPolicy(1, EV1, 10e6, type(uint256).max);
    }

    function test_purchase_afterCutoff_reverts() public {
        vm.warp(startTime - 30 minutes); // cutoff is 1h
        vm.prank(alice);
        vm.expectRevert(PolicyManager.PurchaseWindowClosed.selector);
        pm.buyPolicy(1, EV1, 100e6, type(uint256).max);
    }

    function test_purchase_slippageGuard() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(PolicyManager.PremiumTooHigh.selector, 7_150_000, 1e6));
        pm.buyPolicy(1, EV1, 100e6, 1e6);
    }

    function test_withdraw_blockedDuringDepositLock() public {
        assertEq(pool.maxWithdraw(lp1), 0);
        vm.warp(block.timestamp + 1 days);
        assertEq(pool.maxWithdraw(lp1), SEED); // L == 0, so all NAV is free once the lock has passed
    }

    function test_withdraw_restrictedByReservedLiabilities() public {
        for (uint256 j; j < 20; j++) _buy(alice, EV1, 1_000e6); // L = 20k => required NAV = 25k
        vm.warp(block.timestamp + 1 days);
        uint256 free = pool.freeCapital();
        assertEq(free, SEED - 25_000e6);
        vm.prank(lp1);
        vm.expectRevert(); // ERC4626ExceededMaxWithdraw
        pool.withdraw(free + 1, lp1, lp1);
        vm.prank(lp1);
        pool.withdraw(free, lp1, lp1); // boundary succeeds
        assertEq(pool.requiredNav(), 25_000e6);
        assertGe(pool.nav(), pool.requiredNav());
    }

    function test_unauthorized_hooks_revert() public {
        vm.startPrank(attacker);
        vm.expectRevert(abi.encodeWithSelector(AegisAccess.Unauthorized.selector, Roles.POLICY_MANAGER, attacker));
        pool.reserve(EV1, 1, 1);
        vm.expectRevert(abi.encodeWithSelector(AegisAccess.Unauthorized.selector, Roles.SETTLEMENT, attacker));
        pool.payout(attacker, 1);
        vm.expectRevert(abi.encodeWithSelector(AegisAccess.Unauthorized.selector, Roles.SETTLEMENT, attacker));
        pool.onEventResolved(EV1, IRiskPool.Resolution.Triggered);
        vm.expectRevert(abi.encodeWithSelector(AegisAccess.Unauthorized.selector, Roles.PARAM_ADMIN, attacker));
        pool.setLimits(9_000, 5_000, 0);
        vm.stopPrank();
    }

    /// @dev First-depositor inflation attack: attacker mints 1 share then donates to skew price.
    function test_inflationAttack_doesNotStealFromVictim() public {
        // fresh pool with no seed
        vm.startPrank(admin);
        RiskPool p2 = new RiskPool(usdc, address(treasury), oracle, 8_000, 2_000, 0);
        vm.stopPrank();
        vm.startPrank(attacker);
        usdc.approve(address(p2), type(uint256).max);
        p2.deposit(1, attacker);
        usdc.transfer(address(p2), 10_000e6); // donation to inflate share price
        vm.stopPrank();
        vm.startPrank(bob);
        usdc.approve(address(p2), type(uint256).max);
        p2.deposit(10_000e6, bob);
        vm.stopPrank();
        uint256 bobValue = p2.convertToAssets(p2.balanceOf(bob));
        assertGt(bobValue, 9_990e6, "victim keeps ~all value (virtual shares)");
    }
}
