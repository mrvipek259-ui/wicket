# Wicket frontend

The web app for Wicket on Avalanche Fuji (chain ID 43113), live at https://wicket-rust.vercel.app. One page with two tabs:

- **Sell.** What you sell and what you receive, Wicket next to BENQI's queue (when the AVAX arrives, and the fee), and one sentence with the result. One button walks through the steps: get test sAVAX from the mock, approve the vault once, sell.
- **Earn.** The vault's AVAX, the share price, what is ready for sellers and what waits in BENQI's queue. Deposit wraps AVAX, approves once and deposits. Withdraw pays WAVAX; Unwrap turns it back into AVAX. The queue lists the vault's BENQI requests with a countdown and a Collect button anyone can press.

Next.js 16, React 19, wagmi 2, viem 2, Tailwind CSS 4.

## Run it

```bash
npm install
npm run dev
```

Open http://localhost:3000. No environment variables: the app reads Fuji through the public RPC `https://api.avax-test.network/ext/bc/C/rpc`, and reads real BENQI's cooldown from the public mainnet RPC (read-only, it never sends a mainnet transaction).

To sign, use a browser wallet such as Core or MetaMask on Avalanche Fuji. Test AVAX comes from the [Avalanche faucet](https://build.avax.network/console/primary-network/faucet).

## Checks

```bash
npm run lint
npm run build
```

## Deploy

The live site is deployed from this folder with the Vercel CLI (`npx vercel deploy --prod`). The Vercel project is not connected to the GitHub repository, so a push does not redeploy it.

## Contract addresses and ABIs

`src/lib/contracts.generated.ts` holds the Fuji addresses and the ABIs. Nothing is typed by hand: `npm run sync-contracts` writes the file from the Foundry build (`../contracts/out`) and the deploy broadcast (`../contracts/broadcast/Deploy.s.sol/43113/run-latest.json`). Run `forge build` in `../contracts` first, and run the script again after any redeploy.

## Layout

| Path | What it holds |
| --- | --- |
| `src/app/page.tsx` | The page: testnet notice, header, the two tabs, FAQ, footer links |
| `src/components/Tabs.tsx` | The Sell and Earn tabs |
| `src/components/DApp.tsx` | Renders each tab in the browser only; the testnet notice with live values |
| `src/components/SellCard.tsx` | Quote, amount fields and the sale |
| `src/components/EarnCard.tsx` | Vault state, deposit and withdraw, queue and Collect |
| `src/components/WalletButton.tsx` | Connect, switch to Fuji, disconnect |
| `src/components/ui.tsx`, `icons.tsx` | Shared parts (card, buttons, token field, details rows, transaction status) and inline SVG icons |
| `src/hooks/useVault.ts` | Vault, sAVAX and wallet reads, batched through multicall and refreshed every 5 seconds, plus BENQI's mainnet cooldown |
| `src/hooks/useTx.ts` | Tracks one transaction (wallet prompt, pending, done or error) and refreshes the reads after the receipt |
| `src/lib/format.ts` | Number formatting and plain-language messages for contract errors |

Every write is simulated before the wallet opens, so a transaction that would revert shows the contract's reason in plain words instead of failing on chain.
