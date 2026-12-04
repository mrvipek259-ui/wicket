"use client";

import { createContext, use, useState, type KeyboardEvent, type ReactNode } from "react";

export type Tab = "sell" | "earn";

const TABS: { id: Tab; label: string }[] = [
  { id: "sell", label: "Sell" },
  { id: "earn", label: "Earn" },
];

const TabContext = createContext<{ tab: Tab; setTab: (tab: Tab) => void }>({ tab: "sell", setTab: () => {} });

/** Holds which side of Wicket is open: selling sAVAX or earning the fee. */
export function TabsProvider({ children }: { children: ReactNode }) {
  const [tab, setTab] = useState<Tab>("sell");
  return <TabContext value={{ tab, setTab }}>{children}</TabContext>;
}

/** Header tabs. Arrow keys move between them, as in any tab list. */
export function TabList({ className = "" }: { className?: string }) {
  const { tab, setTab } = use(TabContext);

  const onKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return;
    const step = event.key === "ArrowRight" ? 1 : TABS.length - 1;
    const next = TABS[(TABS.findIndex((t) => t.id === tab) + step) % TABS.length].id;
    setTab(next);
    document.getElementById(`tab-${next}`)?.focus();
  };

  return (
    <div role="tablist" aria-label="Wicket" onKeyDown={onKeyDown} className={`flex gap-6 ${className}`}>
      {TABS.map((t) => {
        const selected = tab === t.id;
        return (
          <button
            key={t.id}
            id={`tab-${t.id}`}
            type="button"
            role="tab"
            aria-selected={selected}
            aria-controls={`panel-${t.id}`}
            tabIndex={selected ? 0 : -1}
            onClick={() => setTab(t.id)}
            className={`relative flex h-11 items-center text-[15px] font-medium transition-colors sm:h-full ${
              selected
                ? "text-ink after:absolute after:inset-x-0 after:-bottom-px after:h-0.5 after:rounded-full after:bg-ink"
                : "text-muted hover:text-ink"
            }`}
          >
            {t.label}
          </button>
        );
      })}
    </div>
  );
}

/** Shows its children only while `tab` is open, for text outside the tab panel such as the page title. */
export function ForTab({ tab, children }: { tab: Tab; children: ReactNode }) {
  const { tab: open } = use(TabContext);
  return open === tab ? children : null;
}

export function TabPanel({ tab, children }: { tab: Tab; children: ReactNode }) {
  const { tab: open } = use(TabContext);
  return (
    <div role="tabpanel" id={`panel-${tab}`} aria-labelledby={`tab-${tab}`} hidden={open !== tab}>
      {children}
    </div>
  );
}
