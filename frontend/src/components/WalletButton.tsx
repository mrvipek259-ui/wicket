"use client";

import { use, useState } from "react";
import { browser } from "react-dom";
import { useAccount, useConnect, useDisconnect, useSwitchChain } from "wagmi";
import { fuji } from "@/lib/config";
import { shortAddress } from "@/lib/format";

const quiet =
  "flex h-9 items-center gap-2 rounded-lg border border-line bg-surface px-3 text-sm font-medium text-ink transition-colors hover:bg-field";
const tinted =
  "flex h-9 items-center gap-2 rounded-lg bg-accent-tint px-3.5 text-sm font-semibold whitespace-nowrap text-accent-strong transition-colors hover:bg-accent-tint-hover disabled:opacity-70";

/** Header button: connect, switch to Fuji, or show the connected address (click to disconnect). */
export function WalletButton() {
  use(browser("The wallet connection exists only in the browser."));
  const { address, chainId, isConnected } = useAccount();
  const { disconnect } = useDisconnect();
  const { switchChain, isPending } = useSwitchChain();

  if (!isConnected || !address) return <ConnectButton />;
  if (chainId !== fuji.id) {
    return (
      <button type="button" disabled={isPending} onClick={() => switchChain({ chainId: fuji.id })} className={tinted}>
        Switch to Fuji
      </button>
    );
  }
  return (
    <button type="button" onClick={() => disconnect()} title="Disconnect" className={quiet}>
      <span className="h-2 w-2 rounded-full bg-good" aria-hidden />
      <span className="tabular-nums">{shortAddress(address)}</span>
    </button>
  );
}

/** Lists the browser wallets found on this device (Core, MetaMask…) and connects on Fuji. */
export function ConnectButton({ wide = false }: { wide?: boolean }) {
  const { connectors, connect, isPending, error } = useConnect();
  const [open, setOpen] = useState(false);
  const found = connectors.filter((c) => c.id !== "injected");
  const options = found.length > 0 ? found : connectors;

  const choose = (index: number) => {
    setOpen(false);
    connect({ connector: options[index], chainId: fuji.id });
  };

  return (
    <div className={wide ? "relative w-full" : "relative"}>
      <button
        type="button"
        disabled={isPending}
        aria-expanded={options.length === 1 ? undefined : open}
        onClick={() => (options.length === 1 ? choose(0) : setOpen((o) => !o))}
        className={
          wide
            ? "min-h-12 w-full rounded-xl bg-accent-strong px-4 py-3 text-[15px] leading-6 font-semibold text-white transition-colors hover:bg-accent-hover disabled:opacity-70"
            : tinted
        }
      >
        {isPending ? "Check your wallet…" : "Connect wallet"}
      </button>
      {open && (
        <ul
          className={`absolute z-20 mt-2 overflow-hidden rounded-xl border border-line bg-surface py-1 shadow-[0_8px_24px_rgb(21_23_28/0.10)] ${
            wide ? "inset-x-0" : "right-0 w-60"
          }`}
        >
          {options.map((c, i) => (
            <li key={c.uid}>
              <button
                type="button"
                onClick={() => choose(i)}
                className="flex w-full items-center gap-3 px-4 py-2.5 text-left text-sm text-ink transition-colors hover:bg-field"
              >
                {/* eslint-disable-next-line @next/next/no-img-element -- wallet icons are data URIs from EIP-6963 */}
                {c.icon ? <img src={c.icon} alt="" className="h-5 w-5" /> : null}
                {c.id === "injected" ? "Browser wallet" : c.name}
              </button>
            </li>
          ))}
        </ul>
      )}
      {error && (
        <p
          className={
            wide
              ? "mt-2 text-[13px] text-warn"
              : "absolute right-0 top-full z-20 mt-2 w-64 rounded-lg border border-line bg-surface px-3 py-2 text-[13px] text-warn shadow-[0_8px_24px_rgb(21_23_28/0.10)]"
          }
        >
          {/provider not found/i.test(error.message)
            ? "No wallet found. Install Core (core.app) or MetaMask, then reload."
            : error.message.split("\n")[0]}
        </p>
      )}
    </div>
  );
}
