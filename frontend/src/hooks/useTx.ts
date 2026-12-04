"use client";

import { useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import type { Hash, TransactionReceipt } from "viem";
import { useConfig } from "wagmi";
import { waitForTransactionReceipt } from "wagmi/actions";
import { fuji } from "@/lib/config";
import { explainError } from "@/lib/format";

export type TxState =
  | { status: "idle" }
  | { status: "wallet"; step: string }
  | { status: "pending"; step: string; hash: Hash }
  | { status: "done"; step: string; hash: Hash; note?: string }
  | { status: "error"; step: string; message: string };

/**
 * Runs one transaction: wallet confirmation, then the Fuji receipt, then a refresh of every on-chain read.
 * `send` should simulate first (so a revert is explained before the wallet opens) and return the hash.
 */
export function useTx() {
  const config = useConfig();
  const queryClient = useQueryClient();
  const [state, setState] = useState<TxState>({ status: "idle" });

  async function run(
    step: string,
    send: () => Promise<Hash>,
    describe?: (receipt: TransactionReceipt) => string | undefined,
  ) {
    setState({ status: "wallet", step });
    try {
      const hash = await send();
      setState({ status: "pending", step, hash });
      const receipt = await waitForTransactionReceipt(config, { hash, chainId: fuji.id });
      if (receipt.status !== "success") throw new Error("The transaction failed on Fuji.");
      setState({ status: "done", step, hash, note: describe?.(receipt) });
      await queryClient.invalidateQueries();
      return receipt;
    } catch (error) {
      setState({ status: "error", step, message: explainError(error) });
      return undefined;
    }
  }

  return {
    state,
    run,
    busy: state.status === "wallet" || state.status === "pending",
    reset: () => setState({ status: "idle" }),
  };
}
