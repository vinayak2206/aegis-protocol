// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AegisBase} from "../Base.t.sol";
import {PremiumCalculator} from "../../src/PremiumCalculator.sol";
import {Roles, AegisAccess} from "../../src/interfaces/IAegis.sol";

contract PremiumCalculatorTest is AegisBase {
    function test_quote_matchesDocumentedExample() public view {
        // coverage 200, p=5%, m=1.30, d=1.0 => risk 13.00, fee 1.30, total 14.30
        (uint256 risk, uint256 fee, uint256 total) = calc.quote(1, 200e6, 0);
        assertEq(risk, 13e6);
        assertEq(fee, 1_300_000);
        assertEq(total, 14_300_000);
    }

    function test_quote_rejectsBadCoverage() public {
        vm.expectRevert(PremiumCalculator.InvalidCoverage.selector);
        calc.quote(1, 0, 0);
        vm.expectRevert(PremiumCalculator.InvalidCoverage.selector);
        calc.quote(1, 1_001e6, 0);
        vm.expectRevert(PremiumCalculator.UnknownProduct.selector);
        calc.quote(99, 100e6, 0);
    }

    function test_setParams_unauthorizedReverts() public {
        PremiumCalculator.RiskParams memory r =
            PremiumCalculator.RiskParams(500, 13_000, 1_000, 0, 10e6, 1_000e6);
        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(AegisAccess.Unauthorized.selector, Roles.PARAM_ADMIN, attacker));
        calc.setParams(1, r);
    }

    function test_setParams_enforcesBounds() public {
        vm.startPrank(admin);
        vm.expectRevert(PremiumCalculator.InvalidParams.selector);
        calc.setParams(1, PremiumCalculator.RiskParams(500, 9_999, 1_000, 0, 10e6, 1_000e6)); // multiplier < 1x
        vm.expectRevert(PremiumCalculator.InvalidParams.selector);
        calc.setParams(1, PremiumCalculator.RiskParams(500, 50_001, 1_000, 0, 10e6, 1_000e6)); // > 5x
        vm.expectRevert(PremiumCalculator.InvalidParams.selector);
        calc.setParams(1, PremiumCalculator.RiskParams(5_001, 13_000, 1_000, 0, 10e6, 1_000e6)); // p > 50%
        vm.expectRevert(PremiumCalculator.InvalidParams.selector);
        calc.setParams(1, PremiumCalculator.RiskParams(500, 13_000, 2_001, 0, 10e6, 1_000e6)); // fee > 20%
        vm.stopPrank();
    }

    /// @dev Fuzz: premium is never zero, never >= coverage, and monotonic in coverage.
    function testFuzz_quote_bounds(uint256 cov, uint256 window) public view {
        cov = bound(cov, 10e6, 1_000e6);
        window = bound(window, 0, 365 days);
        (uint256 risk, uint256 fee, uint256 total) = calc.quote(1, cov, window);
        assertGt(risk, 0);
        assertEq(total, risk + fee);
        assertLt(total, cov);
        // price is never below modelled expected loss (m >= 1.0x), rounded up
        assertGe(risk, (cov * 500) / 10_000);
    }

    function testFuzz_quote_monotonicInCoverage(uint256 a, uint256 b) public view {
        a = bound(a, 10e6, 1_000e6);
        b = bound(b, a, 1_000e6);
        (,, uint256 ta) = calc.quote(1, a, 1 days);
        (,, uint256 tb) = calc.quote(1, b, 1 days);
        assertLe(ta, tb);
    }
}
