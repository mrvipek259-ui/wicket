"use client";

import { use } from "react";
import { browser } from "react-dom";
import { useVault } from "@/hooks/useVault";
import { duration } from "@/lib/format";
import { EarnCard } from "./EarnCard";
import { SellCard } from "./SellCard";
import type { Tab } from "./Tabs";

/** The live part of each tab: it reads the chain and the wallet, so it renders only in the browser. */
export function DApp({ tab }: { tab: Tab }) {
  use(browser("Balances, quotes and the wallet exist only in the browser."));
  return tab === "sell" ? <SellCard /> : <EarnCard />;
}

/** The testnet line at the top of the page, with the queue lengths read live from both chains. */
export function TestnetNote() {
  use(browser("The queue lengths are read from the chain in the browser."));
  const v = useVault();
  return <TestnetLine mock={v.cooldown} demo={v.queueSeconds} mainnet={v.benqiMainnetCooldown} offline={!!v.loadError} />;
}

export function TestnetLine({
  mock,
  demo,
  mainnet,
  offline = false,
}: {
  mock?: bigint;
  demo?: bigint;
  mainnet?: bigint;
  offline?: boolean;
}) {
  return (
    <div className="bg-ink text-[13px] leading-5 text-white/75">
      <div className="mx-auto flex max-w-5xl flex-wrap items-center justify-center gap-x-5 gap-y-0.5 px-4 py-2 text-center sm:px-6">
        <p>
          <span className="font-medium text-white">Avalanche Fuji testnet.</span> sAVAX here is a declared mock of BENQI; its{" "}
          {mock !== undefined ? duration(mock) : "…"} queue runs in {demo !== undefined ? duration(demo) : "…"}.
        </p>
        {mainnet !== undefined && <p>Real BENQI on mainnet now: {duration(mainnet)} queue</p>}
        {offline && <p className="font-medium text-white">Cannot reach Avalanche Fuji right now. Retrying…</p>}
      </div>
    </div>
  );
}
