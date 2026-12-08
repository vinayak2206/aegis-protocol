"use client";
import { useState } from "react";
import { useAccount } from "wagmi";
import { useReadContracts } from "@/lib/reads";
import { keccak256, toBytes } from "viem";
import { addr } from "@/lib/config";
import { oracleAbi, treasuryAbi } from "@/lib/abis";
import { useEvents, usePaused } from "@/hooks/useProtocol";
import { useSend } from "@/hooks/useSend";
import { PageTitle, Stat, TxStatus, NeedWallet } from "@/components/ui";
import { usd, eventLabel } from "@/lib/format";

/** Every button here is a plain contract call. The CONTRACTS enforce roles; hiding a button would not be security. */
export default function Admin() {
  const { address } = useAccount();
  const paused = usePaused();
  const { events, refetch } = useEvents();
  const tx = useSend(() => { paused.refetch(); refetch(); });
  const t = useReadContracts({ contracts: [{ address: addr.treasury, abi: treasuryAbi, functionName: "totalFeesRecorded" }, { address: addr.treasury, abi: treasuryAbi, functionName: "balance" }], query: { refetchInterval: 4000 } });
  const [name, setName] = useState("FLIGHT-KE123-2026-12-24");
  const [startIn, setStartIn] = useState("172800");
  const [target, setTarget] = useState("");
  const [triggered, setTriggered] = useState("true");
  const id = (target || events[0]?.id) as `0x${string}`;
  if (!address) return <><PageTitle title="Administration" /><NeedWallet /></>;
  const call = (functionName: string, args: any[], a = addr.oracle, abi: any = oracleAbi) => tx.send([{ address: a, abi, functionName, args }]);
  const now = Math.floor(Date.now() / 1000);

  return (
    <>
      <PageTitle title="Administration" sub="Operator actions. Calls revert on-chain if your wallet lacks the role." />
      <div className="mb-6 grid gap-4 sm:grid-cols-3">
        <Stat label="Protocol state" value={paused.data ? "Paused" : "Active"} />
        <Stat label="Fees recorded" value={`$${usd(t.data?.[0]?.result as bigint)}`} />
        <Stat label="Treasury balance" value={`$${usd(t.data?.[1]?.result as bigint)}`} />
      </div>
      <div className="grid gap-6 lg:grid-cols-2">
        <div className="card space-y-3">
          <div className="font-medium">Emergency controls</div>
          <p className="text-xs text-ink-dim">Pause blocks purchases, deposits, new reports and finalization. Claims and withdrawals keep working. Only the admin (a timelock in production) can unpause.</p>
          <div className="flex gap-2">
            <button className="btn" onClick={() => call("pause", [], addr.treasury, treasuryAbi)}>Pause</button>
            <button className="btn-ghost" onClick={() => call("unpause", [], addr.treasury, treasuryAbi)}>Unpause</button>
            <button className="btn-ghost" disabled={!id} onClick={() => call("emergencyVoid", [id])}>Emergency void event</button>
          </div>
        </div>
        <div className="card space-y-3">
          <div className="font-medium">Register event</div>
          <input className="input" aria-label="Event name" value={name} onChange={(e) => setName(e.target.value)} />
          <input className="input" aria-label="Starts in seconds" value={startIn} onChange={(e) => setStartIn(e.target.value)} />
          <button className="btn" onClick={() => call("registerEvent", [keccak256(toBytes(name)), BigInt(now + Number(startIn)), BigInt(now + Number(startIn) + 86400)])}>Register</button>
        </div>
        <div className="card space-y-3 lg:col-span-2">
          <div className="font-medium">Oracle operator</div>
          <select className="input" aria-label="Event" value={target} onChange={(e) => setTarget(e.target.value)}>
            {events.map((e) => <option key={e.id} value={e.id}>{eventLabel(e.id)}</option>)}
          </select>
          <div className="flex flex-wrap gap-2">
            <select className="input max-w-[160px]" aria-label="Outcome" value={triggered} onChange={(e) => setTriggered(e.target.value)}><option value="true">Triggered</option><option value="false">Not triggered</option></select>
            <button className="btn" disabled={!id} onClick={() => call("submitReport", [id, triggered === "true", triggered === "true" ? 240n : 20n])}>Submit report</button>
            <button className="btn-ghost" disabled={!id} onClick={() => call("dispute", [id])}>Dispute</button>
            <button className="btn-ghost" disabled={!id} onClick={() => call("finalize", [id])}>Finalize</button>
            <button className="btn-ghost" disabled={!id} onClick={() => call("voidIfUnreported", [id])}>Void if unreported</button>
          </div>
        </div>
      </div>
      <TxStatus status={tx.status} hashes={tx.hashes} error={tx.error} />
    </>
  );
}
