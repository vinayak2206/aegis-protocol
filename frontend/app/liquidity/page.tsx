"use client";
import { useState } from "react";
import { useAccount } from "wagmi";
import { useReadContracts } from "@/lib/reads";
import { parseUnits } from "viem";
import { addr } from "@/lib/config";
import { poolAbi, usdcAbi } from "@/lib/abis";
import { usePool } from "@/hooks/useProtocol";
import { useSend } from "@/hooks/useSend";
import { PageTitle, Stat, TxStatus, NeedWallet } from "@/components/ui";
import { usd, pct, when } from "@/lib/format";

export default function Liquidity() {
  const { address } = useAccount();
  const pool = usePool();
  const [amt, setAmt] = useState("1000");
  const [wd, setWd] = useState("100");
  const me = useReadContracts({
    contracts: [
      { address: addr.pool, abi: poolAbi, functionName: "balanceOf", args: [address!] },
      { address: addr.pool, abi: poolAbi, functionName: "maxWithdraw", args: [address!] },
      { address: addr.pool, abi: poolAbi, functionName: "lockedUntil", args: [address!] },
      { address: addr.usdc, abi: usdcAbi, functionName: "balanceOf", args: [address!] },
    ],
    query: { enabled: !!address, refetchInterval: 4000 },
  });
  const shares = me.data?.[0]?.result as bigint | undefined;
  const maxW = me.data?.[1]?.result as bigint | undefined;
  const lock = me.data?.[2]?.result as bigint | undefined;
  const bal = me.data?.[3]?.result as bigint | undefined;
  const tx = useSend(() => { me.refetch(); pool.refetch(); });
  const parse = (s: string) => { try { return parseUnits(s || "0", 6); } catch { return 0n; } };

  return (
    <>
      <PageTitle title="Liquidity" sub="Deposit test USDC for LP shares (ERC-4626). Premium becomes LP revenue only when its event resolves. Returns are not guaranteed and LPs can lose capital." />
      <div className="mb-6 grid gap-4 sm:grid-cols-3">
        <Stat label="Pool utilization" value={pct(pool.utilBps)} />
        <Stat label="Free capital (pool-wide)" value={`$${usd(pool.free)}`} />
        <Stat label="Pool NAV" value={`$${usd(pool.nav)}`} />
      </div>
      {!address ? <NeedWallet /> : (
        <div className="grid gap-6 lg:grid-cols-2">
          <div className="card space-y-3">
            <div className="font-medium">Your position</div>
            <div className="text-sm text-ink-dim">Wallet: ${usd(bal)} test USDC</div>
            <div className="text-sm text-ink-dim">Shares: {shares !== undefined ? (Number(shares) / 1e12).toFixed(4) : "—"} aLP</div>
            <div className="text-sm text-ink-dim">Withdrawable now: ${usd(maxW)}</div>
            <div className="text-xs text-ink-dim">{lock && lock > BigInt(Math.floor(Date.now() / 1000)) ? `Deposit lock until ${when(lock)}` : "No deposit lock active"}. Withdrawals also freeze while any reported outcome is still in its dispute window.</div>
            <button className="btn-ghost" onClick={() => tx.send([{ address: addr.usdc, abi: usdcAbi, functionName: "mint", args: [address, parseUnits("10000", 6)] }])}>Mint 10,000 test USDC</button>
          </div>
          <div className="card space-y-5">
            <div>
              <label className="label" htmlFor="dep">Deposit (test USDC)</label>
              <div className="flex gap-2">
                <input id="dep" className="input" value={amt} onChange={(e) => setAmt(e.target.value)} />
                <button className="btn" disabled={tx.status === "pending"} onClick={() => tx.send([
                  { address: addr.usdc, abi: usdcAbi, functionName: "approve", args: [addr.pool, parse(amt)] },
                  { address: addr.pool, abi: poolAbi, functionName: "deposit", args: [parse(amt), address] },
                ])}>Deposit</button>
              </div>
            </div>
            <div>
              <label className="label" htmlFor="wd">Withdraw (test USDC)</label>
              <div className="flex gap-2">
                <input id="wd" className="input" value={wd} onChange={(e) => setWd(e.target.value)} />
                <button className="btn-ghost" disabled={tx.status === "pending"} onClick={() => tx.send([{ address: addr.pool, abi: poolAbi, functionName: "withdraw", args: [parse(wd), address, address] }])}>Withdraw</button>
              </div>
              {maxW !== undefined && parse(wd) > maxW ? <p className="mt-1 text-xs text-amber-300">Above your withdrawable amount: the contract will reject this.</p> : null}
            </div>
            <TxStatus status={tx.status} hashes={tx.hashes} error={tx.error} />
          </div>
        </div>
      )}
    </>
  );
}
