// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AegisBase} from "../Base.t.sol";
import {IPolicyManager, IOracleManager} from "../../src/interfaces/IAegis.sol";
import {OracleManager} from "../../src/OracleManager.sol";
import {ClaimSettlement} from "../../src/ClaimSettlement.sol";

/// @notice End-to-end flows: triggered payout, not-triggered, dispute, oracle failure (void + refund).
contract LifecycleTest is AegisBase {
    function test_triggered_payout_endToEnd() public {
        uint256 id = _buy(alice, EV1, 200e6);
        uint256 aliceBefore = usdc.balanceOf(alice);
        uint256 navBefore = pool.nav();

        _reportAndFinalize(EV1, true);

        // anyone may settle; funds go to the holder
        vm.prank(attacker);
        cs.settle(id);

        assertEq(usdc.balanceOf(alice) - aliceBefore, 200e6, "holder receives coverage");
        assertEq(usdc.balanceOf(attacker), 100_000e6, "caller receives nothing");
        // NAV falls by coverage - net premium = 200 - 13
        assertEq(navBefore - pool.nav(), 187e6);
        assertEq(pool.reservedLiabilities(), 0);
        assertEq(pool.unearnedPremium(), 0);
        assertEq(pool.pendingPayouts(), 0);
        assertEq(pool.totalClaimsPaid(), 200e6);
        assertTrue(pool.isSolvent());
        assertEq(uint8(pm.getPolicy(id).status), uint8(IPolicyManager.PolicyStatus.Paid));
    }

    function test_notTriggered_premiumBecomesLPRevenue() public {
        uint256 id = _buy(alice, EV1, 200e6);
        uint256 navBefore = pool.nav();
        _reportAndFinalize(EV1, false);
        cs.settle(id);
        assertEq(pool.nav() - navBefore, 13e6, "net premium recognised at resolution");
        assertEq(uint8(pm.getPolicy(id).status), uint8(IPolicyManager.PolicyStatus.Lapsed));
        assertEq(pool.totalEarnedPremium(), 13e6);
    }

    function test_lp_canExitAfterResolution() public {
        _buy(alice, EV1, 200e6);
        _reportAndFinalize(EV1, false);
        uint256 shares = pool.balanceOf(lp1);
        vm.prank(lp1);
        uint256 out = pool.redeem(shares, lp1, lp1);
        assertGt(out, SEED, "LP earned the premium");
    }

    function test_dispute_flow_resolvedAsNotTriggered() public {
        uint256 id = _buy(alice, EV1, 200e6);
        vm.warp(startTime + 1);
        vm.prank(reporter);
        oracle.submitReport(EV1, true, 999); // wrong/compromised report
        vm.prank(disputer);
        oracle.dispute(EV1);
        vm.expectRevert(abi.encodeWithSelector(OracleManager.WrongStatus.selector, IOracleManager.Status.Disputed));
        oracle.finalize(EV1);
        vm.prank(admin);
        oracle.resolveDispute(EV1, false, false);
        cs.settle(id);
        assertEq(uint8(pm.getPolicy(id).status), uint8(IPolicyManager.PolicyStatus.Lapsed));
    }

    function test_oracleOffline_voidsAndRefundsPremium() public {
        uint256 id = _buy(alice, EV1, 200e6);
        uint256 before = usdc.balanceOf(alice);
        navCheck();
        vm.expectRevert(OracleManager.TooEarlyToVoid.selector);
        oracle.voidIfUnreported(EV1);
        vm.warp(deadline + 1 days + 1);
        oracle.voidIfUnreported(EV1);
        cs.settle(id);
        assertEq(usdc.balanceOf(alice) - before, 13e6, "net premium refunded (fee is non-refundable in MVP)");
        assertEq(pool.reservedLiabilities(), 0);
        assertEq(pool.nav(), SEED, "LP NAV unchanged by a voided event");
        assertEq(uint8(pm.getPolicy(id).status), uint8(IPolicyManager.PolicyStatus.Refunded));
    }

    function test_emergencyVoid_byGuardian_beforeFinal() public {
        uint256 id = _buy(alice, EV1, 200e6);
        vm.prank(guardian);
        oracle.emergencyVoid(EV1);
        cs.settle(id);
        assertEq(uint8(pm.getPolicy(id).status), uint8(IPolicyManager.PolicyStatus.Refunded));
    }

    function test_multipleSimultaneousClaims_poolStaysSolvent() public {
        uint256[] memory ids = new uint256[](20);
        for (uint256 i; i < 20; i++) ids[i] = _buy(i % 2 == 0 ? alice : bob, EV1, 1_000e6);
        _reportAndFinalize(EV1, true);
        for (uint256 i; i < 20; i++) cs.settle(ids[i]);
        assertEq(pool.totalClaimsPaid(), 20_000e6);
        assertTrue(pool.isSolvent());
        assertEq(pool.pendingPayouts(), 0);
        assertGt(pool.nav(), 0);
    }

    function navCheck() internal view {
        assertEq(pool.nav(), SEED);
    }
}
