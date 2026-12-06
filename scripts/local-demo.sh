#!/usr/bin/env bash
# Starts Anvil, deploys, seeds liquidity. Terminal 1: anvil. Terminal 2: this script.
set -euo pipefail
cd "$(dirname "$0")/../contracts"
# Anvil's PUBLIC, well-known dev key #0 (worthless outside local Anvil). Never use it on a real network.
export ANVIL_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --private-key $ANVIL_KEY
forge script script/Seed.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --private-key $ANVIL_KEY
echo "Addresses written to deployments/31337.json. Copy into frontend/.env.local (see frontend/.env.example)."
