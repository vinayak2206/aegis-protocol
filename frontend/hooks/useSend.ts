"use client";
import { useState } from "react";
import { usePublicClient, useWriteContract } from "wagmi";

export type Call = { address: `0x${string}`; abi: any; functionName: string; args?: any[] };

/** Sends calls sequentially (e.g. approve then buy), waiting for each receipt. All state changes are on-chain. */
export function useSend(onDone?: () => void) {
  const { writeContractAsync } = useWriteContract();
  const client = usePublicClient();
  const [state, setState] = useState<{ status: "idle" | "pending" | "ok" | "error"; hashes: string[]; error?: string }>({ status: "idle", hashes: [] });

  async function send(calls: Call[]) {
    const hashes: string[] = [];
    setState({ status: "pending", hashes });
    try {
      for (const c of calls) {
        const hash = await writeContractAsync(c as any);
        hashes.push(hash);
        setState({ status: "pending", hashes: [...hashes] });
        await client!.waitForTransactionReceipt({ hash });
      }
      setState({ status: "ok", hashes });
      onDone?.();
    } catch (e: any) {
      setState({ status: "error", hashes, error: e?.shortMessage || e?.message || "Transaction failed" });
    }
  }
  return { send, ...state };
}
