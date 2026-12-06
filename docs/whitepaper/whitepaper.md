---
title: "AEGIS Protocol: Fully Reserved Parametric Insurance with a Fail-Safe Oracle State Machine"
subtitle: "Technical whitepaper, prototype version 0.1 (testnet, simulated oracle)"
---

> **Status of this document.** Sections marked **[IMPLEMENTED]** describe code in this repository. Sections marked **[PLANNED]** are not implemented. Numbers in Section 12 come from executed runs; cells marked `RUN` must be filled by pasting the output of `scripts/run-all-experiments.sh` before submission. No independent audit or formal verification has been performed.

## 1. Executive Summary
AEGIS is a parametric insurance protocol: a buyer pays a premium for a fixed payout if a defined event occurs (prototype product: a flight delayed more than 180 minutes). A pool of liquidity providers (LPs) underwrites the policies. The contribution of this prototype is the combination of three mechanisms: (i) conservative accounting that reserves 100% of coverage against LP capital, (ii) an oracle state machine in which conflicting, late or disputed reports end in refunds or no payout rather than unsafe payouts, and (iii) an evaluation suite (attack tests, invariants, stress scenarios, Monte Carlo) whose results are generated, not asserted. The oracle is simulated and trusted; the paper states what that implies.

**Research question.** How can parametric insurance combine liquidity management, verifiable event data, risk pricing and automatic settlement while remaining solvent and resistant to manipulation?

## 2. Problem Statement
Conventional claims processing is manual, slow and opaque, and policyholders cannot see whether the insurer holds reserves. Parametric products remove claim adjustment by paying on a measurable trigger, but moving them on-chain creates new failure modes: oversold pools, LPs exiting before losses are booked, manipulated or missing event data, and denial of service through settlement loops.

## 3. Market and Existing-System Limitations
Traditional insurers: delay, discretion, opaque reserves. Existing on-chain cover protocols (mutual or discretionary-claims models) often rely on governance votes for claims or on partially reserved capital. AEGIS takes a narrower stance: no discretionary claims, full reservation, one explicit trusted-reporter assumption. We do not claim superiority over deployed systems; the prototype is smaller and unaudited.

## 4. Proposed Solution
Users buy policies priced on-chain; LPs deposit a test stablecoin and receive ERC-4626 shares; a reporter publishes the event outcome; a dispute window runs; after finality anyone can settle any policy and funds go to the policyholder. There is no governance token: roles and a timelock are sufficient and a token would add attack surface without improving the protocol.

## 5. Protocol Architecture **[IMPLEMENTED]**
Six contracts plus a test token (see `docs/architecture/architecture.md` for diagrams): `PolicyManager` (products, policies), `RiskPool` (ERC-4626 vault and accounting), `OracleManager` (event state machine), `ClaimSettlement` (permissionless settlement), `PremiumCalculator` (bounded pricing), `AegisTreasury` (fee custody, role registry, global pause). The frontend only reads state and submits user-signed transactions; every financial decision is made in contracts.

## 6. Smart Contract Design **[IMPLEMENTED]**
Solidity 0.8.24 (checked arithmetic), OpenZeppelin v5 (`ERC4626`, `AccessControl`, `Pausable`, `ReentrancyGuard`, `SafeERC20`, `TimelockController` in the deploy script). Policy states are one-way (`Active → Paid | Lapsed | Refunded`) and change only through `ClaimSettlement`. Settlement is pull-based and per policy, so there is no loop an attacker can block. Checks-effects-interactions is applied: policy status changes before any transfer. A purchase carries a `maxPremium` argument so a parameter change cannot raise the price between signing and mining. Policies are plain structs, not NFTs, to keep claims simple (an NFT is an optional extension).

## 7. Oracle Verification Architecture **[IMPLEMENTED, simulated]**
States: Registered → Reported → Finalized; Reported → Disputed → Finalized or Voided; Registered → Voided (no report by deadline plus grace, or guardian emergency void). Reports are accepted only from `REPORTER`, only once per event, and only between event start and report deadline. Finalized and Voided are terminal. A `DISPUTER` can freeze a report during the window; a `RESOLVER` (a timelock in production) decides. If no report arrives, anyone can void the event and policyholders are refunded their risk premium.

**Trust model.** The reporter is a trusted party and the oracle is *not* independently verified. The dispute window delays damage from a wrong report; it does not remove the trust. If reporter, disputer and resolver are all compromised, false payouts are possible. The `IOracleManager` interface is shaped so an independent oracle network adapter could replace the reporter; that integration is **[PLANNED]**. Multi-reporter quorum is **[PLANNED]**.

## 8. Insurance Liquidity and Solvency Model **[IMPLEMENTED]**
Let C be cash, U unearned net premium, P pending payouts, L reserved liabilities. NAV = C − U − P prices LP shares. Purchases require L + c ≤ 0.8·NAV and per-event coverage ≤ 0.2·NAV; withdrawals require NAV_after ≥ L/0.8. Premium is LP-owned only when its event resolves. For a triggered event NAV falls by (c − r) and L by c, so NAV − L changes by +r ≥ 0. Two design points address attacks found during design review:

1. *Exit-before-loss.* If accounting ran only when a user settles, an LP could withdraw after seeing a public "triggered" report but before the loss is booked. AEGIS books the per-event accounting in the same transaction that makes an outcome final, and freezes withdrawals while any outcome is Reported or Disputed.
2. *Just-in-time liquidity.* A deposit lock (default 1 day) prevents depositing after a "not triggered" report to capture premium and leaving immediately.

Full tables: `docs/economics/accounting.md`. Insolvency pro-rating is **not implemented**; under the reservation rule a shortfall is unreachable except through events outside the model (for example a stablecoin depeg).

## 9. Dynamic Risk Pricing **[IMPLEMENTED]**
risk = ceil(c · p · m · d), fee = ceil(risk · feeBps), total = risk + fee, where p is the modelled event probability, m a loading multiplier in [1.0, 5.0], d an exposure-window factor (capped at 3×). All rounding is up; total must be below coverage; risk must be non-zero; only `PARAM_ADMIN` can change parameters. Example: c = 200, p = 5%, m = 1.3 gives risk 13.00, fee 1.30, total 14.30. The model is illustrative, not actuarial: p is an input, not estimated from data.

## 10. Tokenomics and Economic Sustainability
There is no protocol token. LP shares (ERC-4626) represent pool ownership; the stablecoin is a test token. Fee: 10% of risk premium to the treasury; the rest accrues to LPs at resolution. Defaults: seed 100,000, max coverage per policy 1,000, utilization cap 80%, per-event cap 20%.

Sustainability depends on pricing accuracy. The Monte Carlo (Section 12) shows LPs still lose in about a quarter of simulated years at correctly priced 5% / 1.3× loading, because all policies on one event pay together; underpricing makes most years lose. Premium revenue exceeding claims raises NAV; claims exceeding premium lower NAV for all LPs simultaneously; simultaneous claims are bounded by the per-event cap; when liquidity is low, purchases are rejected rather than oversold; at high utilization LP withdrawals are restricted to free capital.

## 11. Security Threat Model
Twenty threats with controls and the test that exercises each are listed in `docs/security/threat-model.md` (unauthorized or duplicate reports, immutability of final results, duplicate claims, post-event purchases, forged settlement calls, withdrawal runs, JIT liquidity, exit-before-loss, lock bypass, reentrancy with a hook token, parameter tampering, pause abuse, compromised reporter, oracle outage, first-depositor inflation, price slippage). Residual risks are stated there and include the trusted reporter, guardian ability to void non-final events, withdrawal freezes during disputes, single-key roles in the demo deployment, no depeg handling, and no audit.

## 12. Experimental Evaluation
**12.1 Foundry results.** *(Paste from `docs/security/test-report.txt`, `gas-report.txt`, `invariant-report.txt`; do not alter.)*

| Metric | Result |
|---|---|
| Tests passed / total | RUN |
| Attack tests rejected as expected | RUN |
| Invariant runs / depth / violations | RUN |
| Gas: deposit / buyPolicy / submitReport / finalize (incl. accounting) / settle | RUN (`simulations/output/stress_gas_profile.json`) |
| Max-exposure, all-trigger: NAV before / after, solvent | RUN (`stress_max_exposure.json`) |
| Withdrawal pressure: requested vs allowed | RUN (`stress_withdrawal_pressure.json`) |

**12.2 Monte Carlo (executed; models the accounting rules, not the contracts).** 52 weekly events, 2,000 paths per cell, seed 20261205, 150 policies of 200 demanded per event, priced at p = 5%, loading 1.3×.

| Liquidity | True p | Mean return | P(LP loss) | Avg max drawdown | Purchases rejected |
|---|---|---|---|---|---|
| 20,000 | 2% | 56.8% | 2.5% | 14.4% | 83.6% |
| 20,000 | 5% | 15.9% | 26.9% | 27.6% | 85.9% |
| 20,000 | 8% | −14.5% | 61.8% | 39.8% | 87.9% |
| 100,000 | 2% | 59.0% | 1.4% | 13.4% | 17.5% |
| 100,000 | 5% | 16.3% | 26.8% | 28.0% | 28.7% |
| 100,000 | 8% | −15.3% | 62.4% | 40.6% | 38.8% |
| 100,000 | 12% | −44.4% | 89.5% | 56.5% | 49.4% |
| 500,000 | 5% | 4.7% | 26.6% | 8.8% | 0.0% |
| 500,000 | 8% | −4.9% | 62.0% | 14.2% | 0.0% |

Full grid: `simulations/output/monte_carlo.json`. Interpretation: pool size changes drawdown and how much demand is served, not the probability of a losing year; pricing accuracy and event diversification do. Mean returns assume demand fills the caps every week, which is optimistic.

**12.3 Oracle failure scenarios.** Missing report → void → refund (`test_oracleOffline_voidsAndRefundsPremium`). Compromised reporter with timely dispute → no loss (stress test); without dispute the false result pays out, which is the stated residual risk.

## 13. Limitations and Future Development
Implemented: everything above. Not implemented: independent oracle integration, multi-reporter quorum, fee refunds on void, withdrawal queue, policy NFTs, EIP-712 signed reports, depeg handling, Sepolia deployment (script ready), audit, formal verification. Pricing is not actuarial; the Monte Carlo is a simplification with fully correlated policies per event and independent events.

## 14. Conclusion
AEGIS demonstrates that full reservation, atomic accounting at finality and a fail-safe oracle state machine can keep a parametric pool solvent by construction under its stated assumptions, and it ships the tests and simulations to examine those claims. Its security rests on a trusted reporter until an independent oracle is integrated.

## 15. References
1. OpenZeppelin Contracts v5 documentation (ERC4626, AccessControl, TimelockController).
2. EIP-4626: Tokenized Vaults. https://eips.ethereum.org/EIPS/eip-4626
3. EIP-20: Token Standard. https://eips.ethereum.org/EIPS/eip-20
4. OpenZeppelin, "A Novel Defense Against ERC4626 Inflation Attacks" (virtual shares and decimals offset).
5. Foundry Book: invariant testing, fuzzing, cheatcodes. https://book.getfoundry.sh
6. Chainlink documentation (reference design for decentralized oracle networks; not integrated).
7. Consensys Smart Contract Best Practices (checks-effects-interactions, reentrancy).
