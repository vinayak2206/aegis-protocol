"use client";
import { useEffect, useState } from "react";
import { Bar, BarChart, CartesianGrid, Legend, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { PageTitle, Badge } from "@/components/ui";

type Row = { liquidity: number; p_true: number; mean_return: number; prob_lp_loss: number; mean_max_drawdown: number; rejected_purchase_share: number };

export default function Analytics() {
  const [rows, setRows] = useState<Row[]>([]);
  useEffect(() => { fetch("/data/monte_carlo.json").then((r) => r.json()).then(setRows).catch(() => setRows([])); }, []);
  const byP = [0.02, 0.05, 0.08, 0.12].map((p) => {
    const o: any = { p: `${p * 100}%` };
    rows.filter((r) => r.p_true === p).forEach((r) => { o[`$${r.liquidity / 1000}k`] = +(r.prob_lp_loss * 100).toFixed(1); });
    return o;
  });
  const dd = [0.02, 0.05, 0.08, 0.12].map((p) => {
    const o: any = { p: `${p * 100}%` };
    rows.filter((r) => r.p_true === p).forEach((r) => { o[`$${r.liquidity / 1000}k`] = +(r.mean_max_drawdown * 100).toFixed(1); });
    return o;
  });
  const colors = { "$20k": "#64748b", "$100k": "#2dd4bf", "$500k": "#38bdf8" } as any;
  return (
    <>
      <PageTitle title="Risk analytics" sub="Monte Carlo of the pool's accounting rules (52 weekly events, 2,000 paths per cell, fixed seed). It tests the economics of the rules, not real flight risk. Pricing assumes a 5% event probability." />
      <div className="mb-4"><Badge source="SIMULATED" /></div>
      <div className="grid gap-6 lg:grid-cols-2">
        <Chart title="Probability an LP ends the year with a loss (%)" data={byP} colors={colors} />
        <Chart title="Average maximum drawdown (%)" data={dd} colors={colors} />
      </div>
      <p className="mt-6 max-w-3xl text-sm text-ink-dim">Reading: when the true event probability matches the priced 5%, LPs still lose in roughly a quarter of simulated years, because every policy on an event pays together. When the true probability is above the priced one, most years lose. Premium accuracy and event diversification matter more than pool size; a larger pool mainly reduces drawdown and rejected purchases.</p>
    </>
  );
}
function Chart({ title, data, colors }: { title: string; data: any[]; colors: any }) {
  return (
    <div className="card">
      <div className="mb-3 text-sm font-medium">{title} <span className="text-xs text-ink-dim">by true event probability</span></div>
      <div style={{ height: 280 }}>
        <ResponsiveContainer width="100%" height="100%">
          <BarChart data={data}>
            <CartesianGrid stroke="#1a2a47" vertical={false} />
            <XAxis dataKey="p" stroke="#93a4bf" fontSize={12} />
            <YAxis stroke="#93a4bf" fontSize={12} />
            <Tooltip contentStyle={{ background: "#0b1526", border: "1px solid #1a2a47" }} />
            <Legend />
            {Object.keys(colors).map((k) => <Bar key={k} dataKey={k} fill={colors[k]} />)}
          </BarChart>
        </ResponsiveContainer>
      </div>
    </div>
  );
}
