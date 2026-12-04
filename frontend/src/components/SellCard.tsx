"use client";

import { useState, type ReactNode } from "react";
import { maxUint256, parseEventLogs } from "viem";
import { useAccount, useConfig, useReadContract, useSwitchChain } from "wagmi";
import { simulateContract, writeContract } from "wagmi/actions";
import { useTx } from "@/hooks/useTx";
import { savaxContract, useVault, vaultContract } from "@/hooks/useVault";
import { FAUCET, ONE, SLIPPAGE_BPS, VAULT, fuji } from "@/lib/config";
import { exitVaultAbi } from "@/lib/contracts.generated";
import { duration, fmt, parseAmount, percent, toInput } from "@/lib/format";
import { ArrowDownIcon } from "./icons";
import { ConnectButton, WalletLine } from "./WalletButton";
import { Card, DetailsFold, FieldButton, Notice, PrimaryButton, StepLine, TokenField, TxNote } from "./ui";

export function SellCard() {
  const v = useVault();
  const config = useConfig();
  const { address, chainId, isConnected } = useAccount();
  const { switchChain } = useSwitchChain();
  const tx = useTx();
  const [input, setInput] = useState("0.01");

  const parsed = parseAmount(input);
  const shares = parsed ?? 0n;
  const quote = useReadContract({
    ...vaultContract,
    functionName: "quoteSell",
    args: [shares],
    query: { enabled: shares > 0n, refetchInterval: 5_000 },
  });
  const [avaxValue, fee, payout] = shares > 0n && quote.data ? quote.data : [];

  // The mock's rate (AVAX per sAVAX) is 0 only while no test sAVAX exists; the first mint is 1:1.
  const rate = v.rate ?? 0n;
  const maxShares = rate > 0n && v.maxSaleAvax !== undefined ? (v.maxSaleAvax * ONE) / rate : undefined;
  const balance = v.savaxBalance ?? 0n;
  const shortfall = shares > balance ? shares - balance : 0n;
  const mintValue = rate > 0n ? (shortfall * rate + ONE - 1n) / ONE : shortfall;
  const needsApproval = (v.savaxAllowance ?? 0n) < shares;
  const queueFull =
    v.requests !== undefined && v.maxOpenRequests !== undefined && BigInt(v.requests.length) >= v.maxOpenRequests;
  const feePercent =
    avaxValue && fee !== undefined ? (Number((fee * 10_000_000n) / avaxValue) / 100_000).toFixed(3) : undefined;

  let problem: ReactNode;
  if (input.trim() !== "" && parsed === undefined) problem = "Enter a number, like 0.01.";
  else if (shares === 0n) problem = "Enter how much sAVAX to sell.";
  else if (queueFull)
    problem = `The vault already has ${v.maxOpenRequests} sales waiting in BENQI's queue, its limit. New sales open after the next Collect.`;
  else if (v.maxSaleAvax === 0n)
    problem = "The vault has no AVAX free for a sale right now. It frees up when depositors add AVAX or the queue is collected.";
  else if (rate > 0n && avaxValue !== undefined && v.minSaleAvax !== undefined && avaxValue < v.minSaleAvax)
    problem = `The smallest sale is worth ${fmt(v.minSaleAvax)} AVAX.`;
  else if (maxShares !== undefined && shares > maxShares)
    problem = `Right now the vault can buy up to ${fmt(maxShares)} sAVAX in one sale.`;
  else if (isConnected && shortfall > 0n && v.nativeBalance !== undefined && v.nativeBalance < mintValue)
    problem = (
      <>
        You need {fmt(mintValue)} test AVAX to get this much test sAVAX.{" "}
        <a href={FAUCET} target="_blank" rel="noreferrer" className="font-medium underline underline-offset-2">
          Get test AVAX from the faucet
        </a>
      </>
    );

  const mint = () =>
    tx.run(
      "Get test sAVAX",
      async () => {
        const { request } = await simulateContract(config, {
          ...savaxContract,
          functionName: "submit",
          value: mintValue,
          account: address,
        });
        return writeContract(config, request);
      },
      () => "You have test sAVAX. Next: approve once.",
    );

  const approve = () =>
    tx.run(
      "Approve sAVAX",
      async () => {
        const { request } = await simulateContract(config, {
          ...savaxContract,
          functionName: "approve",
          args: [VAULT, maxUint256],
          account: address,
        });
        return writeContract(config, request);
      },
      () => "Approved. Next: sell.",
    );

  const sell = () => {
    if (payout === undefined) return;
    const minAvaxOut = (payout * (10_000n - SLIPPAGE_BPS)) / 10_000n;
    return tx.run(
      "Sell now",
      async () => {
        const { request } = await simulateContract(config, {
          ...vaultContract,
          functionName: "sellSAvax",
          args: [shares, minAvaxOut],
          account: address,
        });
        return writeContract(config, request);
      },
      (receipt) => {
        const [sold] = parseEventLogs({ abi: exitVaultAbi, eventName: "Sold", logs: receipt.logs });
        if (!sold) return undefined;
        return `Done: ${fmt(sold.args.payout)} AVAX is in your wallet. Nothing to wait for: the vault waits in BENQI's queue, and the ${fmt(sold.args.fee, 18, 8)} AVAX fee goes to depositors.`;
      },
    );
  };

  let action: ReactNode;
  if (!isConnected || !address) action = <ConnectButton wide />;
  else if (chainId !== fuji.id)
    action = <PrimaryButton onClick={() => switchChain({ chainId: fuji.id })}>Switch to Avalanche Fuji</PrimaryButton>;
  else if (problem) action = <PrimaryButton disabled>Sell now</PrimaryButton>;
  else if (shortfall > 0n)
    action = (
      <PrimaryButton disabled={tx.busy} onClick={mint}>
        Get {fmt(shortfall)} test sAVAX first
      </PrimaryButton>
    );
  else if (needsApproval)
    action = (
      <PrimaryButton disabled={tx.busy} onClick={approve}>
        Approve sAVAX once
      </PrimaryButton>
    );
  else
    action = (
      <PrimaryButton disabled={tx.busy || payout === undefined} onClick={sell}>
        Sell {fmt(shares)} sAVAX for {fmt(payout)} AVAX
      </PrimaryButton>
    );

  const receive = shares === 0n ? "0" : fmt(payout);
  const showSteps = isConnected && !!address && chainId === fuji.id && !problem;
  const sellStep = shortfall > 0n ? 0 : needsApproval ? 1 : 2;

  return (
    <div className="flex flex-col gap-4">
      <Card>
        <div className="relative flex flex-col gap-2">
          <TokenField
            label="You sell"
            token="sAVAX"
            value={input}
            onChange={(value) => {
              setInput(value);
              tx.reset();
            }}
            aside={
              <>
                {isConnected && <span>Balance {fmt(v.savaxBalance)}</span>}
                {maxShares ? (
                  <FieldButton onClick={() => setInput(toInput(maxShares))} title="The largest sale the vault can take now">
                    Max
                  </FieldButton>
                ) : null}
              </>
            }
          />
          <span className="absolute left-1/2 top-1/2 flex h-8 w-8 -translate-x-1/2 -translate-y-1/2 items-center justify-center rounded-[10px] border border-line bg-surface text-muted">
            <ArrowDownIcon />
          </span>
          <TokenField label="You receive" token="AVAX" value={receive} muted={shares === 0n || payout === undefined} />
        </div>

        <ul aria-label="Two ways to turn sAVAX into AVAX" className="flex flex-col gap-1.5 text-sm">
          <Route name="Wicket" wait="now" fee={`fee ${feePercent !== undefined ? `${feePercent}%` : "…"}`} chosen />
          <Route name="BENQI queue" wait={v.cooldown !== undefined ? `in ${duration(v.cooldown)}` : "…"} fee="no fee" />
        </ul>

        <div className="flex flex-col gap-2 border-t border-line pt-4">
          {v.rate === 0n && (
            <Notice tone="info">No test sAVAX exists on the mock yet, so there is no rate to quote. Your first test sAVAX mints 1:1.</Notice>
          )}
          {problem ? (
            <Notice tone={shares === 0n ? "info" : "warn"}>{problem}</Notice>
          ) : (
            <p className="text-[15px] leading-6 text-pretty text-ink">
              The sale pays you {fmt(payout)} AVAX in the same transaction; the {fmt(fee, 18, 8)} AVAX fee goes to depositors.
            </p>
          )}
          <DetailsFold
            rows={[
              ["BENQI rate", v.rate === undefined ? "…" : v.rate > 0n ? `1 sAVAX = ${fmt(v.rate, 18, 4)} AVAX` : "–"],
              ["Largest sale now", maxShares !== undefined ? `${fmt(maxShares)} sAVAX` : "…"],
              ["Slippage limit", percent(SLIPPAGE_BPS, 1)],
            ]}
          />
        </div>

        <div className="flex flex-col gap-3">
          {showSteps && <StepLine steps={["Get test sAVAX", "Approve", "Sell"]} current={sellStep} />}
          {action}
          <TxNote state={tx.state} />
          <p className="text-[13px] leading-5 text-pretty text-muted">
            If the payout falls more than {percent(SLIPPAGE_BPS, 1)} before your sale goes through, it is cancelled and your
            sAVAX stays in your wallet.
          </p>
        </div>
      </Card>
      <WalletLine balance={v.nativeBalance} />
    </div>
  );
}

/** One way to turn sAVAX into AVAX: through Wicket now, or through BENQI's queue later. */
function Route({ name, wait, fee, chosen = false }: { name: string; wait: string; fee: string; chosen?: boolean }) {
  return (
    <li
      className={`grid grid-cols-[minmax(0,1fr)_4.5rem_6.5rem] items-baseline gap-x-3 ${chosen ? "text-ink" : "text-muted"}`}
    >
      <span className={chosen ? "font-semibold" : undefined}>{name}</span>
      <span>{wait}</span>
      <span className="text-right">{fee}</span>
    </li>
  );
}
