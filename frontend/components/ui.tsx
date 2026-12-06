"use client";
import { explorerTx } from "@/lib/config";
import { short } from "@/lib/format";

export type Source = "ON-CHAIN" | "SIMULATED" | "TESTNET";
const tone: Record<Source, string> = {
  "ON-CHAIN": "bg-teal-500/15 text-teal-300",
  SIMULATED: "bg-amber-500/15 text-amber-300",
  TESTNET: "bg-sky-500/15 text-sky-300",
};
export function Badge({ source }: { source: Source }) {
  return <span className={`rounded px-1.5 py-0.5 text-[11px] ${tone[source]}`}>{source}</span>;
}

export function Stat({ label, value, source = "ON-CHAIN", hint }: { label: string; value: React.ReactNode; source?: Source; hint?: string }) {
  return (
    <div className="card">
      <div className="mb-2 flex items-center justify-between gap-2">
        <span className="text-xs text-ink-dim">{label}</span>
        <Badge source={source} />
      </div>
      <div className="text-2xl font-semibold tabular-nums">{value}</div>
      {hint ? <div className="mt-1 text-xs text-ink-dim">{hint}</div> : null}
    </div>
  );
}

export function PageTitle({ title, sub }: { title: string; sub?: string }) {
  return (
    <div className="mb-6">
      <h1 className="text-2xl font-semibold tracking-tight">{title}</h1>
      {sub ? <p className="mt-1 max-w-2xl text-sm text-ink-dim">{sub}</p> : null}
    </div>
  );
}

export function TxStatus({ status, hashes, error }: { status: string; hashes: string[]; error?: string }) {
  if (status === "idle") return null;
  return (
    <div className="mt-3 rounded-md border border-navy-700 bg-navy-950 p-3 text-xs" role="status">
      <div className={status === "error" ? "text-red-300" : status === "ok" ? "text-teal-300" : "text-ink-dim"}>
        {status === "pending" ? "Waiting for confirmation…" : status === "ok" ? "Confirmed on-chain." : error}
      </div>
      {hashes.map((h) => (
        <div key={h} className="mt-1 font-mono">
          {explorerTx(h) ? <a className="text-teal-400 underline" href={explorerTx(h)!} target="_blank" rel="noreferrer">{short(h)}</a> : h}
        </div>
      ))}
    </div>
  );
}

export const NeedWallet = () => <div className="card text-sm text-ink-dim">Connect a wallet to continue.</div>;
