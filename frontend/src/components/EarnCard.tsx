"use client";

import { useState, type ReactNode } from "react";
import { maxUint256, parseEventLogs } from "viem";
import { useAccount, useConfig, useSwitchChain } from "wagmi";
import { simulateContract, writeContract } from "wagmi/actions";
import { useTx } from "@/hooks/useTx";
import { useNow, useVault, vaultContract, wavaxContract } from "@/hooks/useVault";
import { FAUCET, ONE_SHARE, VAULT, fuji } from "@/lib/config";
import { exitVaultAbi } from "@/lib/contracts.generated";
import { countdown, duration, fmt, parseAmount, toInput } from "@/lib/format";
import { ConnectButton, WalletLine } from "./WalletButton";
import { Card, Details, FieldButton, Notice, PrimaryButton, SecondaryButton, Segmented, StepLine, TokenField, TxNote } from "./ui";

/** Seconds past maturity before the page calls a request ready, so block time and this clock agree. */
const READY_BUFFER = 3;

export function EarnCard() {
  const v = useVault();
  const now = useNow();
  const config = useConfig();
  const { address, chainId, isConnected } = useAccount();
  const { switchChain } = useSwitchChain();
  const collectTx = useTx();
  const tx = useTx();
  const [mode, setMode] = useState<"deposit" | "withdraw">("deposit");
  const [input, setInput] = useState("0.01");
  const onFuji = isConnected && chainId === fuji.id;

  const total = v.totalAssets;

  const queue = (v.requests ?? []).map((r, i) => {
    const left = Number(r.startedAt) + Number(v.queueSeconds ?? 0n) + READY_BUFFER - now;
    const funded = v.funded !== undefined && r.cumulativeEnd <= v.funded;
    const state: "waiting" | "ready" | "unfunded" = left > 0 ? "waiting" : funded ? "ready" : "unfunded";
    return { key: `${r.startedAt}-${r.cumulativeEnd}-${i}`, amount: r.avaxAmount, left, state };
  });
  const readyTotal = queue.filter((q) => q.state === "ready").reduce((sum, q) => sum + q.amount, 0n);

  const collect = () =>
    collectTx.run(
      "Collect",
      async () => {
        const { request } = await simulateContract(config, { ...vaultContract, functionName: "collect", account: address });
        return writeContract(config, request);
      },
      (receipt) => {
        const [collected] = parseEventLogs({ abi: exitVaultAbi, eventName: "Collected", logs: receipt.logs });
        if (!collected || collected.args.received === 0n) return "Nothing was ready to collect yet.";
        return `${fmt(collected.args.received)} AVAX returned from the queue to the vault.`;
      },
    );

  // Deposit: wrap AVAX into WAVAX, approve the vault once, deposit. Withdraw pays WAVAX; unwrap turns it into AVAX.
  const parsed = parseAmount(input);
  const amount = parsed ?? 0n;
  const wavaxBalance = v.wavaxBalance ?? 0n;
  const wrapAmount = amount > wavaxBalance ? amount - wavaxBalance : 0n;
  const needsApproval = (v.wavaxAllowance ?? 0n) < amount;
  const myValue = v.shares !== undefined && v.sharePrice !== undefined ? (v.shares * v.sharePrice) / ONE_SHARE : undefined;

  let problem: ReactNode;
  if (input.trim() !== "" && parsed === undefined) problem = "Enter a number, like 0.01.";
  else if (amount === 0n) problem = "Enter an amount.";
  else if (mode === "deposit" && v.nativeBalance !== undefined && wrapAmount > v.nativeBalance)
    problem = (
      <>
        You do not have that much test AVAX.{" "}
        <a href={FAUCET} target="_blank" rel="noreferrer" className="font-medium underline underline-offset-2">
          Get test AVAX from the faucet
        </a>
      </>
    );
  else if (mode === "withdraw" && v.maxWithdraw !== undefined && amount > v.maxWithdraw)
    problem =
      v.shares === 0n
        ? "You have no deposit in this vault yet."
        : myValue !== undefined && v.maxWithdraw < myValue
          ? `You can withdraw up to ${fmt(v.maxWithdraw)} AVAX now. The rest is in BENQI's queue until the next Collect.`
          : `You can withdraw up to ${fmt(v.maxWithdraw)} AVAX, what your deposit is worth.`;

  const send = (step: string, note: string, build: () => Promise<`0x${string}`>) => tx.run(step, build, () => note);

  const wrap = () =>
    send("Wrap AVAX", "Wrapped. Next: approve once.", async () => {
      const { request } = await simulateContract(config, { ...wavaxContract, functionName: "deposit", value: wrapAmount, account: address });
      return writeContract(config, request);
    });
  const approve = () =>
    send("Approve WAVAX", "Approved. Next: deposit.", async () => {
      const { request } = await simulateContract(config, {
        ...wavaxContract,
        functionName: "approve",
        args: [VAULT, maxUint256],
        account: address,
      });
      return writeContract(config, request);
    });
  const deposit = () =>
    tx.run(
      "Deposit",
      async () => {
        if (!address) throw new Error("Connect a wallet first.");
        const { request } = await simulateContract(config, {
          ...vaultContract,
          functionName: "deposit",
          args: [amount, address],
          account: address,
        });
        return writeContract(config, request);
      },
      (receipt) => {
        const [deposited] = parseEventLogs({ abi: exitVaultAbi, eventName: "Deposit", logs: receipt.logs });
        return deposited
          ? `Deposited ${fmt(deposited.args.assets)} AVAX. You received ${fmt(deposited.args.shares, 24)} wEXIT.`
          : undefined;
      },
    );
  const withdraw = () =>
    send("Withdraw", `You received ${fmt(amount)} WAVAX. Unwrap it below to get AVAX.`, async () => {
      if (!address) throw new Error("Connect a wallet first.");
      const { request } = await simulateContract(config, {
        ...vaultContract,
        functionName: "withdraw",
        args: [amount, address, address],
        account: address,
      });
      return writeContract(config, request);
    });
  const unwrap = () =>
    send("Unwrap WAVAX", `Unwrapped ${fmt(wavaxBalance)} WAVAX into AVAX.`, async () => {
      const { request } = await simulateContract(config, {
        ...wavaxContract,
        functionName: "withdraw",
        args: [wavaxBalance],
        account: address,
      });
      return writeContract(config, request);
    });

  let action: ReactNode;
  if (!isConnected || !address) action = <ConnectButton wide />;
  else if (chainId !== fuji.id)
    action = <PrimaryButton onClick={() => switchChain({ chainId: fuji.id })}>Switch to Avalanche Fuji</PrimaryButton>;
  else if (problem) action = <PrimaryButton disabled>{mode === "deposit" ? "Deposit" : "Withdraw"}</PrimaryButton>;
  else if (mode === "withdraw")
    action = (
      <PrimaryButton disabled={tx.busy} onClick={withdraw}>
        Withdraw {fmt(amount)} AVAX as WAVAX
      </PrimaryButton>
    );
  else if (wrapAmount > 0n)
    action = (
      <PrimaryButton disabled={tx.busy} onClick={wrap}>
        Wrap {fmt(wrapAmount)} AVAX into WAVAX first
      </PrimaryButton>
    );
  else if (needsApproval)
    action = (
      <PrimaryButton disabled={tx.busy} onClick={approve}>
        Approve WAVAX once
      </PrimaryButton>
    );
  else
    action = (
      <PrimaryButton disabled={tx.busy} onClick={deposit}>
        Deposit {fmt(amount)} AVAX
      </PrimaryButton>
    );

  return (
    <div className="flex flex-col gap-8">
      <dl className="grid grid-cols-2 border-y border-line">
        <Stat label="AVAX in the vault" value={fmt(total, 18, 4)} />
        <Stat label="1 wEXIT is worth" value={fmt(v.sharePrice, 18, 6)} className="border-l pl-4" />
        <Stat label="Ready for sellers" value={fmt(v.liquid, 18, 4)} className="border-t" />
        <Stat label="In BENQI's queue" value={fmt(v.queued, 18, 4)} className="border-t border-l pl-4" />
      </dl>

      <div className="flex flex-col gap-4">
        <Card>
          <Segmented
            label="Deposit or withdraw"
            options={[
              { id: "deposit", label: "Deposit" },
              { id: "withdraw", label: "Withdraw" },
            ]}
            value={mode}
            onChange={(m) => {
              setMode(m);
              tx.reset();
            }}
          />
          <TokenField
            label={mode === "deposit" ? "You deposit" : "You withdraw"}
            token="AVAX"
            value={input}
            onChange={(value) => {
              setInput(value);
              tx.reset();
            }}
            aside={
              mode === "deposit" ? (
                isConnected && <span>Balance {fmt(v.nativeBalance, 18, 4)}</span>
              ) : v.maxWithdraw ? (
                <FieldButton
                  // every decimal, so Max withdraws all of it and leaves no dust in the vault
                  onClick={() => setInput(toInput(v.maxWithdraw ?? 0n, 18))}
                  title="All you can withdraw now"
                >
                  Max
                </FieldButton>
              ) : null
            }
          />
          {isConnected && (
            <Details
              rows={[
                ["Your deposit", `${fmt(v.shares, 24, 4)} wEXIT = ${fmt(myValue, 18, 6)} AVAX`],
                ["Withdrawable now", `${fmt(v.maxWithdraw, 18, 6)} AVAX`],
              ]}
            />
          )}
          {problem && <Notice tone={amount === 0n ? "info" : "warn"}>{problem}</Notice>}
          <div className="flex flex-col gap-3">
            {onFuji && mode === "deposit" && !problem && (
              <StepLine steps={["Wrap AVAX", "Approve", "Deposit"]} current={wrapAmount > 0n ? 0 : needsApproval ? 1 : 2} />
            )}
            {action}
            {onFuji && mode === "withdraw" && wavaxBalance > 0n && (
              <SecondaryButton disabled={tx.busy} onClick={unwrap}>
                Unwrap {fmt(wavaxBalance)} WAVAX into AVAX
              </SecondaryButton>
            )}
            <TxNote state={tx.state} />
          </div>
        </Card>
        <WalletLine balance={v.nativeBalance} />
      </div>

      <section aria-labelledby="queue-title" className="flex flex-col gap-3">
        <div className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-0.5">
          <h2 id="queue-title" className="text-[15px] font-semibold text-ink">
            BENQI queue
          </h2>
          <p className="text-[13px] text-muted">
            {v.cooldown !== undefined ? duration(v.cooldown) : "…"} on BENQI ·{" "}
            {v.queueSeconds !== undefined ? duration(v.queueSeconds) : "…"} in this demo
          </p>
        </div>
        {queue.length === 0 ? (
          <p className="border-y border-line py-3 text-[13px] text-muted">Empty. Each sale adds a request here, with a countdown.</p>
        ) : (
          <ul className="divide-y divide-line border-y border-line">
            {queue.map((q) => (
              <li key={q.key} className="flex items-center justify-between gap-3 py-3 text-sm">
                <span className="shrink-0 font-medium whitespace-nowrap tabular-nums">{fmt(q.amount)} AVAX</span>
                {q.state === "waiting" && <span className="tabular-nums text-muted">ready in {countdown(q.left)}</span>}
                {q.state === "ready" && <span className="font-medium text-good">Ready to collect</span>}
                {q.state === "unfunded" && (
                  <span className="text-right font-medium text-warn">Matured, waiting for BENQI funding</span>
                )}
              </li>
            ))}
          </ul>
        )}
        {readyTotal > 0n &&
          (onFuji ? (
            <SecondaryButton disabled={collectTx.busy} onClick={collect}>
              Collect {fmt(readyTotal)} AVAX into the vault (anyone can)
            </SecondaryButton>
          ) : (
            <p className="text-[13px] text-muted">Connect a wallet on Fuji to press Collect. Anyone can.</p>
          ))}
        <TxNote state={collectTx.state} />
      </section>
    </div>
  );
}

/** One number in the strip above the form, split from the others by thin lines. */
function Stat({ label, value, className = "" }: { label: string; value: string; className?: string }) {
  return (
    <div className={`min-w-0 border-line py-3.5 pr-4 ${className}`}>
      <dt className="text-[13px] text-muted">{label}</dt>
      <dd className="mt-1 text-xl font-semibold tracking-tight tabular-nums text-ink">
        {value} <span className="text-[13px] font-medium tracking-normal text-muted">AVAX</span>
      </dd>
    </div>
  );
}
