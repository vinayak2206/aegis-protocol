#!/usr/bin/env bash
# ONE-COMMAND DEMO RESET (local Anvil, TEST keys only).
# Starts a fresh Anvil in the background, deploys, seeds (pool 100,000; demo wallet 10,000 USDC; demo event),
# then self-checks the result and the frontend config. Keep this terminal open afterwards.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT/contracts"
RPC=http://127.0.0.1:8545
KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80   # Anvil's PUBLIC dev key #0; local use only
DEMO=0x70997970C51812dc3A010C7d01b50e0d17dc79C8
fail() { echo "FAIL: $1"; exit 1; }
first() { awk '{print $1}'; }

pkill -x anvil 2>/dev/null || true; sleep 1
nohup anvil --silent > /tmp/anvil.log 2>&1 &
disown
for _ in $(seq 1 40); do cast block-number --rpc-url $RPC >/dev/null 2>&1 && break; sleep 0.5; done
cast block-number --rpc-url $RPC >/dev/null 2>&1 || fail "anvil did not start (see /tmp/anvil.log)"
echo "anvil running (fresh chain)"

rm -f ../deployments/31337.json
forge script script/Deploy.s.sol --rpc-url $RPC --broadcast --private-key $KEY > /tmp/deploy.log 2>&1 || { tail -30 /tmp/deploy.log; fail "deploy"; }
forge script script/Seed.s.sol   --rpc-url $RPC --broadcast --private-key $KEY > /tmp/seed.log   2>&1 || { tail -30 /tmp/seed.log;   fail "seed"; }

D=../deployments/31337.json
POOL=$(jq -r .pool $D); USDC=$(jq -r .usdc $D); ORACLE=$(jq -r .oracle $D)
EV=$(cast keccak "FLIGHT-KE123-2026-12-24")

NAV=$(cast call $POOL "totalAssets()(uint256)" --rpc-url $RPC | first)
BAL=$(cast call $USDC "balanceOf(address)(uint256)" $DEMO --rpc-url $RPC | first)
CNT=$(cast call $ORACLE "eventCount()(uint256)" --rpc-url $RPC | first)
ST=$(cast call $ORACLE "status(bytes32)(uint8)" $EV --rpc-url $RPC | first)
[ "$NAV" = "100000000000" ] && echo "PASS pool NAV = 100,000"          || fail "pool NAV is $NAV"
[ "$BAL" = "10000000000" ]  && echo "PASS demo wallet has 10,000 USDC" || fail "demo wallet balance is $BAL"
[ "$CNT" = "1" ]            && echo "PASS 1 event registered"          || fail "event count is $CNT"
[ "$ST" = "1" ]             && echo "PASS event status Registered"     || fail "event status is $ST"

# keep the frontend pointed at this deployment
ENVF=../frontend/.env.local
want="NEXT_PUBLIC_CHAIN=local
NEXT_PUBLIC_RPC_URL=http://127.0.0.1:8545
NEXT_PUBLIC_USDC=$USDC
NEXT_PUBLIC_POOL=$POOL
NEXT_PUBLIC_ORACLE=$ORACLE
NEXT_PUBLIC_POLICY_MANAGER=$(jq -r .policyManager $D)
NEXT_PUBLIC_SETTLEMENT=$(jq -r .settlement $D)
NEXT_PUBLIC_CALCULATOR=$(jq -r .calculator $D)
NEXT_PUBLIC_TREASURY=$(jq -r .treasury $D)"
if [ -f "$ENVF" ] && [ "$(cat $ENVF)" = "$want" ]; then
  echo "PASS frontend config matches this deployment (no rebuild needed)"
else
  echo "$want" > $ENVF
  for w in /mnt/c/Users/*/Desktop/aegis-frontend; do [ -d "$w" ] && cp $ENVF "$w/.env.local" && echo "copied .env.local to $w"; done
  echo "NOTE: frontend config changed -> in PowerShell run: npm.cmd run build   then   npm.cmd run start"
fi
echo; echo "READY. Start the site (PowerShell: npm.cmd run start), connect MetaMask account 0x7099...79C8, buy a policy."
echo "Terminal steps for the oracle: ./scripts/demo-oracle.sh"
