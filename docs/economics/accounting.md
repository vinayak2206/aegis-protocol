# Accounting and economic model

All amounts are 6-decimal test USDC. Parameters are **illustrative** and configurable within hard bounds.

## State (RiskPool)
| Symbol | Variable | Meaning |
|---|---|---|
| C | `asset.balanceOf(pool)` | cash |
| U | `unearnedPremium` | net premium of open policies; not LP-owned yet |
| P | `pendingPayouts` | finalized claims and refunds not yet transferred |
| L | `reservedLiabilities` | 100% of coverage of open policies |
| NAV | `totalAssets() = C − U − P` | prices LP shares |
| free | `NAV − ceil(L / utilCap)` | withdrawable |

## Transitions
| Event | L | U | P | NAV effect |
|---|---|---|---|---|
| Purchase (coverage c, premium r) | +c | +r | 0 | none (cash +r, U +r) |
| Finalized, **triggered** | −c | −r | +c | **−(c − r)** at finalization |
| Finalized, **not triggered** | −c | −r | 0 | **+r** |
| **Voided** | −c | −r | +r | none |
| Payout / refund paid | 0 | 0 | −amount | none (cash −amount) |

Aggregates are per event, so resolution is O(1) regardless of policy count.

## Rules
- Purchase: `L + c ≤ utilCap × NAV` and `eventCoverage + c ≤ perEventCap × NAV`.
- Withdrawal: `maxWithdraw = min(owned, freeCapital)`; zero during the deposit lock (default 1 day) and while any outcome is Reported/Disputed.
- Defaults: utilCap 80%, perEventCap 20%, protocol fee 10% of risk premium, pool seed 100,000.

## Why it cannot be oversold
Each purchase is checked against NAV with the new liability included, and withdrawals are checked against the same ratio.
A triggered event changes `NAV − L` by `+r ≥ 0` (NAV falls by `c − r`, L falls by `c`), so a payout never worsens the margin.
Invariants tested: `C == NAV + U + P`, `L × 10000 ≤ NAV × utilCap`, `isSolvent()`, `P ≤ C`.

## Pricing
`risk = ceil(c × p × m × d)`, `fee = ceil(risk × feeBps)`, rounding up. Bounds: p ∈ [0.1%, 50%], m ∈ [1.0×, 5.0×], fee ≤ 20%,
duration slope ≤ 5%/day (factor capped at 3×), `total < coverage`, `risk > 0`.
Worked example: c = 200, p = 5%, m = 1.30, d = 1.0 → risk 13.00, fee 1.30, total 14.30 (asserted in `PremiumCalculator.t.sol`).
Not actuarial: p is an input, not estimated; claims on one event are fully correlated.

## Simulated outcomes (Monte Carlo, `simulations/liquidity/monte_carlo.py`, seed 20261205)
See `simulations/output/monte_carlo_summary.txt`. Assumptions: weekly events, 150 policies of 200 demanded per event, premiums
priced at p = 5% and 1.3× loading, caps as above, one Bernoulli outcome per event. Findings: even correctly priced, ~27% of
simulated years end with an LP loss (event-level correlation); underpricing (true p 8%+) makes most years lose; a larger pool
mainly lowers drawdown and rejected purchases.

## Not implemented
Insolvency pro-rating (structurally unreachable under the reservation rule; a stablecoin depeg is out of scope), protocol-fee
refunds on voided policies, premium revenue share to treasury beyond the fee, withdrawal queue.
