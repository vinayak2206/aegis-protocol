"use client";
import { Stat, PageTitle } from "@/components/ui";
import { usePool, usePolicyCount } from "@/hooks/useProtocol";
import { usd, pct } from "@/lib/format";

export default function Dashboard() {
  const p = usePool();
  const count = usePolicyCount();
  return (
    <>
      <PageTitle title="Pool dashboard" sub="All figures are read from the contracts every few seconds. Nothing on this page is computed by the frontend except formatting." />
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <Stat label="Pool NAV (LP-owned)" value={`$${usd(p.nav)}`} hint="balance − unearned premium − pending payouts" />
        <Stat label="Free capital" value={`$${usd(p.free)}`} hint="withdrawable by LPs right now" />
        <Stat label="Reserved liabilities" value={`$${usd(p.reserved)}`} hint="100% of open coverage" />
        <Stat label="Utilization" value={pct(p.utilBps)} hint="reserved ÷ NAV (cap 80%)" />
        <Stat label="Unearned premium" value={`$${usd(p.unearned)}`} hint="held until the event resolves" />
        <Stat label="Pending payouts" value={`$${usd(p.pending)}`} />
        <Stat label="Premium earned" value={`$${usd(p.earned)}`} />
        <Stat label="Claims paid" value={`$${usd(p.claims)}`} />
        <Stat label="Policies sold" value={String(count.data ?? "—")} />
        <Stat label="Solvency" value={p.solvent === undefined ? "—" : p.solvent ? "Solvent" : "INSOLVENT"} hint="cash covers owed amounts and NAV covers open liabilities" />
      </div>
      <p className="mt-6 text-xs text-ink-dim">Stablecoin is a test token. Pricing parameters are illustrative, not actuarial.</p>
    </>
  );
}
