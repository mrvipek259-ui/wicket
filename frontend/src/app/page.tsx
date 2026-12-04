import { Suspense, type ReactNode } from "react";
import { DApp, TestnetLine, TestnetNote } from "@/components/DApp";
import { AvaxIcon, ChevronDownIcon, ExternalIcon } from "@/components/icons";
import { TabList, TabPanel, TabsProvider } from "@/components/Tabs";
import { WalletButton } from "@/components/WalletButton";
import { REPO, addressUrl } from "@/lib/config";
import { FUJI_DEPLOYMENT } from "@/lib/contracts.generated";

const FAQ = [
  {
    q: "Where does the AVAX come from?",
    a: "From depositors. They put AVAX in the vault, and your sale is paid from the part that is not waiting in BENQI's queue, in the same transaction.",
  },
  {
    q: "Who gets the fee?",
    a: "Depositors, all of it. The fee stays in the vault, so each wEXIT share is worth a little more AVAX. The vault has no owner.",
  },
  {
    q: "What happens to the sAVAX I sell?",
    a: "In the same transaction, the vault puts it in BENQI's unstaking queue. When the wait is over, anyone can press Collect, and BENQI pays the AVAX back to the vault.",
  },
  {
    q: "Can depositors withdraw at any time?",
    a: "Yes, up to the AVAX that is not in the queue; the rest comes back as BENQI pays. If BENQI never paid, depositors would lose that part. The fee is what they earn for taking this risk.",
  },
  {
    q: "Why is sAVAX a mock on Fuji?",
    a: "BENQI is not deployed on Fuji. MockStakedAvax is a declared mock: it implements the part of BENQI's interface that the vault uses, at a 1:1 rate with no rewards, and its queue is sped up for the demo. The same sale, queue and collect run against the real BENQI contract in a mainnet-fork test.",
  },
];

export default function Home() {
  return (
    <TabsProvider>
      <Suspense fallback={<TestnetLine />}>
        <TestnetNote />
      </Suspense>

      <header className="border-b border-line bg-surface">
        <div className="mx-auto flex max-w-5xl flex-wrap items-center gap-x-10 px-4 sm:h-16 sm:flex-nowrap sm:px-6">
          <div className="flex h-14 items-center gap-2 sm:h-auto">
            <Logo />
            <span className="text-[17px] font-semibold tracking-tight">Wicket</span>
          </div>
          <TabList className="order-last w-full sm:order-none sm:w-auto sm:self-stretch" />
          <div className="ml-auto flex items-center gap-2">
            <span className="hidden h-9 items-center gap-2 rounded-lg border border-line px-3 text-sm font-medium text-ink sm:flex">
              <AvaxIcon size={16} />
              Avalanche Fuji
            </span>
            <Suspense fallback={<div className="h-9 w-[124px] rounded-lg bg-field" />}>
              <WalletButton />
            </Suspense>
          </div>
        </div>
      </header>

      <main className="mx-auto w-full max-w-[480px] flex-1 px-4 pb-16 pt-8 sm:pt-12">
        <TabPanel tab="sell">
          <Heading title="Sell sAVAX">Get AVAX now instead of waiting in BENQI&apos;s unstaking queue.</Heading>
          <Suspense fallback={<Placeholder height={516} />}>
            <DApp tab="sell" />
          </Suspense>
        </TabPanel>
        <TabPanel tab="earn">
          <Heading title="Earn the fee">Deposit AVAX. Every sale pays its fee to depositors.</Heading>
          <Suspense fallback={<Placeholder height={556} />}>
            <DApp tab="earn" />
          </Suspense>
        </TabPanel>

        <section aria-labelledby="faq" className="mt-12">
          <h2 id="faq" className="px-1 text-[15px] font-semibold">
            FAQ
          </h2>
          <div className="mt-3 divide-y divide-line rounded-2xl border border-line bg-surface">
            {FAQ.map(({ q, a }) => (
              <details key={q} className="group px-4 sm:px-5">
                <summary className="flex cursor-pointer list-none items-center justify-between gap-4 py-3.5 text-sm font-medium [&::-webkit-details-marker]:hidden">
                  {q}
                  <ChevronDownIcon className="shrink-0 text-muted transition-transform group-open:rotate-180" />
                </summary>
                <p className="-mt-1 pb-4 text-sm leading-6 text-muted">{a}</p>
              </details>
            ))}
          </div>
        </section>
      </main>

      <footer className="border-t border-line">
        <div className="mx-auto flex max-w-5xl flex-col gap-2 px-4 py-6 text-[13px] text-muted sm:flex-row sm:justify-between sm:gap-8 sm:px-6">
          <p>
            Contracts on Avalanche Fuji, source verified:{" "}
            <FooterLink href={addressUrl(FUJI_DEPLOYMENT.exitVault)}>ExitVault</FooterLink> ·{" "}
            <FooterLink href={addressUrl(FUJI_DEPLOYMENT.stakedAvax)}>MockStakedAvax (declared mock)</FooterLink>. Real BENQI is
            tested on a mainnet fork.
          </p>
          <p className="shrink-0">
            <FooterLink href={REPO}>Source on GitHub</FooterLink> · DeFi Hackathon, 4Vision × Team1 Türkiye
          </p>
        </div>
      </footer>
    </TabsProvider>
  );
}

function Heading({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div className="mb-5 px-1">
      <h1 className="text-[26px] font-semibold tracking-tight">{title}</h1>
      <p className="mt-1 text-[15px] text-pretty text-muted">{children}</p>
    </div>
  );
}

/** Holds the card's place until the browser renders it with live data. */
function Placeholder({ height }: { height: number }) {
  return (
    <div
      className="rounded-2xl border border-line bg-surface motion-safe:animate-pulse"
      style={{ height }}
      role="status"
      aria-label="Loading live data"
    />
  );
}

function FooterLink({ href, children }: { href: string; children: ReactNode }) {
  return (
    <a
      href={href}
      target="_blank"
      rel="noreferrer"
      className="inline-flex items-center gap-0.5 text-ink underline decoration-line underline-offset-2 transition-colors hover:decoration-ink"
    >
      {children}
      <ExternalIcon className="text-muted" />
    </a>
  );
}

function Logo() {
  // A wicket: the small door cut into a large gate.
  return (
    <svg width="28" height="28" viewBox="0 0 28 28" aria-hidden>
      <rect width="28" height="28" rx="8" className="fill-accent" />
      <rect x="10" y="10" width="8" height="12" rx="1.5" fill="white" />
    </svg>
  );
}
