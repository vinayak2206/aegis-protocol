# AEGIS Protocol

Parametric insurance on-chain: fully reserved liquidity, a fail-safe oracle state machine and permissionless settlement.
**Prototype: simulated, trusted oracle; test stablecoin; local chain; not audited; no real funds.**

## Status: what was actually run

| Area | State |
|---|---|
| Contracts (6 + MockUSDC, Solidity 0.8.24, OpenZeppelin v5) | Compile with `forge build`. |
| Tests | `forge test`: **50 of 50 pass**. Forge counts the invariant suite as one test, so the source holds 53 functions (49 tests + 4 invariants), including 21 security tests in `Attacks.t.sol` (20 attack/control tests + 1 reentrancy test). |
| Invariants | 4 invariants, 256 runs of 50 calls; activity counters in `simulations/output/invariant_activity.jsonl` (counts vary between runs). |
| Coverage | `docs/security/coverage.txt`. Lines 68% (AegisTreasury) to 100%; branches 0% (AegisTreasury) to 92%. Known gaps. |
| Gas and stress | `docs/security/gas-report.txt`; `simulations/stress-tests/*.json` (also in `simulations/output/`). |
| Monte Carlo | `simulations/liquidity/monte_carlo.py`, fixed seed 20261205, reproducible. Models the accounting rules, not the contracts. |
| Local demo | Deployed and exercised on a local Anvil chain (31337): purchase, report, finalize, settle, plus rejected attacks. |
| Frontend | Next.js 14 + wagmi + viem, 9 pages. Built with `next build` and run in production mode against Anvil. |
| **Not done** | Sepolia/testnet deployment, Slither static analysis, formal verification, independent audit. |

The whitepaper (`docs/whitepaper/AEGIS_Whitepaper.pdf`) quotes these results. `scripts/verify-paper.py` compares its numbers with the evidence files.

## Requirements
Foundry (`forge`, `anvil`, `cast`), Node 18+, Git, `jq`, Python 3. On Windows use WSL (Ubuntu).

## Setup (libraries are not in the repo)
```bash
git clone <this repo> && cd aegis-protocol
./scripts/setup.sh            # installs forge-std and OpenZeppelin v5 into contracts/lib, then forge build
```
No GitHub access? Download the `forge-std` v1.9.4 and `openzeppelin-contracts` v5.0.2 zips by browser and unpack them to
`contracts/lib/forge-std` and `contracts/lib/openzeppelin-contracts`.
`contracts/foundry.toml` may contain a laptop-specific `solc = "/home/..."` path. If so, replace it with `solc_version = "0.8.24"`.

## Run the tests and regenerate the evidence
```bash
./scripts/run-everything.sh   # build, tests, gas, invariants, coverage, Monte Carlo, then compares with the paper
```
Evidence lands in `docs/security/` and `simulations/`.

## Run the demo (local chain)
```bash
./scripts/reset-demo.sh       # fresh Anvil + deploy + seed (pool 100,000; demo wallet 10,000 test USDC; one event) + self-check
cd frontend && cp .env.example .env.local   # reset-demo.sh also writes this file
npm install && npm run build && npm run start   # http://localhost:3000   (Windows: npm.cmd)
./scripts/demo-oracle.sh      # time travel, oracle report, attacks, finalize (settle in the browser)
```
MetaMask: network `http://127.0.0.1:8545`, chain ID 31337; import Anvil account #1 (public test key printed by `anvil`).
Anvil keeps state in memory only: after a restart run `./scripts/reset-demo.sh` again. Walkthrough: `docs/DEMO_SCRIPT.md`.

## Layout
```
contracts/src      PolicyManager RiskPool OracleManager ClaimSettlement PremiumCalculator AegisTreasury interfaces/ mocks/
contracts/test     unit/ integration/ security/ invariant/ stress/
contracts/script   Deploy.s.sol  Seed.s.sol
frontend/          Next.js app
simulations/       liquidity/ risk/ output/ stress-tests/
docs/              whitepaper/ security/ diagrams/ architecture/ economics/ presentation/ DEMO_SCRIPT.md PRESENTATION_PLAN.md
scripts/           setup, run-everything, reset-demo, demo-oracle, verify-paper, make-submission-zip
deployments/       31337.json (local addresses)
```

## Known limitations
The reporter is trusted and simulated. The demo gives all operator roles to one key. The protocol fee is not refunded on voided
policies. Frontend dependencies have known advisories (demo only). See Section 11 of the whitepaper for the full list.
