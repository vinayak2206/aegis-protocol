# Presentation plan (Dec 9, 13:00-16:00; allowed 10-20 minutes; about 50% white paper, 50% demo)

Target: **14.5 minutes**. Going under 10 or over 20 is penalised, so rehearse with a timer. Put member names next to the slots.

## Talk track (7:00): slides 1-8 of `docs/presentation/AEGIS_Presentation.pptx`
| Time | Slides | Speaker | Message |
|---|---|---|---|
| 0:00-1:45 | 1-3 | Member 1 | Problem, the three mechanisms, research question. |
| 1:45-3:45 | 4, 6 | Member 2 | Architecture (4 layers, 6 contracts); liquidity model: 100% reservation, NAV, free capital. |
| 3:45-5:45 | 5, 7 | Member 3 | Oracle state machine and trust model; pricing example and Monte Carlo (27% loss odds even when priced right; no token by design). |
| 5:45-7:00 | 8 | Member 5 | Security: 21 security tests, three flaws we found by attacking our own design. |

## Demo (6:30): slides 9-10, then `docs/DEMO_SCRIPT.md`
Member 4 drives the browser, Member 3 drives the terminal, Member 5 narrates the results. Show slide 9 for 10 seconds, then go live.

## Wrap-up (1:00): slides 11-13
Member 5 results (30 s), Member 1 limits, roadmap and conclusion (30 s).

## Questions the instructor may ask (keep answers to 20-30 seconds)
1. **Why no token?** Roles and a timelock do the job; a token adds attack surface. LP shares are the only token.
2. **What if the reporter lies?** A disputer can freeze it in the window; the guardian can pause or void. If nobody acts, it pays: that is the stated trust assumption, solved only by an independent oracle (planned).
3. **How is it solvent?** 100% of coverage is reserved; withdrawals cannot go below liabilities / 0.8; premium counts only after resolution.
4. **What is exit-before-loss?** LP leaves after a public "triggered" report, before the loss is booked. We book it in the finalize transaction and freeze withdrawals meanwhile.
5. **Why a local chain?** Time travel (`evm_increaseTime`) makes the dispute window demonstrable; a public testnet was not deployed.
6. **Is it audited or formally verified?** No. 50/50 tests, 4 invariants, coverage and gaps are disclosed in the paper.
7. **Why do LPs lose 27% of years at correct pricing?** All policies on one event pay together: risk is correlated; diversification matters more than pool size.
8. **What did each of you build?** Prepare one sentence per member; every member must be able to explain every contract.

## Pre-flight (30 minutes before)
1. `./scripts/reset-demo.sh` shows four PASS lines. 2. Site opens at localhost:3000 and shows NAV 100,000.
3. MetaMask on `Anvil Local`, account `0x7099...79C8`, balance 10,000 USDC. 4. Notifications off, browser zoom 125%.
5. Deck open on slide 1; recording and screenshots on a USB stick and the laptop.

## Backup (do this today)
1. Record the full demo once with Xbox Game Bar (Win+Alt+R) or OBS; save as MP4; test that it plays.
2. Screenshots: Dashboard before and after purchase, after finalize, Claims history, the three rejected transactions in the terminal.
3. If the live demo breaks: say so, play the recording, continue the talk.
