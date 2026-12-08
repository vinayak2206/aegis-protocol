"use client";
import { useQuery } from "@tanstack/react-query";
import { usePublicClient } from "wagmi";

/** Drop-in replacement for wagmi's useReadContracts that does NOT need the Multicall3 contract
 *  (a fresh Anvil chain does not have it). Same result shape: data[i].result. */
export function useReadContracts({ contracts, query }: { contracts: readonly any[]; query?: { enabled?: boolean; refetchInterval?: number } }) {
  const client = usePublicClient();
  const key = JSON.stringify(
    contracts.map((c: any) => [c.address, c.functionName, c.args]),
    (_k, v) => (typeof v === "bigint" ? v.toString() + "n" : v)
  );
  const r = useQuery({
    queryKey: ["reads", key],
    enabled: (query?.enabled ?? true) && !!client && contracts.length > 0,
    refetchInterval: query?.refetchInterval,
    queryFn: async () =>
      Promise.all(
        contracts.map(async (c: any) => {
          try {
            return { status: "success", result: await client!.readContract(c) };
          } catch (error) {
            return { status: "failure", error, result: undefined };
          }
        })
      ),
  });
  return { data: r.data as any[] | undefined, refetch: r.refetch, isLoading: r.isLoading, error: r.error };
}
