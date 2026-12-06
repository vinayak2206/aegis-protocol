"use client";
import { useState } from "react";
import { useAccount, useReadContract } from "wagmi";
import { parseUnits } from "viem";
import { addr } from "@/lib/config";
import { calcAbi, usdcAbi, pmAbi } from "@/lib/abis";
import { useEvents } from "@/hooks/useProtocol";
import { useSend } from "@/hooks/useSend";
import { PageTitle, Badge, TxStatus, NeedWallet } from "@/components/ui";
import { usd, when, eventLabel } from "@/lib/format";

export default function Marketplace() {
  const { address } = useAccount();
  const { events } = useEvents();
  const open = events.filter((e) => e.status === 1);
  const [sel, setSel] = useState<string>("");
  const [cov, setCov] = useState("200");
  const ev = open.find((e) => e.id === sel) ?? open[0];
  const coverage = (() => { try { return parseUnits(cov || "0", 6); } catch { return 0n; } })();
  const windowSecs = ev ? BigInt(Math.max(0, Number(ev.startTime) - Math.floor(Date.now() / 1000))) : 0n;

  const q = useReadContract({ address: addr.calc, abi: calcAbi, functionName: "quote", args: [1, coverage, windowSecs], query: { enabled: !!ev && coverage > 0n } });
  const [risk, fee, total] = (q.data as readonly bigint[] | undefined) ?? [];
  const tx = useSend();

  const buy = () =>
    tx.send([
      { address: addr.usdc, abi: usdcAbi, functionName: "approve", args: [addr.pm, total] },
      { address: addr.pm, abi: pmAbi, functionName: "buyPolicy", args: [1, ev!.id, coverage, (total * 101n) / 100n] },
    ]);

  return (
    <>
      <PageTitle title="Marketplace" sub="Flight delay over 180 minutes. The oracle for this product is simulated." />
      <div className="grid gap-6 lg:grid-cols-2">
        <div className="card space-y-4">
          <div className="flex items-center justify-between"><span className="font-medium">Flight delay &gt; 180 min</span><Badge source="SIMULATED" /></div>
          <div>
            <label className="label" htmlFor="ev">Insured event</label>
            <select id="ev" className="input" value={ev?.id ?? ""} onChange={(e) => setSel(e.target.value)}>
              {open.length === 0 ? <option value="">No open events</option> : null}
              {open.map((e) => <option key={e.id} value={e.id}>{eventLabel(e.id)} · starts {when(e.startTime)}</option>)}
            </select>
          </div>
          <div>
            <label className="label" htmlFor="cov">Coverage (test USDC, 10 to 1,000)</label>
            <input id="cov" className="input" inputMode="decimal" value={cov} onChange={(e) => setCov(e.target.value)} />
          </div>
          <div className="rounded-md border border-navy-700 bg-navy-950 p-3 text-sm">
            <Row k="Risk premium (to pool)" v={risk !== undefined ? `$${usd(risk)}` : "—"} />
            <Row k="Protocol fee (to treasury)" v={fee !== undefined ? `$${usd(fee)}` : "—"} />
            <Row k="You pay" v={total !== undefined ? `$${usd(total)}` : "—"} strong />
            {q.error ? <p className="mt-2 text-xs text-red-300">The contract rejected this quote (coverage out of range?).</p> : null}
          </div>
          {address ? (
            <button className="btn w-full" disabled={!ev || total === undefined || tx.status === "pending"} onClick={buy}>Buy policy</button>
          ) : <NeedWallet />}
          <TxStatus status={tx.status} hashes={tx.hashes} error={tx.error} />
        </div>
        <div className="card text-sm text-ink-dim space-y-2">
          <div className="font-medium text-ink">Before you buy</div>
          <p>The price is computed by the PremiumCalculator contract and re-checked when you buy. A slippage guard rejects the purchase if the price rose by more than 1%.</p>
          <p>Purchases close one hour before the event starts. If the oracle never reports, the policy is voided and the risk premium is refunded. The protocol fee is not refunded in this version.</p>
          <p>Payout equals your coverage if the event is reported as triggered and survives the dispute window.</p>
        </div>
      </div>
    </>
  );
}
const Row = ({ k, v, strong }: { k: string; v: string; strong?: boolean }) => (
  <div className={`flex justify-between py-1 ${strong ? "border-t border-navy-700 pt-2 font-medium" : "text-ink-dim"}`}><span>{k}</span><span className="tabular-nums">{v}</span></div>
);
