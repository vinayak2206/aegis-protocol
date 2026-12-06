import Link from "next/link";

const steps = [
  ["Buy", "Pick an insured event and a coverage amount. The contract computes the premium; the page only displays it."],
  ["Report", "A designated reporter submits the outcome. In this prototype the reporter is simulated and trusted."],
  ["Dispute window", "A fixed window lets a disputer freeze a wrong report before it becomes final."],
  ["Settle", "After finalization anyone can trigger the payout. Funds always go to the policyholder."],
];

export default function Landing() {
  return (
    <div className="space-y-14">
      <section className="max-w-3xl pt-6">
        <h1 className="text-4xl font-semibold leading-tight tracking-tight">Insurance that pays out from a pool that can always afford it.</h1>
        <p className="mt-4 text-ink-dim">
          AEGIS is a parametric insurance protocol. Every unit of coverage is reserved against liquidity-provider capital before a
          policy is sold, outcomes are finalized through a dispute window, and settlement is permissionless.
        </p>
        <div className="mt-6 flex gap-3">
          <Link href="/marketplace" className="btn">Buy a policy</Link>
          <Link href="/dashboard" className="btn-ghost">View the pool</Link>
        </div>
        <p className="mt-4 text-xs text-ink-dim">Testnet prototype with a simulated oracle and test stablecoin. Not audited. No real funds.</p>
      </section>

      <section>
        <h2 className="mb-4 text-lg font-medium">How a policy works</h2>
        <ol className="grid gap-4 md:grid-cols-4">
          {steps.map(([t, d], i) => (
            <li key={t} className="card">
              <div className="text-sm font-medium"><span className="mr-2 text-teal-400">{i + 1}</span>{t}</div>
              <p className="mt-2 text-sm text-ink-dim">{d}</p>
            </li>
          ))}
        </ol>
      </section>

      <section className="grid gap-4 md:grid-cols-3">
        {[
          ["Fully reserved", "Coverage is reserved 100% against pool capital. Withdrawals cannot take capital that backs open policies."],
          ["Fail-safe oracle", "A missing or disputed result ends in a refund or no payout, never in an unsafe payout."],
          ["Measured, not claimed", "Attack and stress tests are executed in Foundry; the report uses their actual output."],
        ].map(([t, d]) => (
          <div key={t} className="card">
            <div className="font-medium">{t}</div>
            <p className="mt-2 text-sm text-ink-dim">{d}</p>
          </div>
        ))}
      </section>
    </div>
  );
}
