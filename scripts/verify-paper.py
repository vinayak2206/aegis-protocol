#!/usr/bin/env python3
"""Compares the numbers quoted in the whitepaper with the evidence files produced by real runs.
Run after scripts/run-everything.sh. Prints OK or MISMATCH per item; exits 1 on any MISMATCH."""
import glob, json, os, re, shutil, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT)
bad = 0
def read(p):
    return open(p, encoding="utf-8", errors="replace").read() if os.path.exists(p) else ""
def loadj(p):
    try: return json.load(open(p))
    except Exception: return {}
def check(name, got, want):
    global bad
    ok = got == want
    print(("OK       " if ok else "MISMATCH ") + f"{name}: paper={want}  actual={got}")
    bad += (not ok)

# 1. test counts
rep = read("docs/security/test-report.txt")
m = re.search(r"(\d+) tests passed, (\d+) failed, (\d+) skipped \((\d+) total tests\)", rep)
check("forge tests passed", int(m.group(1)) if m else None, 50)
check("forge tests failed", int(m.group(2)) if m else None, 0)
src = "".join(read(f) for f in glob.glob("contracts/test/**/*.t.sol", recursive=True))
nt, ni = len(re.findall(r"function test", src)), len(re.findall(r"function invariant_", src))
check("test functions in source", nt, 49); check("invariant functions in source", ni, 4)
check("security tests in Attacks.t.sol", len(re.findall(r"function test", read("contracts/test/security/Attacks.t.sol"))), 21)

# 2. gas (stress_gas_profile.json written by the Foundry gas test)
g = loadj("simulations/output/stress_gas_profile.json")
for k, v in {"deposit": 130553, "buyPolicy": 468848, "submitReport": 113381, "finalizeWithAccounting": 172145, "settle": 139805}.items():
    check(f"gas {k}", g.get(k), v)

# 3. stress scenarios
s = loadj("simulations/output/stress_max_exposure.json")
check("max exposure: policies", s.get("policies"), 20)
check("max exposure: NAV before (6dp)", s.get("beforeEvent", {}).get("nav"), 100_000_000_000)
check("max exposure: NAV after finalize", s.get("afterFinalize", {}).get("nav"), 81_300_000_000)
check("max exposure: pending after finalize", s.get("afterFinalize", {}).get("pending"), 20_000_000_000)
check("max exposure: pending after settle", s.get("afterAllSettled", {}).get("pending"), 0)
check("max exposure: solvent at end", s.get("afterAllSettled", {}).get("solvent"), 1)
w = loadj("simulations/output/stress_withdrawal_pressure.json")
check("withdrawal pressure: requested", w.get("requested"), 50_000_000_000)
check("withdrawal pressure: allowed", w.get("allowed"), 25_000_000_000)
check("compromised reporter loss with dispute", loadj("simulations/output/stress_compromised_reporter.json").get("lossWithDispute"), 0)

# 4. coverage (Lines %, Branches %) of source contracts
cov = {}
for n, l, b in re.findall(r"\|\s*src/(\w+)\.sol\s*\|\s*([\d.]+)%\s*\([^)]*\)\s*\|\s*[\d.]+%\s*\([^)]*\)\s*\|\s*([\d.]+)%", read("docs/security/coverage.txt")):
    cov[n] = (round(float(l), 1), round(float(b), 1))
for n, v in {"ClaimSettlement": (100.0, 92.3), "PremiumCalculator": (100.0, 50.0), "RiskPool": (95.7, 71.4),
             "PolicyManager": (94.4, 57.1), "OracleManager": (89.4, 50.0), "AegisTreasury": (68.4, 0.0)}.items():
    check(f"coverage {n} (lines, branches)", cov.get(n), v)

# 5. invariants: counts vary per run, so check structure and that every path was exercised
inv = read("docs/security/invariant-report.txt")
check("invariant runs", "runs: 256" in inv, True)
check("4 invariants pass", len(re.findall(r"\[PASS\] invariant_", inv)), 4)
rows = [json.loads(l) for l in read("simulations/output/invariant_activity.jsonl").splitlines() if l.strip()]
check("invariant activity rows >= 256", len(rows) >= 256, True)
for k in ("okDeposit", "okWithdraw", "okBuy", "okReport", "okFinalize", "okVoid", "okSettle"):
    tot = sum(r.get(k, 0) for r in rows)
    check(f"invariant run exercised {k} (>0; paper's recorded run is one sample)", tot > 0, True)
    print(f"         info: {k} total this run = {tot}")

# 6. Monte Carlo table (deterministic, seed 20261205): mean, P(loss), max drawdown, rejected
paper = {(20000, .02): (56.8, 2.5, 14.4, 83.6), (20000, .05): (15.9, 26.9, 27.6, 85.9), (20000, .08): (-14.5, 61.8, 39.8, 87.9), (20000, .12): (-42.0, 87.0, 54.9, 90.0),
         (100000, .02): (59.0, 1.4, 13.4, 17.5), (100000, .05): (16.3, 26.8, 28.0, 28.7), (100000, .08): (-15.3, 62.4, 40.6, 38.8), (100000, .12): (-44.4, 89.5, 56.5, 49.4),
         (500000, .02): (14.3, 1.7, 3.9, 0.0), (500000, .05): (4.7, 26.6, 8.8, 0.0), (500000, .08): (-4.9, 62.0, 14.2, 0.0), (500000, .12): (-17.0, 87.6, 23.0, 0.0)}
mc = {(r["liquidity"], r["p_true"]): tuple(round(r[k] * 100, 1) for k in ("mean_return", "prob_lp_loss", "mean_max_drawdown", "rejected_purchase_share"))
      for r in (json.load(open("simulations/output/monte_carlo.json")) if os.path.exists("simulations/output/monte_carlo.json") else [])}
for k, v in paper.items():
    check(f"monte carlo pool={k[0]} p={k[1]}", mc.get(k), v)

# 7. pricing example (unit-test value) and hashes
ceil = lambda a, b: -(-a // b)
risk = ceil(200_000_000 * 500 * 13000 * 10000, 10**12); fee = ceil(risk * 1000, 10000)
check("premium example risk/fee (no window factor)", (risk, fee), (13_000_000, 1_300_000))
md = read("docs/whitepaper/whitepaper.md")
check("full tx hashes in paper", len(set(re.findall(r"0x[0-9a-f]{64}", md))), 4)
if shutil.which("cast"):
    for h in sorted(set(re.findall(r"0x[0-9a-f]{64}", md))):
        r = subprocess.run(["cast", "tx", h, "--rpc-url", "http://127.0.0.1:8545"], capture_output=True, text=True)
        print(f"         info: {h[:12]}... {'found on the current local chain' if r.returncode == 0 else 'not on the current chain (expected after any Anvil restart)'}")
print(f"\n{'ALL CHECKS PASSED' if not bad else str(bad) + ' MISMATCH(ES): update the paper or investigate'}")
sys.exit(1 if bad else 0)
