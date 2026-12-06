// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {AegisBase} from "../Base.t.sol";
import {MockUSDC} from "../../src/mocks/MockUSDC.sol";
import {RiskPool} from "../../src/RiskPool.sol";
import {OracleManager} from "../../src/OracleManager.sol";
import {PolicyManager} from "../../src/PolicyManager.sol";
import {ClaimSettlement} from "../../src/ClaimSettlement.sol";
import {IOracleManager} from "../../src/interfaces/IAegis.sol";

/// @dev Random-action handler. Every call is wrapped in try/catch: reverts are legitimate rejections.
contract Handler is Test {
    MockUSDC public usdc;
    RiskPool public pool;
    OracleManager public oracle;
    PolicyManager public pm;
    ClaimSettlement public cs;
    address public reporter;
    address[] public actors;
    bytes32[] public evs;
    uint256[] public policyIds;
    uint256 public calls;
    uint256 public okDeposit; uint256 public okWithdraw; uint256 public okBuy;
    uint256 public okReport; uint256 public okFinalize; uint256 public okVoid; uint256 public okSettle;

    constructor(
        MockUSDC usdc_, RiskPool pool_, OracleManager oracle_, PolicyManager pm_, ClaimSettlement cs_,
        address reporter_, address[] memory actors_, bytes32[] memory evs_
    ) {
        usdc = usdc_; pool = pool_; oracle = oracle_; pm = pm_; cs = cs_; reporter = reporter_;
        actors = actors_; evs = evs_;
    }

    function deposit(uint256 a, uint256 amt) external {
        calls++;
        address who = actors[a % actors.length];
        amt = bound(amt, 1e6, 50_000e6);
        vm.prank(who);
        try pool.deposit(amt, who) { okDeposit++; } catch {}
    }

    function withdraw(uint256 a, uint256 amt) external {
        calls++;
        address who = actors[a % actors.length];
        amt = bound(amt, 1, 60_000e6);
        vm.prank(who);
        try pool.withdraw(amt, who, who) { okWithdraw++; } catch {}
    }

    function buy(uint256 a, uint256 e, uint256 cov) external {
        calls++;
        address who = actors[a % actors.length];
        cov = bound(cov, 10e6, 1_000e6);
        vm.prank(who);
        try pm.buyPolicy(1, evs[e % evs.length], cov, type(uint256).max) returns (uint256 id) {
            policyIds.push(id);
            okBuy++;
        } catch {}
    }

    function report(uint256 e, bool triggered) external {
        calls++;
        vm.prank(reporter);
        try oracle.submitReport(evs[e % evs.length], triggered, 1) { okReport++; } catch {}
    }

    function finalize(uint256 e) external {
        calls++;
        try oracle.finalize(evs[e % evs.length]) { okFinalize++; } catch {}
    }

    function voidUnreported(uint256 e) external {
        calls++;
        try oracle.voidIfUnreported(evs[e % evs.length]) { okVoid++; } catch {}
    }

    function settle(uint256 i) external {
        calls++;
        if (policyIds.length == 0) return;
        try cs.settle(policyIds[i % policyIds.length]) { okSettle++; } catch {}
    }

    /// Jump to the event window, report, wait out the dispute window, finalize.
    function resolveEvent(uint256 e, bool triggered) external {
        calls++;
        bytes32 id = evs[e % evs.length];
        IOracleManager.EventInfo memory ev = oracle.getEvent(id);
        if (ev.status != IOracleManager.Status.Registered) return;
        if (block.timestamp < ev.startTime) vm.warp(uint256(ev.startTime) + 1);
        if (block.timestamp > ev.reportDeadline) return;
        vm.prank(reporter);
        try oracle.submitReport(id, triggered, 1) { okReport++; } catch { return; }
        vm.warp(block.timestamp + 1 hours + 1);
        try oracle.finalize(id) { okFinalize++; } catch {}
    }

    /// Oracle-offline path: jump past deadline + grace and void.
    function voidEvent(uint256 e) external {
        calls++;
        bytes32 id = evs[e % evs.length];
        IOracleManager.EventInfo memory ev = oracle.getEvent(id);
        if (ev.status != IOracleManager.Status.Registered) return;
        vm.warp(uint256(ev.reportDeadline) + 1 days + 1);
        try oracle.voidIfUnreported(id) { okVoid++; } catch {}
    }

    function warp(uint256 dt) external {
        calls++;
        vm.warp(block.timestamp + bound(dt, 1, 2 days));
    }
}

/// @notice Solvency invariants. Run: forge test --match-contract InvariantsTest -vv
contract InvariantsTest is AegisBase {
    Handler h;

    function setUp() public override {
        super.setUp();
        bytes32 ev2 = keccak256("EV2");
        bytes32 ev3 = keccak256("EV3");
        vm.startPrank(admin);
        oracle.registerEvent(ev2, startTime + 1 days, deadline + 2 days);
        oracle.registerEvent(ev3, startTime + 2 days, deadline + 3 days);
        vm.stopPrank();

        address[] memory actors = new address[](4);
        actors[0] = lp2; actors[1] = alice; actors[2] = bob; actors[3] = lp1;
        bytes32[] memory evs = new bytes32[](3);
        evs[0] = EV1; evs[1] = ev2; evs[2] = ev3;
        h = new Handler(usdc, pool, oracle, pm, cs, reporter, actors, evs);
        targetContract(address(h));
        vm.writeFile("../simulations/output/invariant_activity.jsonl", "");
    }

    /// writes how many calls actually SUCCEEDED in the last run (proves the invariants were exercised)
    function afterInvariant() public {
        string memory j = string.concat(
            '{"okDeposit":', vm.toString(h.okDeposit()),
            ',"okWithdraw":', vm.toString(h.okWithdraw()),
            ',"okBuy":', vm.toString(h.okBuy()),
            ',"okReport":', vm.toString(h.okReport()),
            ',"okFinalize":', vm.toString(h.okFinalize()),
            ',"okVoid":', vm.toString(h.okVoid()),
            ',"okSettle":', vm.toString(h.okSettle()), '}'
        );
        vm.writeLine("../simulations/output/invariant_activity.jsonl", j);
    }

    /// cash held == NAV + unearned premium + pending payouts (no donations in handler)
    function invariant_cashEqualsNavPlusOwed() public view {
        uint256 bal = usdc.balanceOf(address(pool));
        assertEq(bal, pool.totalAssets() + pool.unearnedPremium() + pool.pendingPayouts());
    }

    /// reserved liabilities never exceed utilization cap x NAV
    function invariant_utilizationCapHolds() public view {
        assertLe(pool.reservedLiabilities() * 10_000, pool.totalAssets() * pool.utilCapBps());
    }

    /// the pool is always solvent: cash covers owed amounts and NAV covers open liabilities
    function invariant_alwaysSolvent() public view {
        assertTrue(pool.isSolvent());
    }

    /// pending payouts can always be paid from cash
    function invariant_pendingPayoutsFunded() public view {
        assertGe(usdc.balanceOf(address(pool)), pool.pendingPayouts());
    }
}
