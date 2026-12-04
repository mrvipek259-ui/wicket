"use client";

import { useId, type ReactNode } from "react";
import type { TxState } from "@/hooks/useTx";
import { txUrl } from "@/lib/config";
import { AvaxIcon, CheckIcon, ExternalIcon, SavaxIcon, Spinner } from "./icons";

export function Card({ children }: { children: ReactNode }) {
  return <div className="flex flex-col gap-4 rounded-2xl border border-line bg-surface p-4 sm:p-5">{children}</div>;
}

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
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className="min-h-12 w-full rounded-xl bg-accent-strong px-4 py-3 text-[15px] leading-6 font-semibold text-white transition-colors hover:bg-accent-hover disabled:cursor-not-allowed disabled:bg-line disabled:text-muted"
    >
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
      className="min-h-11 w-full rounded-xl border border-line bg-surface px-4 py-2.5 text-sm leading-5 font-semibold text-ink transition-colors hover:bg-field disabled:cursor-not-allowed disabled:text-muted"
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
      className="rounded-md px-1 font-semibold text-accent-strong transition-colors hover:text-accent-hover"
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
      className="rounded-xl bg-field px-4 py-3 focus-within:ring-2 focus-within:ring-accent-strong/30"
    >
      <div className="flex min-h-6 items-center justify-between gap-3 text-[13px] text-muted">
        {onChange ? <label htmlFor={id}>{label}</label> : <span id={id}>{label}</span>}
        {aside && <div className="flex items-center gap-1.5 tabular-nums">{aside}</div>}
      </div>
      <div className="mt-1 flex items-center gap-3">
        {onChange ? (
          <input
            id={id}
            inputMode="decimal"
            autoComplete="off"
            spellCheck={false}
            value={value}
            onChange={(e) => onChange(e.target.value.replace(",", "."))}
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

/** Label and value rows under a form: rate, fee, limits. */
export function Details({ rows }: { rows: [label: string, value: ReactNode][] }) {
  return (
    <dl className="flex flex-col gap-2 px-1 text-[13px]">
      {rows.map(([label, value]) => (
        <div key={label} className="flex items-baseline justify-between gap-4">
          <dt className="text-muted">{label}</dt>
          <dd className="text-right font-medium tabular-nums text-ink">{value}</dd>
        </div>
      ))}
    </dl>
  );
}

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
    <div role="group" aria-label={label} className="flex rounded-xl bg-field p-1">
      {options.map((option) => (
        <button
          key={option.id}
          type="button"
          aria-pressed={value === option.id}
          onClick={() => onChange(option.id)}
          className={`h-9 flex-1 rounded-lg text-sm font-medium transition-colors ${
            value === option.id ? "bg-surface text-ink shadow-[0_1px_2px_rgb(21_23_28/0.08)]" : "text-muted hover:text-ink"
          }`}
        >
          {option.label}
        </button>
      ))}
    </div>
  );
}

export function Notice({ tone, children }: { tone: "info" | "warn"; children: ReactNode }) {
  const style = tone === "warn" ? "bg-warn-tint text-warn" : "bg-field text-muted";
  return <p className={`rounded-xl px-3.5 py-2.5 text-[13px] leading-5 ${style}`}>{children}</p>;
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
      className="inline-flex items-center gap-0.5 font-medium whitespace-nowrap underline underline-offset-2"
    >
      View on Snowtrace
      <ExternalIcon />
    </a>
  );
  if (state.status === "pending") return <Progress>Waiting for Avalanche Fuji… {link}</Progress>;
  return (
    <p role="status" className="flex gap-2 rounded-xl bg-good-tint px-3.5 py-2.5 text-[13px] leading-5 text-good">
      <CheckIcon size={14} className="mt-[3px] shrink-0" />
      <span>
        {state.note ?? `${state.step}: done.`} {link}
      </span>
    </p>
  );
}

function Progress({ children }: { children: ReactNode }) {
  return (
    <p role="status" className="flex gap-2 rounded-xl bg-field px-3.5 py-2.5 text-[13px] leading-5 text-muted">
      <span className="mt-[3px] shrink-0">
        <Spinner />
      </span>
      <span>{children}</span>
    </p>
  );
}
