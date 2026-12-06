"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useAccount, useConnect, useDisconnect } from "wagmi";
import { short } from "@/lib/format";
import { dataLabel } from "@/lib/config";
import { usePaused } from "@/hooks/useProtocol";

const links = [
  ["/dashboard", "Dashboard"], ["/marketplace", "Marketplace"], ["/policies", "My policies"], ["/liquidity", "Liquidity"],
  ["/oracle", "Oracle"], ["/claims", "Claims"], ["/analytics", "Analytics"], ["/admin", "Admin"],
] as const;

export default function Nav() {
  const path = usePathname();
  const { address, isConnected } = useAccount();
  const { connect, connectors } = useConnect();
  const { disconnect } = useDisconnect();
  const paused = usePaused();
  return (
    <header className="sticky top-0 z-20 border-b border-navy-700 bg-navy-950/95 backdrop-blur">
      <div className="mx-auto flex max-w-6xl flex-wrap items-center gap-x-6 gap-y-2 px-4 py-3">
        <Link href="/" className="text-base font-semibold tracking-tight">AEGIS</Link>
        <nav className="flex flex-1 flex-wrap gap-x-4 gap-y-1 text-sm">
          {links.map(([href, label]) => (
            <Link key={href} href={href} className={path === href ? "text-teal-400" : "text-ink-dim hover:text-ink"}>{label}</Link>
          ))}
        </nav>
        {paused.data ? <span className="rounded bg-red-500/15 px-2 py-1 text-xs text-red-300">PAUSED</span> : null}
        <span className="rounded border border-navy-700 px-2 py-1 text-xs text-ink-dim">{dataLabel}</span>
        {isConnected ? (
          <button className="btn-ghost" onClick={() => disconnect()}>{short(address)}</button>
        ) : (
          <button className="btn" onClick={() => connect({ connector: connectors[0] })}>Connect wallet</button>
        )}
      </div>
    </header>
  );
}
