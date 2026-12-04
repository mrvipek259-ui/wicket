import { BaseError, ContractFunctionRevertedError, UserRejectedRequestError, formatUnits, parseUnits } from "viem";

/** Formats a token amount, rounding down, with at most `maxFraction` decimals. */
export function fmt(value: bigint | undefined, decimals = 18, maxFraction = 6): string {
  if (value === undefined) return "…";
  const [int, frac = ""] = formatUnits(value, decimals).split(".");
  const kept = frac.slice(0, maxFraction).replace(/0+$/, "");
  const text = kept ? `${BigInt(int).toLocaleString("en-US")}.${kept}` : BigInt(int).toLocaleString("en-US");
  if (value > 0n && text === "0") return `<0.${"0".repeat(maxFraction - 1)}1`;
  return text;
}

/** Parses what the user typed into 18-decimal units; undefined when it is not a valid amount. */
export function parseAmount(input: string): bigint | undefined {
  const clean = input.trim();
  if (!/^\d*\.?\d*$/.test(clean) || clean === "" || clean === ".") return undefined;
  const [, frac = ""] = clean.split(".");
  if (frac.length > 18) return undefined;
  try {
    return parseUnits(clean, 18);
  } catch {
    return undefined;
  }
}

/** For the amount input: the plain decimal string of a value (no thousands separators). */
export function toInput(value: bigint, maxFraction = 6): string {
  const [int, frac = ""] = formatUnits(value, 18).split(".");
  const kept = frac.slice(0, maxFraction).replace(/0+$/, "");
  return kept ? `${int}.${kept}` : int;
}

export function percent(bps: bigint | number, digits = 2): string {
  return `${(Number(bps) / 100).toFixed(digits)}%`;
}

/** 172800 -> "48 h", 180 -> "3 min". */
export function duration(seconds: bigint | number): string {
  const s = Number(seconds);
  if (s >= 3600 && s % 3600 === 0) return `${s / 3600} h`;
  if (s >= 60 && s % 60 === 0) return `${s / 60} min`;
  return `${s} s`;
}

/** 161 -> "2:41". */
export function countdown(seconds: number): string {
  const s = Math.max(0, Math.ceil(seconds));
  const m = Math.floor(s / 60);
  return `${m}:${String(s % 60).padStart(2, "0")}`;
}

export function shortAddress(address: string): string {
  return `${address.slice(0, 6)}…${address.slice(-4)}`;
}

const REVERT_MESSAGES: Record<string, string> = {
  ZeroShares: "Enter an amount above zero.",
  SaleBelowMinimum: "This sale is below the vault's minimum.",
  TooManyOpenRequests: "The vault already has the most sales it allows waiting in BENQI's queue. New sales open after the next Collect.",
  InsufficientLiquidity: "The vault does not hold enough AVAX for this sale right now.",
  SaleTooLarge: "One sale can use at most half of the vault's AVAX. Try a smaller amount.",
  UtilizationCapExceeded: "The vault keeps 20% of its assets ready for depositors. Try a smaller amount.",
  SlippageExceeded: "The price moved before your sale went through. Check the new quote and try again.",
  UnexpectedUnlockAmount: "BENQI fixed a different amount than quoted, so the sale was cancelled.",
  NativeTransferFailed: "Your wallet did not accept the AVAX payment.",
  ERC4626ExceededMaxWithdraw: "That is more than you can withdraw now. The rest is in BENQI's queue until the next Collect.",
  ERC4626ExceededMaxDeposit: "The vault cannot take this deposit.",
  ERC20InsufficientBalance: "Your balance is too low for this.",
  ERC20InsufficientAllowance: "Approve the token first.",
};

/** Turns a wallet or contract error into one plain sentence. */
export function explainError(error: unknown): string {
  if (error instanceof BaseError) {
    if (error.walk((e) => e instanceof UserRejectedRequestError)) return "You cancelled the request in your wallet.";
    const reverted = error.walk((e) => e instanceof ContractFunctionRevertedError);
    if (reverted instanceof ContractFunctionRevertedError) {
      const name = reverted.data?.errorName;
      if (name && REVERT_MESSAGES[name]) return REVERT_MESSAGES[name];
      if (reverted.reason) return `The contract refused: ${reverted.reason}`;
    }
    return error.shortMessage;
  }
  return error instanceof Error ? error.message : String(error);
}
