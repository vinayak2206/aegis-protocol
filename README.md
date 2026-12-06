# AEGIS Protocol

Parametric insurance on-chain: fully reserved liquidity, a fail-safe oracle state machine, permissionless settlement.
**Testnet prototype. Simulated oracle. Test stablecoin. Not audited. No real funds.**

## Honest status (read first)

| Area | State |
|---|---|
| 6 contracts + MockUSDC (Solidity 0.8.24, OpenZeppelin v5) | Written. **Not yet compiled by the author of this scaffold** (no Foundry in the authoring sandbox). First step for you: `scripts/setup.sh` then `forge build`. Expect to fix a few compile errors. |
| Foundry tests (unit, integration, 20+ attack tests, fuzz, invariants, stress) | Written, **not yet run**. Pass rate, gas and stress numbers do not exist until you run `scripts/run-all-experiments.sh`. Do not quote numbers from this README. |
| Monte Carlo + premium table (Python) | **Run**; real output in `simulations/output/` (models the accounting rules, not the contracts). |
| Frontend (Next.js 14, wagmi 2, viem 2) | Written, **not yet built or run**. 9 pages. |
| Sepolia deployment | Not done. Script is ready; needs your RPC + funded test key. |
| Slither / formal verification / audit | Not done. Do not claim them. |

## Quick start (local Anvil)

```bash
git init && git add -A && git commit -m "init"        # forge install needs a git repo
./scripts/setup.sh                                     # installs forge-std + OpenZeppelin v5.0.2, builds
cd contracts && forge test -vv                         # run everything
anvil                                                  # terminal 1
./scripts/local-demo.sh                                # terminal 2: deploy + seed (writes deployments/31337.json)
cd ../frontend && cp .env.example .env.local           # paste addresses from deployments/31337.json
npm install && npm run dev                             # http://localhost:3000
```
Add Anvil to MetaMask (RPC `http://127.0.0.1:8545`, chain 31337) and import any Anvil dev key. Those keys are public; never use them elsewhere.

Experiments: `./scripts/run-all-experiments.sh` writes `docs/security/{test,gas,invariant,coverage}*.txt` and `simulations/output/stress_*.json` from real runs.

## Layout
```
contracts/src      PolicyManager RiskPool OracleManager ClaimSettlement PremiumCalculator AegisTreasury interfaces/ mocks/
contracts/test     unit/ integration/ security/ invariant/ stress/
contracts/script   Deploy.s.sol Seed.s.sol
frontend/          Next.js app (app/ components/ hooks/ lib/)
simulations/       liquidity/monte_carlo.py  risk/premium_table.py  output/
docs/              architecture/ economics/ security/ whitepaper/ DEMO_SCRIPT.md TEAM_PLAN.md
```

## Design decisions worth defending
1. **LP shares are ERC-4626** (OpenZeppelin) with NAV as `totalAssets()` and solvency-limited `maxWithdraw`.
2. **100% reservation** of coverage; unearned premium is never counted as backing.
3. **Accounting is booked in the same transaction that makes an outcome final** and LP withdrawals freeze while any outcome is public but unresolved. This closes exit-before-loss.
4. **Pull-based, per-policy settlement.** No loops, so one bad recipient cannot block others.
5. **Roles live in one place** (`AegisTreasury`). Guardian can pause but not unpause.

Docs: `docs/architecture/architecture.md`, `docs/economics/accounting.md`, `docs/security/threat-model.md`, `docs/whitepaper/whitepaper.md`, `docs/DEMO_SCRIPT.md`, `docs/TEAM_PLAN.md`.
