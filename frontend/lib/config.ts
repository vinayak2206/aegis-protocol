import { createConfig, http } from "wagmi";
import { injected } from "wagmi/connectors";
import { foundry, sepolia } from "wagmi/chains";

const ZERO = "0x0000000000000000000000000000000000000000" as `0x${string}`;

export const isLocal = (process.env.NEXT_PUBLIC_CHAIN || "local") === "local";
export const chain = isLocal ? foundry : sepolia;
export const explorerTx = (hash: string) => (isLocal ? null : `https://sepolia.etherscan.io/tx/${hash}`);
export const dataLabel = isLocal ? "LOCAL ANVIL" : "SEPOLIA TESTNET";

// NOTE: each variable must be written literally (process.env.NEXT_PUBLIC_X) or Next.js will not inline it.
export const addr = {
  usdc: (process.env.NEXT_PUBLIC_USDC || ZERO) as `0x${string}`,
  pool: (process.env.NEXT_PUBLIC_POOL || ZERO) as `0x${string}`,
  oracle: (process.env.NEXT_PUBLIC_ORACLE || ZERO) as `0x${string}`,
  pm: (process.env.NEXT_PUBLIC_POLICY_MANAGER || ZERO) as `0x${string}`,
  settlement: (process.env.NEXT_PUBLIC_SETTLEMENT || ZERO) as `0x${string}`,
  calc: (process.env.NEXT_PUBLIC_CALCULATOR || ZERO) as `0x${string}`,
  treasury: (process.env.NEXT_PUBLIC_TREASURY || ZERO) as `0x${string}`,
};

export const wagmiConfig = createConfig({
  chains: [chain] as any,
  connectors: [injected()],
  transports: { [chain.id]: http(process.env.NEXT_PUBLIC_RPC_URL || undefined) } as any,
  batch: { multicall: false },
  ssr: true,
});
