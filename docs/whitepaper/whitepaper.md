---
title: "AEGIS Protocol"
subtitle: "Fully Reserved Parametric Insurance with a Fail-Safe Oracle State Machine"
author: "Technical whitepaper, prototype v0.1. Principle of Blockchain Technology (001), Fall 2026. Project level: Level 3, Advanced Protocol."
---

*Status of this document.* Items marked **[IMPLEMENTED]** exist in the repository and were executed. Items marked **[PLANNED]** do not exist. Every number in Sections 8, 10 and 12 was produced by running the code (Foundry tests, a Python Monte Carlo, and a live run on a local Anvil chain). The protocol was not deployed to a public testnet, not formally verified and not independently audited. The oracle is simulated and trusted.

# 1. Executive Summary

AEGIS is a parametric insurance protocol. A buyer pays a premium for a fixed payout if a defined event occurs; the prototype product is "flight delayed more than 180 minutes". Liquidity providers (LPs) deposit a test stablecoin into a pool that underwrites the policies. A designated reporter publishes the outcome, a dispute window runs, and then anyone can trigger the payout. No person approves individual claims.

The contribution is the combination of three mechanisms, each tested rather than asserted:

1. **Conservative solvency accounting.** Every unit of coverage is reserved 100% against LP capital before a policy is sold. Unearned premium is never counted as backing, and withdrawals cannot take capital that backs open policies.
2. **A fail-safe oracle state machine.** Late, missing, disputed or duplicated reports end in a refund or no payout, never in an unsafe payout. *Finalized* and *Voided* are terminal.
3. **Atomic accounting at finality.** The pool books each event's gain or loss in the same transaction that makes the outcome final, and LP withdrawals freeze while any outcome is public but not final. This closes an exit-before-loss attack found during design review.

**Research question.** How can parametric insurance combine liquidity management, verifiable event data, risk pricing and automatic settlement while remaining solvent and resistant to manipulation?

**Headline results (measured).** All 50 forge tests pass (49 test functions plus one invariant test that checks 4 invariants, 53 functions in total), including 21 security tests. Four solvency invariants held across 256 randomized runs (12,800 calls). A full lifecycle (purchase, report, finalize, settle) was executed with real transactions on a local Anvil chain. A Monte Carlo of the accounting rules shows that LPs still lose in about 27% of simulated years even when premiums are priced correctly, because all policies on one event pay together. The prototype's main limitation is that the reporter is trusted.

# 2. Problem Statement

Conventional claims are manual, slow and opaque, and a policyholder cannot see whether the insurer holds reserves. Parametric products remove claim adjustment by paying on a measurable trigger, but moving them on-chain creates specific failure modes:

- **Oversold pools:** selling more coverage than capital can honour.
- **Exit-before-loss:** LPs withdrawing after an adverse outcome is public but before its cost is booked.
- **Manipulated, missing or duplicated event data.**
- **Settlement loops** that let one bad recipient block everyone.
- **Just-in-time liquidity:** depositing after a favourable outcome is known, to capture the premium.

# 3. Market and Existing-System Limitations

Traditional insurers offer discretion, delay and opaque reserves. Several on-chain cover protocols rely on governance votes to decide claims or on partially reserved capital, which concentrates trust in token holders and leaves payouts dependent on pool sentiment. AEGIS takes a narrower and more testable position: no discretionary claims, full reservation, and one explicit trusted-reporter assumption. We make no claim of superiority over deployed systems; this prototype is smaller, unaudited and tested only locally.

# 4. Proposed Solution

Users buy policies priced on-chain. LPs deposit and receive ERC-4626 shares. A reporter publishes the outcome; after a dispute window anyone settles any policy, and funds always go to the policy holder. There is no governance token: roles plus an optional timelock are sufficient, and a token would add attack surface without improving the protocol.

# 5. Protocol Architecture **[IMPLEMENTED]**

![System architecture. Solid arrows are calls; the dashed arrow is a read that freezes LP withdrawals while any outcome is unresolved.](figs/fig1.png){width=6.3in}

The system has four layers. **(1) Frontend:** a Next.js application with nine pages (landing, dashboard, marketplace, my policies, liquidity, oracle, claims, analytics, administration). It reads contract state every few seconds through wagmi and viem and submits only user-signed transactions; it never decides a price or a payout. **(2) Contracts:** six contracts plus a test token, summarised below. **(3) Chain:** a local Anvil node (chain ID 31337); a Sepolia deployment script exists but was not run. **(4) Off-chain evaluation:** Foundry tests, a Monte Carlo model and stress-test JSON files, shown on the analytics page and labelled as simulated.

| Contract | Responsibility | Key functions |
|---|---|---|
| `PolicyManager` | Products, policy creation, one-way status | `buyPolicy`, `markSettled`, `getPolicy` |
| `RiskPool` | ERC-4626 vault; NAV, reserved liabilities, per-event aggregates | `reserve`, `onEventResolved`, `payout`, `refund`, `maxWithdraw` |
| `OracleManager` | Event state machine, dispute window, voiding | `registerEvent`, `submitReport`, `dispute`, `finalize`, `voidIfUnreported`, `emergencyVoid` |
| `ClaimSettlement` | Permissionless, per-policy settlement; idempotent accounting | `finalizeAccounting`, `settle` |
| `PremiumCalculator` | Bounded integer pricing | `quote`, `setParams` |
| `AegisTreasury` | Fee custody, role registry, global pause | `recordFee`, `withdrawFees`, `pause`, `unpause` |
| `MockUSDC` | 6-decimal test stablecoin (open mint, local use only) | `mint` |

**Roles.** All roles live in `AegisTreasury` so there is one place to audit.

| Role | Power |
|---|---|
| `DEFAULT_ADMIN` | Grants roles; the only role that can unpause (a timelock in production) |
| `GUARDIAN` | Pause; void a non-final event. Cannot unpause |
| `PARAM_ADMIN` | Pricing, caps and windows (timelock in production) |
| `PRODUCT_ADMIN`, `EVENT_ADMIN` | Register products and events |
| `REPORTER`, `DISPUTER`, `RESOLVER` | Submit outcomes; freeze a report; decide a dispute |
| `POLICY_MANAGER`, `SETTLEMENT` | Held by contracts only; guard the pool's internal hooks |
| `TREASURER` | Withdraw protocol fees |

**Purchase-to-settlement flow.**

| Step | Caller | Action | Effect |
|---|---|---|---|
| 1 | Buyer | `buyPolicy` | Price quoted on-chain; risk premium to pool, fee to treasury; coverage reserved if caps allow |
| 2 | Reporter | `submitReport` | Outcome recorded after event start; dispute window opens; LP withdrawals freeze |
| 3 | Disputer | `dispute` (optional) | Report frozen until the resolver decides |
| 4 | Anyone | `finalize` | State becomes final and the pool books gain or loss in the same transaction |
| 5 | Anyone | `settle` | Policy status set first, then the holder is paid, refunded or the policy lapses |

# 6. Smart Contract Design **[IMPLEMENTED]**

The contracts are Solidity 0.8.24 with checked arithmetic, built on OpenZeppelin v5 (`ERC4626`, `AccessControl`, `Pausable`, `ReentrancyGuard`, `SafeERC20`, `Math`). A `TimelockController` is wired in the deploy script behind a switch.

- **One-way state.** A policy moves from *Active* to exactly one of *Paid*, *Lapsed* or *Refunded*.
- **Pull-based settlement.** `settle(policyId)` handles one policy, so there is no loop an attacker can block.
- **Checks-effects-interactions.** Status changes before any transfer; `settle`, `payout` and `refund` are also `nonReentrant`.
- **Slippage guard.** `buyPolicy` takes a `maxPremium` argument, so a parameter change cannot raise the price between signing and mining.
- **Guardian limits.** The guardian can pause but cannot unpause, so a compromised guardian can delay the system but not silently re-enable a compromised one. Pausing blocks purchases, deposits, reports and finalization but never blocks claims or withdrawals.
- **Policies are plain structs**, not NFTs, to keep claims simple (an NFT is an optional extension).

![Policy lifecycle. Status changes only through ClaimSettlement and never goes back to Active.](figs/fig3.png){width=4.6in}


# 7. Oracle Verification Architecture **[IMPLEMENTED, simulated]**

![Oracle state machine. Dashed edges are fail-safe paths that end in refunds, never payouts.](figs/fig2.png){width=5.4in}

Reports are accepted only from the `REPORTER` role, only once per event, and only between event start and report deadline. `finalize` is permissionless after the dispute window and is blocked while the protocol is paused, so a guardian can stop a suspicious report from becoming final. If no report arrives, anyone can void the event and policyholders are refunded their risk premium.

**Trust model.** The reporter is a trusted party and the oracle is **not** independently verified. The dispute window delays damage from a wrong report; it does not remove the trust. If the reporter, disputer and resolver are all compromised, false payouts are possible. The `IOracleManager` interface is shaped so an independent oracle network could replace the reporter; that integration and a multi-reporter quorum are **[PLANNED]**. In the local demonstration one key held all operator roles.

# 8. Insurance Liquidity and Solvency Model **[IMPLEMENTED]**

Let C be cash, U unearned net premium, P pending payouts and L reserved liabilities. Pool NAV = C − U − P prices LP shares.

![Where each dollar sits. Premium is held as U until its event resolves; coverage is reserved as L from the moment of purchase.](figs/fig4.png){width=6.3in}

| Event | L | U | P | NAV effect |
|---|---|---|---|---|
| Purchase (coverage c, premium r) | +c | +r | 0 | none |
| Finalized, triggered | −c | −r | +c | −(c − r) at finalization |
| Finalized, not triggered | −c | −r | 0 | +r |
| Voided | −c | −r | +r | none |
| Payout or refund paid | 0 | 0 | −amount | none |

**Rules.** A purchase requires L + c ≤ 0.8 × NAV and per-event coverage ≤ 20% of NAV. A withdrawal requires NAV after withdrawal ≥ L / 0.8. Premium becomes LP-owned only when its event resolves. For a triggered event NAV falls by (c − r) and L falls by c, so NAV − L changes by +r ≥ 0: a payout never worsens the solvency margin.

**Three design points that came from attacking our own design:**

1. **Exit-before-loss.** If accounting ran only when a user settles, an LP could withdraw after seeing a public "triggered" report but before the loss is booked. AEGIS books per-event accounting in the same transaction that makes the outcome final, and freezes withdrawals while any outcome is Reported or Disputed.
2. **Just-in-time liquidity.** A deposit lock (default one day) prevents depositing after a "not triggered" report to capture premium and leaving at once. A fresh account that receives shares inherits the sender's lock, and deposits must be made for oneself so nobody can grief another LP's lock.
3. **First-depositor inflation.** ERC-4626 virtual shares (decimals offset 6) make donation attacks unprofitable; a test covers it.

Insolvency pro-rating is **not implemented**. Under the reservation rule a shortfall is unreachable except through events outside the model, such as a stablecoin losing its peg.

# 9. Dynamic Risk Pricing **[IMPLEMENTED]**

risk = ceil(c × p × m × d); fee = ceil(risk × feeBps / 10,000); total = risk + fee. Here p is the modelled event probability, m a loading multiplier and d an exposure-window factor (+1% per day in the demo configuration, capped at 3×).

| Input | Bound |
|---|---|
| p | 0.1% to 50% |
| m | 1.0× to 5.0× |
| fee | 0% to 20% of risk |
| duration slope | 0 to 5% per day |
| result | risk > 0 and total < coverage |

Only `PARAM_ADMIN` can change parameters, all rounding is up (in the pool's favour), and the price is recomputed on-chain at purchase. **Worked example from the live run:** coverage 200 USDC, p = 5%, m = 1.30, fee 10%, a window just under two days. The contract quoted risk premium 13.26, fee 1.33, total 14.58. With no window factor the figure is 13.00 + 1.30 = 14.30, which the unit test asserts. The model is illustrative, not actuarial: p is an input, not estimated from data.

# 10. Tokenomics and Economic Sustainability

**No protocol token, by design.** LP shares (ERC-4626) represent pool ownership and the stablecoin is a test token. A speculative governance token would add attack surface and no function the roles and timelock do not already provide.

**Value flows.** Of each premium, the risk portion goes to the pool and is held as unearned premium until the event resolves; the 10% protocol fee goes to the treasury at once. In the live run, 14.58 paid split into 13.26 to the pool and 1.33 to the treasury. If the event does not trigger, the 13.26 becomes LP revenue; if it triggers, the pool pays the 200 coverage, a net loss of 186.74 shared by all LPs; if it is voided, 13.26 is refunded and the fee is kept. Defaults: pool seed 100,000, maximum coverage per policy 1,000, utilization cap 80%, per-event cap 20%, deposit lock one day.

**Monte Carlo (executed; models the accounting rules, not the contracts).** 52 weekly events, 2,000 paths per cell, fixed seed 20261205, 150 policies of 200 demanded per event, priced at p = 5% with 1.3× loading. Mean returns assume demand fills the caps every week, which is optimistic.

| Pool size | True p | Mean return | P(LP loss) | Avg. max drawdown | Purchases rejected |
|---|---|---|---|---|---|
| 20,000 | 2% | 56.8% | 2.5% | 14.4% | 83.6% |
| 20,000 | 5% | 15.9% | 26.9% | 27.6% | 85.9% |
| 20,000 | 8% | −14.5% | 61.8% | 39.8% | 87.9% |
| 20,000 | 12% | −42.0% | 87.0% | 54.9% | 90.0% |
| 100,000 | 2% | 59.0% | 1.4% | 13.4% | 17.5% |
| 100,000 | 5% | 16.3% | 26.8% | 28.0% | 28.7% |
| 100,000 | 8% | −15.3% | 62.4% | 40.6% | 38.8% |
| 100,000 | 12% | −44.4% | 89.5% | 56.5% | 49.4% |
| 500,000 | 2% | 14.3% | 1.7% | 3.9% | 0.0% |
| 500,000 | 5% | 4.7% | 26.6% | 8.8% | 0.0% |
| 500,000 | 8% | −4.9% | 62.0% | 14.2% | 0.0% |
| 500,000 | 12% | −17.0% | 87.6% | 23.0% | 0.0% |

**Interpretation.** Pool size changes drawdown and how much demand is served, but barely changes the probability of a losing year (about 27% at correct pricing for every size). That probability is driven by correlation: every policy on one event pays together. Underpricing (true p of 8% or more) makes most years lose. Pricing accuracy and event diversification matter more than capital. When premium exceeds claims NAV rises; when claims exceed premium NAV falls for all LPs at once; simultaneous claims are bounded by the per-event cap; and when liquidity is low, purchases are rejected rather than oversold. Returns shown are simulated and are not a promise to LPs.

# 11. Security Threat Model

Twenty threats are mapped to controls and tests in the repository (`docs/security/threat-model.md`). The most important are below.

| Threat | Control | Test result |
|---|---|---|
| Unauthorized or duplicate oracle report | `REPORTER` role; one report per event | Rejected (`Unauthorized`, `WrongStatus`) |
| Changing a final result; finalizing twice | `Finalized` and `Voided` are terminal | Rejected |
| Reporting outside event start and deadline | Time checks | Rejected |
| Duplicate claim | Status set before transfer | Rejected (`PolicyNotActive`) |
| Reentrancy during payout | Checks-effects-interactions plus `nonReentrant` | Hook-token attack blocked, paid once |
| Buying after the outcome is knowable | Purchase cutoff; event must be Registered | Rejected |
| Forged settlement or payout calls | `SETTLEMENT` role | Rejected |
| Withdrawal run; liquidity exhaustion | `maxWithdraw` limited to free capital | Capped |
| Exit-before-loss | Atomic accounting; withdrawal freeze | Blocked |
| Just-in-time liquidity; lock bypass; lock griefing | Deposit lock; inherited lock; self-deposit only | Blocked |
| Parameter, product, event or treasury tampering | Role checks; hard bounds | Rejected |
| Pause abuse | Guardian cannot unpause; claims and withdrawals unaffected | Verified |
| Compromised reporter | Dispute window; pause blocks finalize | Loss 0 with a timely dispute |
| Oracle outage | `voidIfUnreported` then refund | Refunded; NAV unchanged |
| First-depositor inflation | ERC-4626 virtual shares | Victim keeps value |
| Price change between quote and mining | `maxPremium` slippage guard | Rejected |

**Residual risks (not hidden):**

- The reporter is trusted. A false result pays out unless a disputer acts inside the window.
- The guardian can void non-final events. The direction is safe (refunds) but it can deny a legitimate payout.
- Withdrawals freeze during any open report, including a disputed one, until the resolver acts or the guardian voids.
- The demonstration gave all operator roles to one key.
- The protocol fee is not refunded on voided policies.
- Shares can be moved to an account that already holds shares to bypass the lock-inheritance rule; the impact is bounded by the one-day lock.
- No stablecoin depeg handling, no MEV protection beyond the slippage guard, no formal verification, no independent audit, and Slither static analysis was not run.
- The frontend depends on third-party wallet libraries with known advisories (including Next.js 14.2.15). It is a local demonstration interface and is not hardened.

# 12. Experimental Evaluation

All results were generated by `forge test`, `scripts/run-all-experiments.sh` and a live local-chain run.

**12.1 Automated tests.** All 50 forge tests pass across 7 suites. Forge counts the invariant suite as one test, so the source holds 53 functions (49 tests plus 4 invariants). They cover unit tests, the integration lifecycle, 21 security tests (20 in the main attack suite plus a reentrancy test that uses a token with recipient hooks), fuzz tests (512 runs each), invariant tests and stress scenarios. Four invariants held across 256 runs of 50 calls each (12,800 calls): cash equals NAV plus unearned plus pending; reserved × 10,000 ≤ NAV × cap; the pool is always solvent; pending payouts never exceed cash.

The invariant handler swallows rejected calls, so we counted what actually succeeded (summed over 257 runs of one recorded execution; the counts differ from run to run because Foundry randomises the inputs). A first version reached no resolution paths, which the counters exposed; it was then fixed.

| Action | Successful calls | Runs where it occurred |
|---|---|---|
| Deposit | 2,313 | 257 |
| Withdraw | 663 | 203 |
| Buy policy | 1,010 | 256 |
| Oracle report | 393 | 217 |
| Finalize | 382 | 215 |
| Void (oracle offline) | 365 | 241 |
| Settle (payout, refund or lapse) | 464 | 248 |

This is randomized state exploration, not a proof of the invariants.

**12.2 Coverage** (`forge coverage`, source contracts only).

| Contract | Lines | Branches |
|---|---|---|
| ClaimSettlement | 100.0% | 92.3% |
| PremiumCalculator | 100.0% | 50.0% |
| RiskPool | 95.7% | 71.4% |
| PolicyManager | 94.4% | 57.1% |
| OracleManager | 89.4% | 50.0% |
| AegisTreasury | 68.4% | 0.0% |

Branch coverage of several contracts is low; these are known gaps.

**12.3 Stress scenarios** (executed in Foundry).

| Scenario | Outcome |
|---|---|
| Maximum exposure: 20 policies of 1,000 on one event, all trigger | NAV 100,000 → 81,300 (= 100,000 − 20,000 payouts + 1,300 premium); pending 20,000 after finalization, 0 after settlement; solvent throughout |
| Withdrawal pressure at 40% utilization (NAV 50,000, reserved 20,000) | LP requested 50,000; contract allowed 25,000 |
| Compromised reporter, timely dispute | Loss to the pool: 0 |
| Compromised reporter, no dispute | The false result pays out (the stated residual risk) |
| Oracle offline | Event voided; premium refunded; LP NAV unchanged |

**12.4 Gas** (approximate, measured with `gasleft()` inside Foundry tests): deposit 130,553; `buyPolicy` 468,848; `submitReport` 113,381; `finalize` including pool accounting 172,145; `settle` for one policy 139,805. On the local chain the live `submitReport` used 107,460 and `finalize` 150,291.

**12.5 Live lifecycle on a local Anvil chain (ID 31337).** These are real transactions from one recorded run on a local, non-public chain. The demo can be repeated with the scripts in the repository, but every new run produces new hashes, and these exist only on the recording machine.

| Step | Result | Transaction hash |
|---|---|---|
| Purchase, coverage 200 | Quote 14.58; reserved 200.00; unearned 13.26; NAV unchanged | buy `0xbeb89468…afc711` |
| Unauthorized report | Rejected: `Unauthorized` | reverted |
| Report (triggered) | Accepted | `0x78e2b9ed…e51fc` |
| Finalize | Oracle, pool and settlement events in one transaction | `0xbd0e9247…8f72a` |
| Duplicate report; double finalize | Both rejected: `WrongStatus` (Finalized) | reverted |
| Settle | `ClaimPaid`, policy 1, holder `0x7099…79C8`, 200.00 | `0xf12a51a6…02657` |
| Duplicate claim | Rejected: `PolicyNotActive` | reverted |

*Full hashes.* Report: `0x78e2b9ed9f532d4ea5d79d7e56284a0f7cf53cea84ce776341a6cc86537e51fc`. Finalize: `0xbd0e92475baef85ce58d66a68ef92cc3e29032512f2e3b5c15d72461f0e8f72a`. Settle: `0xf12a51a66a85adaad1f612d6c319cd237e3b72354b3afef63608d1bad2002657`. Buy: `0xbeb89468a83ae9cdd8e9864f1b99be512ab45a127cea25bceeb98f9130afc711`.

**Reproduce:** `./scripts/run-everything.sh` re-runs the tests, gas, coverage and stress scenarios and compares them with this paper.

**Not demonstrated:** a Sepolia or other public-testnet deployment, Slither static analysis, and formal verification.

# 13. Limitations and Future Development

**Implemented:** all contracts above, the tests, the Monte Carlo, a nine-page frontend, and the local lifecycle. **Not implemented:** independent oracle integration, a reporter quorum, fee refunds on voided policies, a withdrawal queue, policy NFTs, signed reports, depeg handling, a public-testnet deployment, an audit and formal verification.

Pricing is not actuarial. The Monte Carlo is a simplification (fully correlated policies per event, independent events, demand that fills the caps). The invariant handler explores randomly and does not prove the invariants. Gas figures are approximate.

| Phase | Work | Status |
|---|---|---|
| 1 | Contracts, tests, local demo, whitepaper | Done |
| 2 | Independent oracle adapter and reporter quorum (largest residual risk) | Planned |
| 3 | Branch-coverage and mutation testing, Slither, external review | Planned |
| 4 | Event diversification and correlation-aware pricing | Planned |
| 5 | Testnet deployment with split operator keys and a timelock | Planned |

# 14. Conclusion

AEGIS shows that full reservation, accounting that is atomic with finality and a fail-safe oracle state machine keep a parametric pool solvent under the stated assumptions, and it ships the tests, simulations and a live local run that let a reader check this. Its security rests on a trusted reporter until an independent oracle is integrated, and its economics show that pricing accuracy and event diversification, not pool size, decide whether LPs earn a return.

# 15. References

1. EIP-4626: Tokenized Vaults. https://eips.ethereum.org/EIPS/eip-4626
2. EIP-20: Token Standard. https://eips.ethereum.org/EIPS/eip-20
3. OpenZeppelin Contracts v5 documentation (ERC4626, AccessControl, TimelockController, ReentrancyGuard).
4. OpenZeppelin, "A Novel Defense Against ERC4626 Inflation Attacks" (virtual shares and decimals offset).
5. Foundry Book: fuzz and invariant testing, cheatcodes. https://book.getfoundry.sh
6. Consensys Smart Contract Best Practices (checks-effects-interactions, reentrancy).
7. Chainlink documentation (reference design for decentralized oracle networks; not integrated).
