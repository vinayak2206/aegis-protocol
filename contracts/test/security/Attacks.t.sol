// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AegisBase} from "../Base.t.sol";
import {MockUSDC} from "../../src/mocks/MockUSDC.sol";
import {MockHookUSDC, ITokenHook} from "../../src/mocks/MockHookUSDC.sol";
import {OracleManager} from "../../src/OracleManager.sol";
import {ClaimSettlement} from "../../src/ClaimSettlement.sol";
import {PolicyManager} from "../../src/PolicyManager.sol";
import {RiskPool} from "../../src/RiskPool.sol";
import {Roles, AegisAccess, IOracleManager, IRiskPool} from "../../src/interfaces/IAegis.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {IPolicyManager} from "../../src/interfaces/IAegis.sol";

/// @notice Attack simulations. Each test documents the attack and asserts the protocol rejects it.
contract AttacksTest is AegisBase {
    function _unauth(bytes32 role) internal view returns (bytes memory) {
        return abi.encodeWithSelector(AegisAccess.Unauthorized.selector, role, attacker);
    }

    /// @dev AegisTreasury uses OpenZeppelin's onlyRole, which has a different error than AegisAccess.
    function _acUnauth(address who, bytes32 role) internal pure returns (bytes memory) {
        return abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, who, role);
    }

    // 1. Unauthorized oracle submission
    function test_attack_unauthorizedReport() public {
        vm.warp(startTime + 1);
        vm.prank(attacker);
        vm.expectRevert(_unauth(Roles.REPORTER));
        oracle.submitReport(EV1, true, 999);
    }

    // 2. Duplicate / conflicting report after the first one
    function test_attack_secondReportRejected() public {
        vm.warp(startTime + 1);
        vm.startPrank(reporter);
        oracle.submitReport(EV1, false, 10);
        vm.expectRevert(abi.encodeWithSelector(OracleManager.WrongStatus.selector, IOracleManager.Status.Reported));
        oracle.submitReport(EV1, true, 999);
        vm.stopPrank();
    }

    // 3. Finalized result cannot be modified or re-finalized
    function test_attack_finalizedIsImmutable() public {
        _reportAndFinalize(EV1, false);
        vm.prank(reporter);
        vm.expectRevert(abi.encodeWithSelector(OracleManager.WrongStatus.selector, IOracleManager.Status.Finalized));
        oracle.submitReport(EV1, true, 1);
        vm.expectRevert(abi.encodeWithSelector(OracleManager.WrongStatus.selector, IOracleManager.Status.Finalized));
        oracle.finalize(EV1);
        vm.prank(guardian);
        vm.expectRevert(abi.encodeWithSelector(OracleManager.WrongStatus.selector, IOracleManager.Status.Finalized));
        oracle.emergencyVoid(EV1);
    }

    // 4. Report before event start / after deadline
    function test_attack_reportTimingEnforced() public {
        vm.prank(reporter);
        vm.expectRevert(OracleManager.EventNotStarted.selector);
        oracle.submitReport(EV1, true, 1);
        vm.warp(deadline + 1);
        vm.prank(reporter);
        vm.expectRevert(OracleManager.ReportDeadlinePassed.selector);
        oracle.submitReport(EV1, true, 1);
    }

    // 5. Early finalization (skip dispute window)
    function test_attack_finalizeBeforeDisputeWindow() public {
        vm.warp(startTime + 1);
        vm.prank(reporter);
        oracle.submitReport(EV1, true, 999);
        vm.expectRevert(OracleManager.DisputeWindowOpen.selector);
        oracle.finalize(EV1);
    }

    // 6. Duplicate claim
    function test_attack_duplicateClaim() public {
        uint256 id = _buy(alice, EV1, 200e6);
        _reportAndFinalize(EV1, true);
        cs.settle(id);
        uint256 bal = usdc.balanceOf(alice);
        vm.expectRevert(ClaimSettlement.PolicyNotActive.selector);
        cs.settle(id);
        assertEq(usdc.balanceOf(alice), bal);
    }

    // 7. Claim before the event is final
    function test_attack_settleBeforeFinal() public {
        uint256 id = _buy(alice, EV1, 200e6);
        vm.expectRevert(abi.encodeWithSelector(ClaimSettlement.EventNotFinal.selector, IOracleManager.Status.Registered));
        cs.settle(id);
    }

    // 8. Buying after the outcome is knowable (post-start purchase)
    function test_attack_buyAfterEventStart() public {
        vm.warp(startTime + 1);
        vm.prank(attacker);
        vm.expectRevert(PolicyManager.PurchaseWindowClosed.selector);
        pm.buyPolicy(1, EV1, 100e6, type(uint256).max);
    }

    // 9. Buying on a reported/finalized/unregistered event
    function test_attack_buyOnClosedOrUnknownEvent() public {
        vm.prank(attacker);
        vm.expectRevert(PolicyManager.EventNotOpen.selector);
        pm.buyPolicy(1, keccak256("nope"), 100e6, type(uint256).max);
    }

    // 10. Settlement role forgery
    function test_attack_forgeSettlementCalls() public {
        uint256 id = _buy(alice, EV1, 200e6);
        vm.startPrank(attacker);
        vm.expectRevert(_unauth(Roles.SETTLEMENT));
        pm.markSettled(id, IPolicyManager.PolicyStatus.Paid);
        vm.expectRevert(_unauth(Roles.SETTLEMENT));
        pool.payout(attacker, 100e6);
        vm.stopPrank();
    }

    // 11. Withdrawal exceeding available liquidity (+ run on the pool)
    function test_attack_withdrawalRun() public {
        for (uint256 j; j < 20; j++) _buy(alice, EV1, 1_000e6);
        _deposit(lp2, 10_000e6);
        vm.warp(block.timestamp + 1 days);
        uint256 lp1Shares = pool.balanceOf(lp1);
        vm.prank(lp1);
        vm.expectRevert();
        pool.redeem(lp1Shares, lp1, lp1); // full exit is blocked: capital backs open policies
        assertGe(pool.nav(), pool.requiredNav());
    }

    // 12. Just-in-time LP: deposit after a 'not triggered' report, then exit instantly
    function test_attack_jitLiquidityBlockedByLock() public {
        _buy(alice, EV1, 200e6);
        vm.warp(startTime + 1);
        vm.prank(reporter);
        oracle.submitReport(EV1, false, 1);
        _deposit(attacker, 50_000e6);
        vm.warp(block.timestamp + 1 hours + 1);
        oracle.finalize(EV1);
        assertEq(pool.maxWithdraw(attacker), 0, "locked: cannot exit right after capturing premium");
    }

    // 12b. Exit-before-loss: LP sees a public 'triggered' report and tries to leave before the loss is booked
    function test_attack_exitBeforeLoss_blockedWhileReportOpen() public {
        _buy(alice, EV1, 200e6);
        vm.warp(startTime + 1);
        vm.prank(reporter);
        oracle.submitReport(EV1, true, 999);
        assertEq(oracle.unresolvedReports(), 1);
        assertEq(pool.maxWithdraw(lp1), 0);
        assertEq(pool.maxRedeem(lp1), 0);
        vm.warp(block.timestamp + 1 hours + 1);
        oracle.finalize(EV1); // loss is booked in this same transaction
        assertEq(oracle.unresolvedReports(), 0);
        assertEq(SEED - pool.nav(), 187e6, "NAV already reflects the payout before anyone can exit");
        assertGt(pool.maxWithdraw(lp1), 0);
    }

    // 13. Share transfer to a fresh address does not bypass the lock
    function test_attack_lockBypassViaTransfer() public {
        _deposit(attacker, 50_000e6);
        address fresh = makeAddr("fresh");
        uint256 sh = pool.balanceOf(attacker);
        vm.prank(attacker);
        pool.transfer(fresh, sh);
        assertEq(pool.maxWithdraw(fresh), 0);
    }

    // 14. Depositing on behalf of someone else (lock griefing) is rejected
    function test_attack_lockGriefing() public {
        vm.prank(attacker);
        vm.expectRevert(RiskPool.ReceiverMustBeCaller.selector);
        pool.deposit(1e6, lp1);
    }

    // 15. Unauthorized pause / unpause; guardian cannot unpause
    function test_attack_pauseControls() public {
        vm.prank(attacker);
        vm.expectRevert(_acUnauth(attacker, Roles.GUARDIAN));
        treasury.pause();
        vm.prank(guardian);
        treasury.pause();
        bytes32 adminRole = treasury.DEFAULT_ADMIN_ROLE();
        vm.prank(guardian);
        vm.expectRevert(_acUnauth(guardian, adminRole)); // guardian can pause, never unpause
        treasury.unpause();
        vm.prank(admin);
        treasury.unpause();
    }

    // 16. Emergency pause blocks intake but never traps claims
    function test_pause_blocksIntake_butClaimsStillPay() public {
        uint256 id = _buy(alice, EV1, 200e6);
        _reportAndFinalize(EV1, true);
        vm.prank(guardian);
        treasury.pause();

        vm.prank(bob);
        vm.expectRevert(AegisAccess.ProtocolPaused.selector);
        pm.buyPolicy(1, EV1, 100e6, type(uint256).max);
        vm.prank(lp2);
        vm.expectRevert();
        pool.deposit(1e6, lp2);

        uint256 before = usdc.balanceOf(alice);
        cs.settle(id); // still works under pause
        assertEq(usdc.balanceOf(alice) - before, 200e6);
    }

    // 17. Compromised reporter: pause freezes finalization so a bad report cannot become final
    function test_compromisedReporter_pauseBlocksFinalize() public {
        vm.warp(startTime + 1);
        vm.prank(reporter);
        oracle.submitReport(EV1, true, 999);
        vm.prank(guardian);
        treasury.pause();
        vm.warp(block.timestamp + 2 hours);
        vm.expectRevert(AegisAccess.ProtocolPaused.selector);
        oracle.finalize(EV1);
    }

    // 18. Parameter tampering
    function test_attack_paramTampering() public {
        vm.startPrank(attacker);
        vm.expectRevert(_unauth(Roles.PARAM_ADMIN));
        oracle.setWindows(0, 0);
        vm.expectRevert(_unauth(Roles.PRODUCT_ADMIN));
        pm.registerProduct(2, "evil", 0, true);
        vm.expectRevert(_unauth(Roles.EVENT_ADMIN));
        oracle.registerEvent(keccak256("x"), uint64(block.timestamp + 1 days), uint64(block.timestamp + 2 days));
        vm.stopPrank();
    }

    // 19. Treasury fee theft
    function test_attack_treasuryTheft() public {
        _buy(alice, EV1, 200e6);
        vm.prank(attacker);
        vm.expectRevert(_acUnauth(attacker, Roles.TREASURER));
        treasury.withdrawFees(attacker, 1);
        vm.prank(attacker);
        vm.expectRevert(_acUnauth(attacker, Roles.POLICY_MANAGER));
        treasury.recordFee(1);
    }
}

/// @notice Reentrancy: a token with recipient hooks lets a malicious holder re-enter settle() during payout.
contract ReentrancyAttackTest is AegisBase, ITokenHook {
    uint256 public targetPolicy;
    uint256 public reentryAttempts;
    bool public reentrySucceeded;

    function _deployToken() internal override returns (MockUSDC) {
        return new MockHookUSDC();
    }

    function onTokenReceived(uint256) external override {
        if (msg.sender != address(usdc) || targetPolicy == 0) return;
        reentryAttempts++;
        try cs.settle(targetPolicy) {
            reentrySucceeded = true;
        } catch {}
    }

    function test_reentrancy_duringPayout_isBlocked() public {
        // the attacker contract (this) is the policy holder
        usdc.mint(address(this), 10_000e6);
        usdc.approve(address(pm), type(uint256).max);
        uint256 id = pm.buyPolicy(1, EV1, 200e6, type(uint256).max);
        _reportAndFinalize(EV1, true);
        targetPolicy = id;

        uint256 before = usdc.balanceOf(address(this));
        cs.settle(id);
        assertGt(reentryAttempts, 0, "hook fired: attack was actually attempted");
        assertFalse(reentrySucceeded, "re-entrant settle must fail");
        assertEq(usdc.balanceOf(address(this)) - before, 200e6, "paid exactly once");
        assertEq(pool.totalClaimsPaid(), 200e6);
    }
}
