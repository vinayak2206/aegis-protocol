#!/usr/bin/env bash
# Runs every test suite and writes real outputs. Nothing here is hand-entered.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/contracts"
mkdir -p ../simulations/output ../docs/security
forge test -vv 2>&1 | tee ../docs/security/test-report.txt
forge test --gas-report 2>&1 > ../docs/security/gas-report.txt
forge test --match-contract InvariantsTest -vv 2>&1 | tee ../docs/security/invariant-report.txt
forge coverage --report summary 2>&1 | tee ../docs/security/coverage.txt || true
(command -v slither >/dev/null && slither . --filter-paths "lib|test|script" 2>&1 | tee ../docs/security/slither.txt) || echo "slither not installed: skipped"
cd "$ROOT"
python3 simulations/liquidity/monte_carlo.py | tee simulations/output/monte_carlo_summary.txt
