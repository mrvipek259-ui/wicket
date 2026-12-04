import { createConfig, http } from "wagmi";
import { injected } from "wagmi/connectors";
import { FUJI_RPC, MAINNET_RPC, fuji, mainnet } from "./config";

// Browser wallets (Core, MetaMask, Rabby…) are found through EIP-6963; `injected()` is the fallback for
// wallets that only set window.ethereum. Mainnet is here only to read BENQI's live cooldown: every write
// passes chainId: fuji.id, so nothing is ever sent to mainnet.
export function makeWagmiConfig() {
  return createConfig({
    chains: [fuji, mainnet],
    connectors: [injected()],
    transports: {
      [fuji.id]: http(FUJI_RPC),
      [mainnet.id]: http(MAINNET_RPC),
    },
    ssr: true,
  });
}
