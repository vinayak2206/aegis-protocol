"use client";
import { useAccount } from "wagmi";
import { usePolicies, useEvents } from "@/hooks/useProtocol";
import { PageTitle, NeedWallet } from "@/components/ui";
import { usd, when, eventLabel } from "@/lib/format";
import { POLICY_STATUS, EVENT_STATUS } from "@/lib/abis";

export default function Policies() {
  const { address } = useAccount();
  const { policies } = usePolicies(address);
  const { events } = useEvents();
  if (!address) return <><PageTitle title="My policies" /><NeedWallet /></>;
  return (
    <>
      <PageTitle title="My policies" sub="Read from PolicyManager. Status changes only through ClaimSettlement." />
      {policies.length === 0 ? <div className="card text-sm text-ink-dim">No policies yet. Buy one in the marketplace.</div> : (
        <div className="overflow-x-auto card p-0">
          <table className="w-full text-left text-sm">
            <thead className="text-xs text-ink-dim"><tr>{["ID", "Event", "Event status", "Coverage", "Premium paid", "Purchased", "Policy status"].map((h) => <th key={h} className="px-4 py-3 font-normal">{h}</th>)}</tr></thead>
            <tbody>
              {policies.map((p) => {
                const ev = events.find((e) => e.id === p.eventId);
                return (
                  <tr key={String(p.id)} className="border-t border-navy-700">
                    <td className="px-4 py-3">#{String(p.id)}</td>
                    <td className="px-4 py-3 font-mono text-xs">{eventLabel(p.eventId)}</td>
                    <td className="px-4 py-3">{ev ? EVENT_STATUS[ev.status] : "—"}{ev?.status === 4 ? (ev.triggered ? " · triggered" : " · not triggered") : ""}</td>
                    <td className="px-4 py-3 tabular-nums">${usd(p.coverage)}</td>
                    <td className="px-4 py-3 tabular-nums">${usd(p.netPremium + p.fee)}</td>
                    <td className="px-4 py-3">{when(p.purchasedAt)}</td>
                    <td className="px-4 py-3">{POLICY_STATUS[p.status]}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}
