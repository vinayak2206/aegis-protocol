# 3-day plan (submission in 3 days)

Rule: no new features after Day 2 evening. A tested core beats a larger untested one.
Cut order if late: Sepolia deploy → analytics page polish → admin page → whitepaper length (never the tests or the demo).

## Day 1: make it compile and pass
| Member | Tasks |
|---|---|
| 1 Architecture | `git init`, push, `scripts/setup.sh`, get `forge build` clean. Fix compile errors with the owners. CI green. |
| 2 Pool/Policies | Own `RiskPool`, `PolicyManager`, `AegisTreasury`: make `unit/RiskPool.t.sol` pass. |
| 3 Oracle/Risk | Own `OracleManager`, `PremiumCalculator`, `ClaimSettlement`: make `PremiumCalculator.t.sol` and `integration/Lifecycle.t.sol` pass. |
| 4 Frontend | `npm install`, `npx tsc --noEmit`, fix types, `npm run dev` against Anvil. Dashboard + Marketplace working first. |
| 5 Security | Run `security/Attacks.t.sol`; for every failing test decide if the TEST or the CONTRACT is wrong (do not weaken a test to pass). Start whitepaper sections 1-4. |
**Gate (end of day 1):** `forge test` green.

## Day 2: invariants, experiments, UI complete
| Member | Tasks |
|---|---|
| 1 | Deploy script on Anvil end to end; `Seed.s.sol`; dry-run the demo script; optional Sepolia deploy (`--account`/keystore, never a key in a file). |
| 2 | Invariants (`invariant/Invariants.t.sol`); fix real bugs they find. |
| 3 | Stress tests (`stress/Stress.t.sol`) → JSON in `simulations/output`; re-run Monte Carlo; fill pricing section. |
| 4 | Liquidity, Policies, Oracle, Claims, Admin, Analytics pages working on Anvil. |
| 5 | `scripts/run-all-experiments.sh`; paste real numbers into whitepaper section 12; Slither if installable; update threat model with anything found. |
**Gate (end of day 2):** all pages work on Anvil; experiment outputs exist in `docs/security/`.

## Day 3: freeze, rehearse, submit
- Morning: bug fixes only. Whitepaper finish (7-10 pages: `pandoc docs/whitepaper/whitepaper.md -o whitepaper.pdf`). Remove every statement the code or results do not support.
- Afternoon: full demo rehearsal twice (`docs/DEMO_SCRIPT.md`), record a backup video, screenshots of tx hashes.
- Final: tag `v1.0`, zip, submit. Re-read README "Honest status" and update it to what is now true.

## Ownership and conventions
Branches `feat/<member>-<topic>` → PR into `dev` → one reviewer from a different member → `main`. Contract owners also own their unit tests.
Interfaces in `contracts/src/interfaces/IAegis.sol` are frozen; changes need all contract owners' approval.
