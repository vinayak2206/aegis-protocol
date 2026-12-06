# Architecture

```mermaid
flowchart TB
  UI[Next.js UI<br/>source badges: ON-CHAIN / SIMULATED / TESTNET] -->|wagmi + viem: reads and user-signed writes| PM
  subgraph Access[AegisTreasury: roles + global pause + fee custody]
    T[AccessControl / Pausable]
  end
  PM[PolicyManager] -->|quote| PC[PremiumCalculator]
  PM -->|reserve + net premium| RP[RiskPool ERC-4626]
  PM -->|fee| T
  PM -->|read event| OM[OracleManager]
  OM -->|finalizeAccounting on finality| CS[ClaimSettlement]
  CS -->|onEventResolved O(1)| RP
  CS -->|settle: status| PM
  CS -->|payout / refund| RP
  RP -->|read unresolvedReports| OM
  Access -.roles.-> PM & RP & OM & CS & PC
```

## Money path
User → (risk premium) → RiskPool and (fee) → AegisTreasury. RiskPool reserves coverage. On finality, OracleManager calls
ClaimSettlement.finalizeAccounting, which calls RiskPool.onEventResolved (one O(1) update). Each policy is then settled by
`settle(policyId)`; RiskPool transfers to the holder.

## Policy lifecycle
```mermaid
stateDiagram-v2
  [*] --> Active: buyPolicy
  Active --> Paid: event finalized, triggered
  Active --> Lapsed: event finalized, not triggered
  Active --> Refunded: event voided
```

## Oracle state machine
```mermaid
stateDiagram-v2
  [*] --> Registered
  Registered --> Reported: submitReport (REPORTER, in [start, deadline])
  Reported --> Finalized: finalize (anyone, after dispute window, not paused)
  Reported --> Disputed: dispute (DISPUTER, inside window)
  Disputed --> Finalized: resolveDispute (RESOLVER)
  Disputed --> Voided: resolveDispute(void)
  Registered --> Voided: voidIfUnreported (anyone, after deadline + grace)
  Registered --> Voided: emergencyVoid (GUARDIAN)
  Reported --> Voided: emergencyVoid (GUARDIAN)
  Disputed --> Voided: emergencyVoid (GUARDIAN)
```
Finalized and Voided are terminal.

## Roles
| Role | Holder (demo) | Holder (production intent) | Power |
|---|---|---|---|
| DEFAULT_ADMIN | deployer | TimelockController | grant roles, **unpause** |
| GUARDIAN | deployer | 2-of-3 multisig | pause; emergency void of non-final events |
| PARAM_ADMIN | deployer | TimelockController | pricing, caps, windows |
| RESOLVER | deployer | TimelockController | resolve disputes |
| REPORTER / DISPUTER | deployer | separate keys | report / freeze |
| POLICY_MANAGER, SETTLEMENT | contracts | contracts | internal hooks |
Set `USE_TIMELOCK=true` in the deploy script to move PARAM_ADMIN, RESOLVER and DEFAULT_ADMIN to a TimelockController.
