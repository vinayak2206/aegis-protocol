#!/usr/bin/env python3
"""Premium table using the same integer maths as PremiumCalculator (round UP). Units: test USDC, 6 decimals."""
import json
def quote(cov, p_bps, m_bps, fee_bps, dur_bps_day, window_days):
    ceil = lambda a, b: -(-a // b)
    d = min(10_000 + int(window_days * 86400) * dur_bps_day // 86400, 30_000)
    risk = ceil(cov * p_bps * m_bps * d, 10**12)
    fee = ceil(risk * fee_bps, 10_000)
    return risk, fee, risk + fee
rows = []
for cov in (50, 200, 500, 1000):
    for p in (200, 500, 1000):
        for days in (2, 14, 30):
            r, f, t = quote(cov * 10**6, p, 13_000, 1_000, 100, days)
            rows.append({"coverage": cov, "p_bps": p, "window_days": days, "risk": r/1e6, "fee": f/1e6, "total": t/1e6,
                         "rate_pct": round(100 * t / (cov * 10**6), 2)})
print(f"{'cov':>5} {'p':>6} {'days':>5} {'risk':>8} {'fee':>7} {'total':>8} {'rate':>7}")
for r in rows:
    print(f"{r['coverage']:>5} {r['p_bps']/100:>5.1f}% {r['window_days']:>5} {r['risk']:>8.2f} {r['fee']:>7.2f} {r['total']:>8.2f} {r['rate_pct']:>6.2f}%")
json.dump(rows, open("simulations/output/premium_table.json", "w"), indent=2)
