# Live demo (about 6.5 minutes, local Anvil)

Before: `./scripts/reset-demo.sh` (prints PASS lines), start the site (PowerShell: `npm.cmd run start`), MetaMask on `Anvil Local`
with account `0x7099...79C8` (already holds 10,000 test USDC, no Mint click needed). Browser zoom 125%.

| Time | Who | Do | Say |
|---|---|---|---|
| 0:00 | Browser | Dashboard | Pool 100,000, nothing reserved, Solvent. All figures are read from the chain. |
| 0:30 | Browser | Marketplace: event shows as FLIGHT-KE123-2026-12-24, coverage 200, Buy policy, confirm both prompts | The contract computes the quote, about 14.58. |
| 1:30 | Browser | Dashboard | Reserved 200, unearned premium 13.26, NAV unchanged: coverage is fully reserved. |
| 1:50 | Terminal `./scripts/demo-oracle.sh` | Step 1 then 2 | Time travel. An unauthorized wallet submits an outcome: rejected, `Unauthorized`. |
| 2:40 | Terminal | Steps 3 and 4 | The authorized reporter submits; a duplicate report is rejected, `WrongStatus`. |
| 3:20 | Browser | Liquidity: try to withdraw | LP withdrawals are frozen while an outcome is unresolved. This blocks exit-before-loss. |
| 3:50 | Terminal | Steps 5 and 6 | Finalize. Then finalize again: rejected. |
| 4:20 | Browser | Dashboard | NAV dropped by 186.74 in the same transaction as finality. |
| 4:50 | Browser | Claims: Settle, confirm; show tx hash | Anyone can settle; funds go to the policy holder. 200 paid. |
| 5:40 | Terminal | Step 7 | Settling again is rejected: `PolicyNotActive`. |
| 6:00 | Browser | Admin: Pause, try a purchase, Unpause (optional) | Pause stops intake; claims still pay. Skip if over time. |

Cut order if running long: Admin pause, then the Liquidity withdrawal attempt.
Backup: the recorded MP4 and screenshots (see `docs/PRESENTATION_PLAN.md`).
