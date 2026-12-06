#!/usr/bin/env python3
"""
AEGIS pool Monte Carlo (off-chain MODEL, not the contracts).

Mirrors docs/economics/accounting.md: 100% coverage reserved, utilization cap, per-event cap, premium recognised at
resolution, all policies on one event resolve together (fully correlated within an event).
Every assumption is a constant below. Output is deterministic (fixed seed). Standard library only.

This models the economics of the ACCOUNTING RULES. It is NOT an actuarial model and says nothing about real flights.
"""
import json, random, statistics, sys

SEED = 20261205
RUNS = 2000                # Monte Carlo paths per cell
EVENTS = 52                # one insured event per week, 1 year
COVERAGE = 200.0           # coverage per policy (test USDC)
DEMAND_PER_EVENT = 150     # policies customers try to buy per event
UTIL_CAP = 0.80
EVENT_CAP = 0.20
P_MODEL = 0.05             # probability used for pricing (PremiumCalculator probBps = 500)
MULT = 1.30                # loading
FEE = 0.10                 # protocol fee on risk premium (goes to treasury, not LPs)

def run_path(rng, liquidity, p_true):
    nav, L_peak, peak, max_dd, rejected, sold = liquidity, 0.0, liquidity, 0.0, 0, 0
    for _ in range(EVENTS):
        cov_sold = prem = 0.0
        for _ in range(DEMAND_PER_EVENT):
            new_cov = cov_sold + COVERAGE
            if new_cov > UTIL_CAP * nav or new_cov > EVENT_CAP * nav:   # same rules as RiskPool.reserve
                rejected += 1
                continue
            cov_sold = new_cov
            prem += COVERAGE * P_MODEL * MULT
            sold += 1
        L_peak = max(L_peak, cov_sold)
        nav += (prem - cov_sold) if rng.random() < p_true else prem      # triggered: -(cov - prem), else +prem
        peak = max(peak, nav)
        max_dd = max(max_dd, (peak - nav) / peak if peak > 0 else 0)
    return nav, max_dd, rejected, sold

def cell(liquidity, p_true):
    rng = random.Random(f"{SEED}-{liquidity}-{p_true}")
    rets, dds, rej, sold, loss = [], [], 0, 0, 0
    for _ in range(RUNS):
        nav, dd, r, s = run_path(rng, liquidity, p_true)
        ret = nav / liquidity - 1
        rets.append(ret); dds.append(dd); rej += r; sold += s
        loss += ret < 0
    rets.sort()
    return {
        "liquidity": liquidity, "p_true": p_true, "mean_return": statistics.mean(rets),
        "median_return": rets[len(rets)//2], "p5_return": rets[int(0.05*RUNS)],
        "prob_lp_loss": loss / RUNS, "mean_max_drawdown": statistics.mean(dds),
        "rejected_purchase_share": rej / max(1, rej + sold),
    }

if __name__ == "__main__":
    rows = [cell(L, p) for L in (20_000, 100_000, 500_000) for p in (0.02, 0.05, 0.08, 0.12)]
    print(f"AEGIS Monte Carlo | seed={SEED} runs/cell={RUNS} events={EVENTS} cov/policy={COVERAGE} "
          f"p_model={P_MODEL} loading={MULT}x\n")
    print(f"{'liquidity':>10} {'p_true':>7} {'mean ret':>9} {'median':>8} {'p5 ret':>8} {'P(loss)':>8} {'avg maxDD':>10} {'rejected':>9}")
    for r in rows:
        print(f"{r['liquidity']:>10,} {r['p_true']:>7.0%} {r['mean_return']:>9.1%} {r['median_return']:>8.1%} "
              f"{r['p5_return']:>8.1%} {r['prob_lp_loss']:>8.1%} {r['mean_max_drawdown']:>10.1%} {r['rejected_purchase_share']:>9.1%}")
    json.dump(rows, open("simulations/output/monte_carlo.json", "w"), indent=2)
    print("\nwrote simulations/output/monte_carlo.json")
