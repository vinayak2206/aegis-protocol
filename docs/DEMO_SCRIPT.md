# Live demo script (about 8 minutes, local Anvil)

Everything below is a real transaction. Show the terminal output and the UI side by side.
Anvil dev keys are public test keys; use them only on local Anvil.

## Setup (before the audience arrives)
```bash
anvil                                   # terminal 1
./scripts/local-demo.sh                 # terminal 2 (deploys, seeds pool with 100,000 and registers the demo event)
export RPC=http://127.0.0.1:8545
export D=../deployments/31337.json
export ORACLE=$(jq -r .oracle $D); export CS=$(jq -r .settlement $D); export POOL=$(jq -r .pool $D); export TRE=$(jq -r .treasury $D)
export EV=$(cast keccak "FLIGHT-KE123-2026-12-24")
export K0=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80   # deployer: all demo roles
export K1=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d   # no roles: "attacker"
```
Frontend: `cd frontend && npm run dev`, MetaMask on Anvil, import key K1 as the policyholder (it has no oracle role).

## Scenes
1. **Dashboard.** Pool NAV 100,000, reserved 0, solvency "Solvent". Point at the ON-CHAIN / SIMULATED badges.
2. **Buy.** As the policyholder: Liquidity page, "Mint 10,000 test USDC". Marketplace: coverage 200, the page shows the contract's quote (about 14.3). Buy. Dashboard: reserved 200, unearned premium about 13, NAV unchanged.
3. **Unauthorized oracle.** `cast send $ORACLE "submitReport(bytes32,bool,uint256)" $EV true 240 --private-key $K1 --rpc-url $RPC` → reverts `Unauthorized`.
4. **Time passes.** `cast rpc evm_increaseTime 172900 --rpc-url $RPC && cast rpc evm_mine --rpc-url $RPC`
5. **Report.** `cast send $ORACLE "submitReport(bytes32,bool,uint256)" $EV true 240 --private-key $K0 --rpc-url $RPC`. Oracle page: Reported, dispute window running.
6. **Withdrawal frozen.** Liquidity page as an LP: withdraw is rejected while the outcome is unresolved (prevents exit-before-loss).
7. **Duplicate report rejected.** Repeat step 5 → reverts `WrongStatus`.
8. **Finalize.** `cast rpc evm_increaseTime 3601 ...; evm_mine`, then Admin page "Finalize" (anyone can). Dashboard: NAV drops by 187 immediately; pending payouts 200.
9. **Settle.** As the policyholder (or any wallet): Claims page → Settle. Show the tx hash, `cast logs` for `ClaimPaid`, balance +200.
10. **Duplicate claim.** `cast send $CS "settle(uint256)" 1 --private-key $K1 --rpc-url $RPC` → reverts `PolicyNotActive`.
11. **LP restriction.** Buy ~20 policies of 1,000 on a new event (script or UI), then try to withdraw all LP capital: rejected; Liquidity page shows the withdrawable amount.
12. **Emergency pause.** Admin → Pause. A purchase is rejected; a claim still pays. Unpause needs the admin role.
13. **Close.** Analytics page (clearly SIMULATED) and the test report: `docs/security/test-report.txt`.

If a step fails live, show the revert reason: rejections are part of the demo.
