# Threat model

Assets: LP capital, policyholder funds, correctness of oracle outcomes. Actors: policyholder, LP, reporter, disputer, guardian, admin, attacker.

| # | Threat | Control | Test |
|---|---|---|---|
| 1 | Unauthorized report | REPORTER role | `test_attack_unauthorizedReport` |
| 2 | Duplicate / conflicting report | one report per event (state machine) | `test_attack_secondReportRejected` |
| 3 | Mutate or re-finalize a final result | Finalized/Voided terminal | `test_attack_finalizedIsImmutable` |
| 4 | Report outside [start, deadline] | timing checks | `test_attack_reportTimingEnforced` |
| 5 | Skip dispute window | `finalize` requires window elapsed | `test_attack_finalizeBeforeDisputeWindow` |
| 6 | Duplicate claim | status set to non-Active before transfer | `test_attack_duplicateClaim` |
| 7 | Claim before final | `EventNotFinal` | `test_attack_settleBeforeFinal` |
| 8 | Buy after outcome knowable | purchase cutoff + status Registered | `test_attack_buyAfterEventStart`, `..buyOnClosedOrUnknownEvent` |
| 9 | Forge settlement / payout calls | SETTLEMENT role | `test_attack_forgeSettlementCalls` |
| 10 | Withdrawal run / liquidity exhaustion | `maxWithdraw ≤ freeCapital` | `test_attack_withdrawalRun`, stress |
| 11 | JIT liquidity to capture premium | deposit lock | `test_attack_jitLiquidityBlockedByLock` |
| 12 | **Exit-before-loss** | accounting atomic with finality; withdrawals frozen while outcome unresolved | `test_attack_exitBeforeLoss_blockedWhileReportOpen` |
| 13 | Lock bypass by share transfer / griefing | fresh account inherits lock; deposit receiver must be caller | `..lockBypassViaTransfer`, `..lockGriefing` |
| 14 | Reentrancy during payout | CEI + `nonReentrant` on settle/payout/refund | `ReentrancyAttackTest` (hook token) |
| 15 | Unauthorized params / products / events / fees | role checks; bounds | `test_attack_paramTampering`, `..treasuryTheft`, `PremiumCalculator.t.sol` |
| 16 | Pause abuse | guardian cannot unpause; pause never blocks claims or withdrawals | `test_attack_pauseControls`, `test_pause_blocksIntake_butClaimsStillPay` |
| 17 | Compromised reporter | dispute window + pause blocks finalize | `test_compromisedReporter_pauseBlocksFinalize`, stress |
| 18 | Oracle offline | `voidIfUnreported` → refund | `test_oracleOffline_voidsAndRefundsPremium` |
| 19 | First-depositor inflation | ERC-4626 virtual shares (offset 6) | `test_inflationAttack_...` |
| 20 | Price change between quote and mining | `maxPremium` slippage guard | `test_purchase_slippageGuard` |

## Residual risks (do not hide these)
- **The reporter is trusted.** If the reporter lies and no disputer acts inside the window, the false result pays out. Compromise of reporter + disputer + resolver defeats the system. The oracle is simulated and provides no independent verification.
- Guardian can void non-final events: safe direction (refunds) but can deny a legitimate payout. Mitigate with a multisig.
- Withdrawals freeze during any open report, including a disputed one, until the resolver acts or the guardian voids.
- Demo deployment gives all operator roles to one key. Production would split them.
- Protocol fee is not refunded on voided policies.
- Shares can be moved to an existing holder to bypass the transfer-inheritance lock rule; impact is bounded by the 1-day lock and tiny premium per event.
- No stablecoin depeg handling, no MEV protection beyond the slippage guard, no formal verification, **no independent audit**.
- Per-event cap is relative to current NAV, so it shrinks after losses.
