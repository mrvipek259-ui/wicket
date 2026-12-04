"use client";

import { useId, type ReactNode } from "react";
import type { TxState } from "@/hooks/useTx";
import { txUrl } from "@/lib/config";
import { AvaxIcon, ChevronDownIcon, ExternalIcon, SavaxIcon, Spinner } from "./icons";

export function Card({ children }: { children: ReactNode }) {
  return <div className="flex flex-col gap-5 rounded-[20px] border border-line bg-surface p-4 sm:p-5">{children}</div>;
}

/** The one red button of a form. */
export const primaryButton =
  "min-h-12 w-full rounded-[14px] bg-accent-strong px-4 py-3 text-[15px] leading-6 font-semibold text-balance text-white transition-colors hover:bg-accent-hover disabled:cursor-not-allowed disabled:bg-line disabled:text-muted";

export function PrimaryButton({
  children,
  onClick,
  disabled,
}: {
  children: ReactNode;
  onClick?: () => void;
  disabled?: boolean;
}) {
  return (
    <button type="button" onClick={onClick} disabled={disabled} className={primaryButton}>
      {children}
    </button>
  );
}

export function SecondaryButton({
  children,
  onClick,
  disabled,
}: {
  children: ReactNode;
  onClick?: () => void;
  disabled?: boolean;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className="min-h-[46px] w-full rounded-[14px] border border-line px-4 py-2.5 text-sm leading-5 font-semibold text-balance text-ink transition-colors hover:border-faint disabled:cursor-not-allowed disabled:text-muted"
    >
      {children}
    </button>
  );
}

/** Small text button inside a field, such as Max. */
export function FieldButton({ children, onClick, title }: { children: ReactNode; onClick: () => void; title?: string }) {
  return (
    <button
      type="button"
      onClick={onClick}
      title={title}
      className="rounded-md px-1 font-semibold text-ink transition-colors hover:text-muted"
    >
      {children}
    </button>
  );
}

/**
 * One side of a swap: a label, the amount and the token. With `onChange` the amount is an input;
 * without it the field only shows a value (what you receive).
 */
export function TokenField({
  label,
  token,
  value,
  onChange,
  aside,
  muted = false,
}: {
  label: string;
  token: "AVAX" | "sAVAX";
  value: string;
  onChange?: (value: string) => void;
  aside?: ReactNode;
  muted?: boolean;
}) {
  const id = useId();
  const amount = "w-full min-w-0 bg-transparent text-[28px] font-semibold leading-9 tracking-tight tabular-nums outline-none";
  return (
    <div
      role={onChange ? undefined : "group"}
      aria-labelledby={onChange ? undefined : id}
      className="rounded-[14px] border border-line px-4 py-3 transition-colors focus-within:border-muted"
    >
      <div className="flex min-h-6 items-center justify-between gap-3 text-[13px] text-muted">
        {onChange ? <label htmlFor={id}>{label}</label> : <span id={id}>{label}</span>}
        {aside && <div className="flex items-center gap-2 tabular-nums">{aside}</div>}
      </div>
      <div className="mt-1 flex items-center gap-3">
        {onChange ? (
          <input
            id={id}
            inputMode="decimal"
            autoComplete="off"
            spellCheck={false}
            value={value}
            onChange={(e) => {
              // digits and one decimal point only, at most 18 decimals; any other keystroke is ignored
              const next = e.target.value.replace(/,/g, ".");
              if (/^\d*\.?\d{0,18}$/.test(next)) onChange(next);
            }}
            placeholder="0"
            className={`${amount} text-ink placeholder:text-faint`}
          />
        ) : (
          <p className={`${amount} truncate ${muted ? "text-faint" : "text-ink"}`}>{value}</p>
        )}
        <span className="flex shrink-0 items-center gap-2 text-[15px] font-semibold text-ink">
          {token === "AVAX" ? <AvaxIcon /> : <SavaxIcon />}
          {token}
        </span>
      </div>
    </div>
  );
}

/** Label and value rows: rate, limits, your position. */
export function Details({ rows }: { rows: [label: string, value: ReactNode][] }) {
  return (
    <dl className="flex flex-col gap-2 text-[13px]">
      {rows.map(([label, value]) => (
        <div key={label} className="flex items-baseline justify-between gap-4">
          <dt className="text-muted">{label}</dt>
          <dd className="text-right font-medium tabular-nums text-ink">{value}</dd>
        </div>
      ))}
    </dl>
  );
}

/** "Details" that opens the rows on a click. */
/** Shows where a several-transaction flow stands, above its button: "Step 2 of 3 · ✓ Get test sAVAX · Approve · Sell". */
export function StepLine({ steps, current }: { steps: string[]; current: number }) {
  return (
    <ol className="flex flex-wrap items-center gap-x-2 gap-y-1 text-[13px] leading-5 text-muted">
      <li className="font-medium text-ink">
        Step {current + 1} of {steps.length}
      </li>
      {steps.map((step, i) => (
        <li key={step} className={i < current ? "text-good" : i === current ? "text-ink" : undefined}>
          <span aria-hidden className="mr-2 text-faint">
            ·
          </span>
          {i < current && <span aria-label="done">✓ </span>}
          {step}
        </li>
      ))}
    </ol>
  );
}

export function DetailsFold({ rows }: { rows: [label: string, value: ReactNode][] }) {
  return (
    <details className="group">
      <summary className="inline-flex cursor-pointer list-none items-center gap-1 rounded-md text-[13px] font-medium text-muted transition-colors hover:text-ink [&::-webkit-details-marker]:hidden">
        Details
        <ChevronDownIcon size={14} className="transition-transform group-open:rotate-180" />
      </summary>
      <div className="mt-3">
        <Details rows={rows} />
      </div>
    </details>
  );
}

/** Two or more choices: the chosen one filled red, the others outlined. */
export function Segmented<T extends string>({
  label,
  options,
  value,
  onChange,
}: {
  label: string;
  options: { id: T; label: string }[];
  value: T;
  onChange: (value: T) => void;
}) {
  return (
    <div role="group" aria-label={label} className="flex gap-2">
      {options.map((option) => (
        <button
          key={option.id}
          type="button"
          aria-pressed={value === option.id}
          onClick={() => onChange(option.id)}
          className={`h-11 flex-1 rounded-xl border text-sm font-semibold transition-colors ${
            value === option.id
              ? "border-accent-strong bg-accent-strong text-white"
              : "border-line text-muted hover:border-faint hover:text-ink"
          }`}
        >
          {option.label}
        </button>
      ))}
    </div>
  );
}

export function Notice({ tone, children }: { tone: "info" | "warn"; children: ReactNode }) {
  return <p className={`text-[13px] leading-5 text-pretty ${tone === "warn" ? "text-warn" : "text-muted"}`}>{children}</p>;
}

/** The line under a button: wallet prompt, pending, success with a Snowtrace link, or a plain-language error. */
export function TxNote({ state }: { state: TxState }) {
  if (state.status === "idle") return null;
  if (state.status === "error") return <Notice tone="warn">{state.message}</Notice>;
  if (state.status === "wallet") return <Progress>Confirm “{state.step}” in your wallet…</Progress>;
  const link = (
    <a
      href={txUrl(state.hash)}
      target="_blank"
      rel="noreferrer"
      className="inline-flex items-center gap-0.5 font-medium whitespace-nowrap text-ink underline underline-offset-2"
    >
      View on Snowtrace
      <ExternalIcon />
    </a>
  );
  if (state.status === "pending") return <Progress>Waiting for Avalanche Fuji… {link}</Progress>;
  return (
    <p role="status" className="text-[13px] leading-5 text-pretty text-good">
      {state.note ?? `${state.step}: done.`} {link}
    </p>
  );
}

function Progress({ children }: { children: ReactNode }) {
  return (
    <p role="status" className="flex gap-2 text-[13px] leading-5 text-muted">
      <span className="mt-[3px] shrink-0">
        <Spinner />
      </span>
      <span>{children}</span>
    </p>
  );
}
