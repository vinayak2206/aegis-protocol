"use client";
import { useReadContract } from "wagmi";
import { useReadContracts } from "@/lib/reads";
import { addr } from "@/lib/config";
import { poolAbi, treasuryAbi, pmAbi, oracleAbi } from "@/lib/abis";

const poll = { query: { refetchInterval: 4000 } };

export function usePool() {
  const c = (functionName: string) => ({ address: addr.pool, abi: poolAbi, functionName }) as const;
  const r = useReadContracts({
    contracts: [c("totalAssets"), c("reservedLiabilities"), c("unearnedPremium"), c("pendingPayouts"), c("freeCapital"), c("utilizationBps"), c("isSolvent"), c("totalEarnedPremium"), c("totalClaimsPaid")],
    ...poll,
  });
  const v = (i: number) => r.data?.[i]?.result as any;
  return { nav: v(0) as bigint, reserved: v(1) as bigint, unearned: v(2) as bigint, pending: v(3) as bigint, free: v(4) as bigint, utilBps: v(5) as bigint, solvent: v(6) as boolean, earned: v(7) as bigint, claims: v(8) as bigint, refetch: r.refetch, loading: r.isLoading };
}

export function usePaused() {
  return useReadContract({ address: addr.treasury, abi: treasuryAbi, functionName: "paused", ...poll });
}

export function usePolicyCount() {
  return useReadContract({ address: addr.pm, abi: pmAbi, functionName: "policyCount", ...poll });
}

export type EventRow = { id: `0x${string}`; status: number; startTime: bigint; reportDeadline: bigint; disputeEnd: bigint; triggered: boolean; observedValue: bigint; reporter: string };

export function useEvents() {
  const count = useReadContract({ address: addr.oracle, abi: oracleAbi, functionName: "eventCount", ...poll });
  const n = Number(count.data ?? 0n);
  const ids = useReadContracts({ contracts: Array.from({ length: n }, (_, i) => ({ address: addr.oracle, abi: oracleAbi, functionName: "eventIdAt", args: [BigInt(i)] }) as const), query: { enabled: n > 0, refetchInterval: 4000 } });
  const idList = (ids.data ?? []).map((d) => d.result as `0x${string}`).filter(Boolean);
  const infos = useReadContracts({ contracts: idList.map((id) => ({ address: addr.oracle, abi: oracleAbi, functionName: "getEvent", args: [id] }) as const), query: { enabled: idList.length > 0, refetchInterval: 4000 } });
  const events: EventRow[] = idList.map((id, i) => ({ id, ...(infos.data?.[i]?.result as any) })).filter((e) => e.startTime !== undefined);
  return { events, refetch: () => { count.refetch(); ids.refetch(); infos.refetch(); } };
}

export function usePolicies(owner?: `0x${string}`) {
  const ids = useReadContract({ address: addr.pm, abi: pmAbi, functionName: "policiesOf", args: [owner!], query: { enabled: !!owner, refetchInterval: 4000 } });
  const list = (ids.data as bigint[] | undefined) ?? [];
  const data = useReadContracts({ contracts: list.map((id) => ({ address: addr.pm, abi: pmAbi, functionName: "getPolicy", args: [id] }) as const), query: { enabled: list.length > 0, refetchInterval: 4000 } });
  const policies = list.map((id, i) => ({ id, ...(data.data?.[i]?.result as any) })).filter((p) => p.holder);
  return { policies, refetch: () => { ids.refetch(); data.refetch(); } };
}
