#!/usr/bin/env bash
# Builds the source zip from COMMITTED files only (no node_modules, lib, out, cache, .env). Commit first.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
OUT="${1:-$HOME/aegis-source-submission.zip}"
[ -z "$(git status --porcelain)" ] || { echo "Uncommitted changes. Run: git add -A && git commit -m '...'"; git status --short | head; exit 1; }
need="README.md contracts/src/RiskPool.sol contracts/test/Base.t.sol contracts/script/Deploy.s.sol contracts/script/Seed.s.sol deployments/31337.json
docs/security/test-report.txt docs/security/gas-report.txt docs/security/invariant-report.txt docs/security/coverage.txt
docs/whitepaper/AEGIS_Whitepaper.pdf docs/diagrams/architecture.png simulations/output/monte_carlo.json simulations/stress-tests/stress_gas_profile.json"
for f in $need; do git ls-files --error-unmatch "$f" >/dev/null 2>&1 || { echo "MISSING from repo: $f"; exit 1; }; done
git archive --format=zip --prefix=aegis-protocol/ --output "$OUT" HEAD
echo "created $OUT ($(du -h "$OUT" | cut -f1)); $(unzip -l "$OUT" | tail -1)"
echo "Reminder: lib/ (forge-std, OpenZeppelin) is not included; README tells reviewers to run scripts/setup.sh."
