import { createConfig, fallback, http } from "wagmi";
import { injected } from "wagmi/connectors";
import { FUJI_RPC, FUJI_RPC_BACKUPS, MAINNET_RPC, MAINNET_RPC_BACKUPS, fuji, mainnet } from "./config";

// Browser wallets (Core, MetaMask, Rabby…) are found through EIP-6963; `injected()` is the fallback for
// wallets that only set window.ethereum. Mainnet is here only to read BENQI's live cooldown: every write
// passes chainId: fuji.id, so nothing is ever sent to mainnet.
export function makeWagmiConfig() {
  return createConfig({
    chains: [fuji, mainnet],
    connectors: [injected()],
    // Reads go to the first endpoint and move to the next one only when a request fails.
    transports: {
      [fuji.id]: fallback([FUJI_RPC, ...FUJI_RPC_BACKUPS].map((url) => http(url))),
      [mainnet.id]: fallback([MAINNET_RPC, ...MAINNET_RPC_BACKUPS].map((url) => http(url))),
    },
    ssr: true,
  });
}
