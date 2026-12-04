"use client";

import { useEffect, useState } from "react";
import { zeroAddress } from "viem";
import { useAccount, useBalance, useReadContract, useReadContracts } from "wagmi";
import { MAINNET_SAVAX, ONE, ONE_SHARE, SAVAX, VAULT, WAVAX, fuji, mainnet } from "@/lib/config";
import { exitVaultAbi, stakedAvaxAbi, wavaxAbi } from "@/lib/contracts.generated";

export const vaultContract = { address: VAULT, abi: exitVaultAbi, chainId: fuji.id } as const;
export const savaxContract = { address: SAVAX, abi: stakedAvaxAbi, chainId: fuji.id } as const;
export const wavaxContract = { address: WAVAX, abi: wavaxAbi, chainId: fuji.id } as const;

const REFRESH = 5_000;

/** Everything the page shows about the vault, the mock and the connected wallet, refreshed every 5 seconds. */
export function useVault() {
  const { address } = useAccount();
  const user = address ?? zeroAddress;

  const market = useReadContracts({
    contracts: [
      { ...vaultContract, functionName: "totalAssets" },
      { ...vaultContract, functionName: "liquidAssets" },
      { ...vaultContract, functionName: "queuedAssets" },
      { ...vaultContract, functionName: "maxSaleAvaxValue" },
      { ...vaultContract, functionName: "utilizationBps" },
      { ...vaultContract, functionName: "openRequests" },
      { ...vaultContract, functionName: "convertToAssets", args: [ONE_SHARE] },
      { ...vaultContract, functionName: "maxOpenRequests" },
      { ...vaultContract, functionName: "minSaleAvax" },
      { ...savaxContract, functionName: "cooldownPeriod" },
      { ...savaxContract, functionName: "SPEEDUP" },
      { ...savaxContract, functionName: "fundedWithdrawalAvax" },
      { ...savaxContract, functionName: "getPooledAvaxByShares", args: [ONE] },
    ],
    allowFailure: false,
    query: { refetchInterval: REFRESH },
  });

  const mine = useReadContracts({
    contracts: [
      { ...savaxContract, functionName: "balanceOf", args: [user] },
      { ...savaxContract, functionName: "allowance", args: [user, VAULT] },
      { ...vaultContract, functionName: "balanceOf", args: [user] },
      { ...vaultContract, functionName: "maxWithdraw", args: [user] },
      { ...wavaxContract, functionName: "balanceOf", args: [user] },
      { ...wavaxContract, functionName: "allowance", args: [user, VAULT] },
    ],
    allowFailure: false,
    query: { enabled: !!address, refetchInterval: REFRESH },
  });

  const native = useBalance({ address, chainId: fuji.id, query: { enabled: !!address, refetchInterval: REFRESH } });

  // Real BENQI on mainnet, read-only: shows that the 48 h on the page is today's live value.
  const benqiMainnet = useReadContract({
    address: MAINNET_SAVAX,
    abi: stakedAvaxAbi,
    functionName: "cooldownPeriod",
    chainId: mainnet.id,
    query: { staleTime: 60_000 },
  });

  const [
    totalAssets,
    liquid,
    queued,
    maxSaleAvax,
    utilizationBps,
    requests,
    sharePrice,
    maxOpenRequests,
    minSaleAvax,
    cooldown,
    speedup,
    funded,
    rate,
  ] = market.data ?? [];
  const [savaxBalance, savaxAllowance, shares, maxWithdraw, wavaxBalance, wavaxAllowance] = mine.data ?? [];

  return {
    loadError: market.error,
    totalAssets,
    liquid,
    queued,
    maxSaleAvax,
    utilizationBps,
    requests,
    sharePrice,
    maxOpenRequests,
    minSaleAvax,
    cooldown,
    speedup,
    funded,
    rate,
    /** Fuji queue length in seconds: BENQI's cooldown divided by the mock's speed-up. */
    queueSeconds: cooldown !== undefined && speedup ? cooldown / speedup : undefined,
    savaxBalance,
    savaxAllowance,
    shares,
    maxWithdraw,
    wavaxBalance,
    wavaxAllowance,
    nativeBalance: native.data?.value,
    benqiMainnetCooldown: benqiMainnet.data,
  };
}

/** Current time in seconds, ticking every second (for the queue countdowns). */
export function useNow() {
  const [now, setNow] = useState(() => Math.floor(Date.now() / 1000));
  useEffect(() => {
    const id = setInterval(() => setNow(Math.floor(Date.now() / 1000)), 1000);
    return () => clearInterval(id);
  }, []);
  return now;
}
