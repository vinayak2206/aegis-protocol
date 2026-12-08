// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AegisBase} from "../Base.t.sol";
import {PremiumCalculator} from "../../src/PremiumCalculator.sol";
import {OracleManager} from "../../src/OracleManager.sol";
import {PolicyManager} from "../../src/PolicyManager.sol";
import {AegisTreasury} from "../../src/AegisTreasury.sol";
import {Roles, AegisAccess, IOracleManager, IPolicyManager} from "../../src/interfaces/IAegis.sol";

/// @notice OPTIONAL extra tests aimed at branches the main suites do not reach (treasury, pricing bounds, oracle edge cases,
///         policy transitions). Copy to contracts/test/unit/Coverage.t.sol and run: forge test --match-contract CoverageTest
contract CoverageTest is AegisBase {
    function _report(bool trig) internal {
        vm.warp(startTime + 1);
        vm.prank(reporter);
        oracle.submitReport(EV1, trig, 1);
    }

    // ───────────── AegisTreasury ─────────────
    function test_treasury_withdrawFees_paysOutAndTracks() public {
        _buy(alice, EV1, 200e6); // fee 1.3 USDC goes to the treasury
        uint256 fee = treasury.balance();
        assertEq(fee, 1_300_000);
        uint256 before = usdc.balanceOf(bob);
        vm.prank(admin);
        treasury.withdrawFees(bob, fee);
        assertEq(usdc.balanceOf(bob) - before, fee);
        assertEq(treasury.totalFeesWithdrawn(), fee);
        assertEq(treasury.balance(), 0);
    }

    function test_treasury_withdrawFees_rejectsZeroAmountAndZeroRecipient() public {
        vm.startPrank(admin);
        vm.expectRevert(AegisTreasury.InvalidAmount.selector);
        treasury.withdrawFees(bob, 0);
        vm.expectRevert(AegisTreasury.InvalidAmount.selector);
        treasury.withdrawFees(address(0), 1);
        vm.stopPrank();
    }

    function test_treasury_adminCanUnpause() public {
        vm.prank(guardian);
        treasury.pause();
        assertTrue(treasury.paused());
        vm.prank(admin);
        treasury.unpause();
        assertFalse(treasury.paused());
    }

    // ───────────── PremiumCalculator ─────────────
    function test_calc_setParams_storesValues() public {
        vm.prank(admin);
        calc.setParams(2, PremiumCalculator.RiskParams(300, 12_000, 500, 0, 10e6, 500e6));
        (uint16 p,,,,, uint256 mx) = calc.params(2);
        assertEq(p, 300);
        assertEq(mx, 500e6);
    }

    function test_calc_setParams_rejectsEachBadField() public {
        vm.startPrank(admin);
        vm.expectRevert(PremiumCalculator.InvalidParams.selector);
        calc.setParams(2, PremiumCalculator.RiskParams(9, 13_000, 1_000, 0, 10e6, 1_000e6)); // p below 0.1%
        vm.expectRevert(PremiumCalculator.InvalidParams.selector);
        calc.setParams(2, PremiumCalculator.RiskParams(500, 13_000, 1_000, 501, 10e6, 1_000e6)); // slope above 5%/day
        vm.expectRevert(PremiumCalculator.InvalidParams.selector);
        calc.setParams(2, PremiumCalculator.RiskParams(500, 13_000, 1_000, 0, 0, 1_000e6)); // min coverage 0
        vm.expectRevert(PremiumCalculator.InvalidParams.selector);
        calc.setParams(2, PremiumCalculator.RiskParams(500, 13_000, 1_000, 0, 10e6, 0)); // max coverage 0
        vm.expectRevert(PremiumCalculator.InvalidParams.selector);
        calc.setParams(2, PremiumCalculator.RiskParams(500, 13_000, 1_000, 0, 2_000e6, 1_000e6)); // min above max
        vm.stopPrank();
    }

    function test_calc_durationFactorIsCapped() public {
        vm.prank(admin);
        calc.setParams(2, PremiumCalculator.RiskParams(300, 12_000, 0, 500, 10e6, 500e6));
        // 365 days x 5%/day would be 18.25x, but the factor is capped at 3x: 100 * 3% * 1.2 * 3 = 10.8
        (uint256 risk,, uint256 total) = calc.quote(2, 100e6, 365 days);
        assertEq(risk, 10_800_000);
        assertEq(total, 10_800_000);
    }

    function test_calc_rejectsPremiumAboveCoverage() public {
        vm.prank(admin);
        calc.setParams(3, PremiumCalculator.RiskParams(5_000, 50_000, 0, 0, 10e6, 100e6));
        vm.expectRevert(PremiumCalculator.PremiumExceedsCoverage.selector);
        calc.quote(3, 100e6, 0);
    }

    // ───────────── OracleManager ─────────────
    function test_oracle_registerEvent_rejectsBadInput() public {
        vm.startPrank(admin);
        vm.expectRevert(OracleManager.InvalidTimes.selector);
        oracle.registerEvent(keccak256("a"), uint64(block.timestamp), uint64(block.timestamp + 1 days));
        vm.expectRevert(OracleManager.InvalidTimes.selector);
        oracle.registerEvent(keccak256("b"), uint64(block.timestamp + 1 days), uint64(block.timestamp + 1 days));
        vm.expectRevert(OracleManager.EventExists.selector);
        oracle.registerEvent(EV1, startTime, deadline);
        vm.stopPrank();
        assertEq(oracle.eventCount(), 1);
        assertEq(oracle.eventIdAt(0), EV1);
    }

    function test_oracle_dispute_wrongStatusAndClosedWindow() public {
        vm.prank(disputer);
        vm.expectRevert(abi.encodeWithSelector(OracleManager.WrongStatus.selector, IOracleManager.Status.Registered));
        oracle.dispute(EV1);

        _report(true);
        IOracleManager.EventInfo memory e = oracle.getEvent(EV1);
        vm.warp(e.disputeEnd);
        vm.prank(disputer);
        vm.expectRevert(OracleManager.DisputeWindowClosed.selector);
        oracle.dispute(EV1);
    }

    function test_oracle_resolveDispute_voidBranchAndAuth() public {
        _report(true);
        vm.prank(disputer);
        oracle.dispute(EV1);

        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(AegisAccess.Unauthorized.selector, Roles.RESOLVER, attacker));
        oracle.resolveDispute(EV1, false, false);

        vm.prank(admin);
        oracle.resolveDispute(EV1, true, true); // resolver voids the event
        assertEq(uint8(oracle.status(EV1)), uint8(IOracleManager.Status.Voided));
        assertEq(oracle.unresolvedReports(), 0);
    }

    function test_oracle_resolveDispute_requiresDisputedState() public {
        vm.prank(admin);
        vm.expectRevert(abi.encodeWithSelector(OracleManager.WrongStatus.selector, IOracleManager.Status.Registered));
        oracle.resolveDispute(EV1, true, false);
    }

    function test_oracle_voidIfUnreported_rejectsReportedEvent() public {
        _report(true);
        vm.warp(deadline + 2 days);
        vm.expectRevert(abi.encodeWithSelector(OracleManager.WrongStatus.selector, IOracleManager.Status.Reported));
        oracle.voidIfUnreported(EV1);
    }

    function test_oracle_emergencyVoid_unknownEventAndDisputedEvent() public {
        vm.prank(guardian);
        vm.expectRevert(abi.encodeWithSelector(OracleManager.WrongStatus.selector, IOracleManager.Status.None));
        oracle.emergencyVoid(keccak256("unknown"));

        _report(true);
        vm.prank(disputer);
        oracle.dispute(EV1);
        assertEq(oracle.unresolvedReports(), 1);
        vm.prank(guardian);
        oracle.emergencyVoid(EV1);
        assertEq(oracle.unresolvedReports(), 0);
    }

    function test_oracle_setWindows_validAndInvalid() public {
        vm.startPrank(admin);
        oracle.setWindows(2 hours, 2 days);
        assertEq(oracle.disputeWindow(), 2 hours);
        vm.expectRevert(OracleManager.InvalidWindows.selector);
        oracle.setWindows(8 days, 1 days);
        vm.expectRevert(OracleManager.InvalidWindows.selector);
        oracle.setWindows(1 hours, 31 days);
        vm.stopPrank();
    }

    function test_oracle_setSettlement_onlyOnceAndNeverZero() public {
        vm.prank(admin);
        vm.expectRevert(OracleManager.SettlementAlreadySet.selector);
        oracle.setSettlement(address(1));

        OracleManager o2 = new OracleManager(address(treasury), 1 hours, 1 days);
        vm.prank(admin);
        vm.expectRevert(AegisAccess.ZeroAddress.selector);
        o2.setSettlement(address(0));
    }

    // ───────────── PolicyManager ─────────────
    function test_pm_inactiveProductCannotBeBought() public {
        vm.prank(admin);
        pm.registerProduct(2, "inactive", 1 hours, false);
        vm.prank(alice);
        vm.expectRevert(PolicyManager.ProductInactive.selector);
        pm.buyPolicy(2, EV1, 100e6, type(uint256).max);
    }

    function test_pm_markSettled_validatesPolicyAndTransition() public {
        uint256 id = _buy(alice, EV1, 200e6);
        vm.startPrank(address(cs));
        vm.expectRevert(PolicyManager.InvalidPolicy.selector);
        pm.markSettled(999, IPolicyManager.PolicyStatus.Paid);
        vm.expectRevert(PolicyManager.InvalidTransition.selector);
        pm.markSettled(id, IPolicyManager.PolicyStatus.Active);
        pm.markSettled(id, IPolicyManager.PolicyStatus.Lapsed);
        vm.expectRevert(PolicyManager.InvalidTransition.selector);
        pm.markSettled(id, IPolicyManager.PolicyStatus.Paid);
        vm.stopPrank();
    }

    function test_pm_policyViews() public {
        uint256 id = _buy(alice, EV1, 200e6);
        assertEq(pm.policiesOf(alice).length, 1);
        assertEq(pm.policiesOf(alice)[0], id);
        IPolicyManager.Policy memory p = pm.getPolicy(id);
        assertEq(p.holder, alice);
        assertEq(p.coverage, 200e6);
        assertEq(p.eventId, EV1);
    }
}
