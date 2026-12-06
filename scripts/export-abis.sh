#!/usr/bin/env bash
# Exports ABIs from forge output. Frontend ships a hand-written minimal ABI (frontend/lib/abis.ts);
# run this to diff it against the compiled contracts.
set -euo pipefail
cd "$(dirname "$0")/../contracts"
mkdir -p ../frontend/lib/abi
for c in RiskPool PolicyManager OracleManager ClaimSettlement PremiumCalculator AegisTreasury MockUSDC; do
  jq '.abi' "out/$c.sol/$c.json" > "../frontend/lib/abi/$c.json"
done
echo "ABIs exported to frontend/lib/abi"
