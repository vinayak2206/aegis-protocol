import { formatUnits, keccak256, toBytes } from "viem";
export const usd = (v?: bigint, dp = 2) =>
  v === undefined ? "—" : Number(formatUnits(v, 6)).toLocaleString(undefined, { minimumFractionDigits: dp, maximumFractionDigits: dp });
export const pct = (bps?: bigint) => (bps === undefined ? "—" : `${(Number(bps) / 100).toFixed(1)}%`);
export const short = (s?: string) => (s ? `${s.slice(0, 6)}…${s.slice(-4)}` : "—");
export const when = (t?: bigint | number) => (t ? new Date(Number(t) * 1000).toLocaleString() : "—");
const KNOWN_EVENTS = ["FLIGHT-KE123-2026-12-24"]; // readable names for registered demo events
const NAMES: Record<string, string> = Object.fromEntries(KNOWN_EVENTS.map((n) => [keccak256(toBytes(n)).toLowerCase(), n]));
export const eventLabel = (id: string) => NAMES[id.toLowerCase()] ?? `${id.slice(0, 10)}…`;
