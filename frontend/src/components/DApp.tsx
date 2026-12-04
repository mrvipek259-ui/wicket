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

/** The testnet line under the page title, with the queue lengths read live from both chains. */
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
    <p className="mt-3 text-[13px] leading-5 text-pretty text-muted">
      sAVAX here is a declared mock of BENQI; its{" "}
      <span className="whitespace-nowrap">{mock !== undefined ? duration(mock) : "…"} queue</span> runs in{" "}
      <span className="whitespace-nowrap">{demo !== undefined ? duration(demo) : "…"}.</span>
      {mainnet !== undefined && (
        <>
          {" "}
          Real BENQI on mainnet now: <span className="whitespace-nowrap">{duration(mainnet)} queue.</span>
        </>
      )}
      {offline && <span className="font-medium text-warn"> Cannot reach Avalanche Fuji right now. Retrying…</span>}
    </p>
  );
}
