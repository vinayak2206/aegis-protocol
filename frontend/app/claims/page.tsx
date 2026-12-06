"use client";
import { useEffect, useState } from "react";
import { useAccount, usePublicClient } from "wagmi";
import { parseAbiItem } from "viem";
import { addr, explorerTx } from "@/lib/config";
import { settlementAbi, POLICY_STATUS } from "@/lib/abis";
import { usePolicies, useEvents } from "@/hooks/useProtocol";
import { useSend } from "@/hooks/useSend";
import { PageTitle, TxStatus, NeedWallet } from "@/components/ui";
import { usd, short } from "@/lib/format";

export default function Claims() {
  const { address } = useAccount();
  const { policies, refetch } = usePolicies(address);
  const { events } = useEvents();
  const tx = useSend(refetch);
  const client = usePublicClient();
  const [logs, setLogs] = useState<any[]>([]);

  useEffect(() => {
    if (!client) return;
    client.getLogs({ address: addr.settlement, event: parseAbiItem("event ClaimPaid(uint256 indexed policyId, address indexed holder, uint256 amount, address indexed caller)"), fromBlock: 0n })
      .then((l) => setLogs(l.reverse())).catch(() => setLogs([]));
  }, [client, tx.status]);

  if (!address) return <><PageTitle title="Claims" /><NeedWallet /></>;
  const settleable = policies.filter((p) => {
    const ev = events.find((e) => e.id === p.eventId);
    return p.status === 0 && ev && (ev.status === 4 || ev.status === 5);
  });
  return (
    <>
      <PageTitle title="Claims and settlement" sub="Once an event is final, anyone can settle a policy. The payout always goes to the policy holder, never to the caller." />
      <div className="card mb-6">
        <div className="mb-3 font-medium">Ready to settle</div>
        {settleable.length === 0 ? <p className="text-sm text-ink-dim">Nothing to settle yet.</p> : settleable.map((p) => {
          const ev = events.find((e) => e.id === p.eventId)!;
          const kind = ev.status === 5 ? `refund $${usd(p.netPremium)}` : ev.triggered ? `payout $${usd(p.coverage)}` : "no payout (event not triggered)";
          return (
            <div key={String(p.id)} className="flex items-center justify-between border-t border-navy-700 py-3 text-sm first:border-t-0">
              <span>Policy #{String(p.id)} · {kind}</span>
              <button className="btn" disabled={tx.status === "pending"} onClick={() => tx.send([{ address: addr.settlement, abi: settlementAbi, functionName: "settle", args: [p.id] }])}>Settle</button>
            </div>
          );
        })}
        <TxStatus status={tx.status} hashes={tx.hashes} error={tx.error} />
      </div>
      <div className="card">
        <div className="mb-3 font-medium">Claim history (ClaimPaid events)</div>
        {logs.length === 0 ? <p className="text-sm text-ink-dim">No claims paid yet.</p> : (
          <table className="w-full text-left text-sm"><thead className="text-xs text-ink-dim"><tr><th className="py-2 font-normal">Policy</th><th className="font-normal">Holder</th><th className="font-normal">Amount</th><th className="font-normal">Tx</th></tr></thead>
            <tbody>{logs.map((l) => (
              <tr key={l.transactionHash + l.logIndex} className="border-t border-navy-700">
                <td className="py-2">#{String(l.args.policyId)}</td><td className="font-mono text-xs">{short(l.args.holder)}</td><td>${usd(l.args.amount)}</td>
                <td className="font-mono text-xs">{explorerTx(l.transactionHash) ? <a className="text-teal-400 underline" href={explorerTx(l.transactionHash)!} target="_blank" rel="noreferrer">{short(l.transactionHash)}</a> : short(l.transactionHash)}</td>
              </tr>))}</tbody></table>
        )}
      </div>
    </>
  );
}
