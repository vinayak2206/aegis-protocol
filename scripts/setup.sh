#!/usr/bin/env bash
# One-time setup. Requires: git, Foundry (https://getfoundry.sh), Node 18+.
set -euo pipefail
cd "$(dirname "$0")/../contracts"
# run `git init` in the repo root first (forge install requires a git repository)
forge install foundry-rs/forge-std@v1.9.4
forge install OpenZeppelin/openzeppelin-contracts@v5.0.2
forge build
echo "contracts OK. Next: scripts/run-all-experiments.sh"
