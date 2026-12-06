// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {console2} from "forge-std/console2.sol";
import {AegisBase} from "../Base.t.sol";

/// @notice Stress scenarios. Numbers are produced by executing the contracts; they are written to
///         simulations/output/stress_results.json. Nothing is hand-entered.
///         Run: forge test --match-contract StressTest -vv
contract StressTest is AegisBase {
    string internal json;

    function _kv(string memory k, uint256 v) internal pure returns (string memory) {
        return string.concat('"', k, '":', vm.toString(v));
    }

    function _snapshot(string memory name) internal view returns (string memory) {
        return string.concat(
            '"', name, '":{',
            _kv("nav", pool.nav()), ",",
            _kv("reserved", pool.reservedLiabilities()), ",",
            _kv("unearned", pool.unearnedPremium()), ",",
            _kv("pending", pool.pendingPayouts()), ",",
            _kv("utilizationBps", pool.utilizationBps()), ",",
            _kv("solvent", pool.isSolvent() ? 1 : 0), "}"
        );
    }

    function test_stress_maxExposure_allTrigger() public {
        // fill the single-event cap (20% of NAV) and trigger it
        uint256 n;
        for (uint256 j; j < 20; j++) { _buy(j % 2 == 0 ? alice : bob, EV1, 1_000e6); n++; }
        string memory before_ = _snapshot("beforeEvent");
        _reportAndFinalize(EV1, true);
        string memory after_ = _snapshot("afterFinalize");
        uint256 g0 = gasleft();
        cs.settle(1);
        uint256 settleGas = g0 - gasleft();
        for (uint256 j = 2; j <= n; j++) cs.settle(j);
        string memory end_ = _snapshot("afterAllSettled");
        assertTrue(pool.isSolvent());
        json = string.concat('{"scenario":"max_exposure_all_trigger",', _kv("policies", n), ",", _kv("settleGasFirst", settleGas), ",", before_, ",", after_, ",", end_, "}");
        vm.writeFile("../simulations/output/stress_max_exposure.json", json);
        console2.log("max-exposure NAV before/after", pool.nav(), SEED);
    }

    function test_stress_lowLiquidity_purchaseRejected() public {
        // drain free capital: new tiny pool state via withdrawing almost everything
        vm.warp(block.timestamp + 1 days);
        vm.prank(lp1);
        pool.withdraw(99_000e6, lp1, lp1); // NAV 1,000 -> util cap 800, per-event cap 200
        vm.prank(alice);
        vm.expectRevert(); // 1_000 coverage > 20% of 1_000 NAV
        pm.buyPolicy(1, EV1, 1_000e6, type(uint256).max);
        _buy(alice, EV1, 100e6); // still allowed within caps
        assertTrue(pool.isSolvent());
    }

    function test_stress_withdrawalPressure_highUtilization() public {
        for (uint256 j; j < 20; j++) _buy(alice, EV1, 1_000e6); // L = 20k => required NAV = 25k
        _deposit(lp2, 50_000e6);
        vm.warp(block.timestamp + 1 days + 1);
        // LP1 (100k) can exit fully: 150k NAV - 100k = 50k still >= 25k required
        uint256 lp1Shares = pool.balanceOf(lp1);
        vm.prank(lp1);
        pool.redeem(lp1Shares, lp1, lp1);
        // LP2 now tries to exit everything: only NAV - 25k is free
        uint256 requested = pool.convertToAssets(pool.balanceOf(lp2));
        uint256 allowed = pool.maxWithdraw(lp2);
        console2.log("LP2 requested", requested);
        console2.log("LP2 allowed", allowed);
        assertLt(allowed, requested);
        assertApproxEqAbs(allowed, 25_000e6, 1e3);
        vm.prank(lp2);
        vm.expectRevert();
        pool.withdraw(requested, lp2, lp2);
        json = string.concat('{"scenario":"withdrawal_pressure",', _kv("requested", requested), ",", _kv("allowed", allowed), ",", _snapshot("pool"), "}");
        vm.writeFile("../simulations/output/stress_withdrawal_pressure.json", json);
    }

    function test_stress_compromisedReporter_withAndWithoutDispute() public {
        uint256 id = _buy(alice, EV1, 200e6);
        uint256 navBefore = pool.nav();
        vm.warp(startTime + 1);
        vm.prank(reporter);
        oracle.submitReport(EV1, true, 999); // FALSE report
        // case A: disputed in time
        vm.prank(disputer);
        oracle.dispute(EV1);
        vm.prank(admin);
        oracle.resolveDispute(EV1, false, false);
        cs.settle(id);
        uint256 lossWithDispute = navBefore > pool.nav() ? navBefore - pool.nav() : 0;
        assertEq(lossWithDispute, 0);
        // (case B, no dispute, is covered by the lifecycle test: the false report pays out. This is the residual
        //  trust assumption documented in docs/security/threat-model.md.)
        json = string.concat('{"scenario":"compromised_reporter",', _kv("lossWithDispute", lossWithDispute), "}");
        vm.writeFile("../simulations/output/stress_compromised_reporter.json", json);
    }

    function test_stress_gasProfile() public {
        uint256 g;
        g = gasleft(); _deposit(lp2, 1_000e6); uint256 gDeposit = g - gasleft();
        g = gasleft(); uint256 id = _buy(alice, EV1, 200e6); uint256 gBuy = g - gasleft();
        vm.warp(startTime + 1);
        vm.prank(reporter);
        g = gasleft(); oracle.submitReport(EV1, true, 240); uint256 gReport = g - gasleft();
        vm.warp(block.timestamp + 1 hours + 1);
        g = gasleft(); oracle.finalize(EV1); uint256 gFinalize = g - gasleft(); // includes pool accounting
        g = gasleft(); cs.settle(id); uint256 gSettle = g - gasleft();
        json = string.concat('{"scenario":"gas_profile",', _kv("deposit", gDeposit), ",", _kv("buyPolicy", gBuy), ",", _kv("submitReport", gReport), ",", _kv("finalizeWithAccounting", gFinalize), ",", _kv("settle", gSettle), "}");
        vm.writeFile("../simulations/output/stress_gas_profile.json", json);
        console2.log("gas deposit/buy/report", gDeposit, gBuy, gReport);
    }
}
