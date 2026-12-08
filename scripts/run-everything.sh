#!/usr/bin/env bash
# Re-runs every experiment for real, regenerates the evidence files, then compares the whitepaper numbers with them.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
mkdir -p docs/security simulations/output simulations/stress-tests docs/diagrams
cd contracts
echo "== forge build";   forge build 2>&1 | tail -2
echo "== forge test";    forge test 2>&1 | tee ../docs/security/test-report.txt | tail -3
echo "== gas report";    forge test --gas-report > ../docs/security/gas-report.txt 2>&1
echo "== invariants";    forge test --match-contract InvariantsTest -vv > ../docs/security/invariant-report.txt 2>&1
echo "== coverage";      forge coverage --report summary > ../docs/security/coverage.txt 2>&1 || echo "(coverage failed; non-fatal)"
cd "$ROOT"
echo "== monte carlo + premium table"
python3 simulations/liquidity/monte_carlo.py > simulations/output/monte_carlo_summary.txt
python3 simulations/risk/premium_table.py > /dev/null
cp -f simulations/output/stress_*.json simulations/output/invariant_activity.jsonl simulations/stress-tests/ 2>/dev/null || echo "(no stress json found)"
echo "== compare with the whitepaper"
python3 scripts/verify-paper.py
