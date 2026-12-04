import { avalanche, avalancheFuji } from "wagmi/chains";
import { FUJI_DEPLOYMENT } from "./contracts.generated";

export const fuji = avalancheFuji;
export const mainnet = avalanche;

export const FUJI_RPC = "https://api.avax-test.network/ext/bc/C/rpc";
export const MAINNET_RPC = "https://api.avax.network/ext/bc/C/rpc";
export const EXPLORER = "https://testnet.snowtrace.io";
export const FAUCET = "https://build.avax.network/console/primary-network/faucet";
export const REPO = "https://github.com/mrvipek259-ui/wicket";

// Addresses come from the deploy broadcast through scripts/sync-contracts.mjs (same source as README section 3.1).
export const VAULT = FUJI_DEPLOYMENT.exitVault;
export const SAVAX = FUJI_DEPLOYMENT.stakedAvax;
export const WAVAX = FUJI_DEPLOYMENT.wavax;

/** Real BENQI sAVAX on Avalanche C-Chain mainnet. Read-only: the page shows its live cooldown next to the mock. */
export const MAINNET_SAVAX = "0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE" as const;

/** A sale accepts at most this much less than the quote: 0.5%. */
export const SLIPPAGE_BPS = 50n;

/** One vault share (wEXIT has 24 decimals) and one sAVAX (18 decimals). */
export const ONE_SHARE = 10n ** 24n;
export const ONE = 10n ** 18n;

export const txUrl = (hash: string) => `${EXPLORER}/tx/${hash}`;
export const addressUrl = (address: string) => `${EXPLORER}/address/${address}`;
