"use client";
import { useEvents } from "@/hooks/useProtocol";
import { PageTitle, Badge } from "@/components/ui";
import { when, short, eventLabel } from "@/lib/format";
import { EVENT_STATUS } from "@/lib/abis";

export default function Oracle() {
  const { events } = useEvents();
  return (
    <>
      <PageTitle title="Oracle monitor" sub="The reporter is a trusted, simulated party. The dispute window delays a wrong result; it does not make the source independent." />
      <div className="mb-4"><Badge source="SIMULATED" /></div>
      {events.length === 0 ? <div className="card text-sm text-ink-dim">No events registered.</div> : (
        <div className="overflow-x-auto card p-0">
          <table className="w-full text-left text-sm">
            <thead className="text-xs text-ink-dim"><tr>{["Event", "Status", "Starts", "Report deadline", "Reporter", "Outcome", "Dispute ends"].map((h) => <th key={h} className="px-4 py-3 font-normal">{h}</th>)}</tr></thead>
            <tbody>
              {events.map((e) => (
                <tr key={e.id} className="border-t border-navy-700">
                  <td className="px-4 py-3 font-mono text-xs">{eventLabel(e.id)}</td>
                  <td className="px-4 py-3">{EVENT_STATUS[e.status]}</td>
                  <td className="px-4 py-3">{when(e.startTime)}</td>
                  <td className="px-4 py-3">{when(e.reportDeadline)}</td>
                  <td className="px-4 py-3 font-mono text-xs">{e.status >= 2 ? short(e.reporter) : "—"}</td>
                  <td className="px-4 py-3">{e.status >= 2 && e.status !== 5 ? `${e.triggered ? "Triggered" : "Not triggered"} (value ${String(e.observedValue)})` : "—"}</td>
                  <td className="px-4 py-3">{e.disputeEnd ? when(e.disputeEnd) : "—"}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}
