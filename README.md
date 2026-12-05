# Wicket

**Sell your staked AVAX (sAVAX) for AVAX right now, instead of waiting 48 hours in BENQI's unstaking queue. Depositors supply that AVAX, wait in the queue in your place, and earn the fee.**

> **What is sAVAX?** You stake AVAX with BENQI and get sAVAX, a token that earns staking rewards. To get AVAX back, BENQI makes you wait 48 hours. Wicket pays you that AVAX immediately for a small fee (from 0.066% of the sale).

<p align="center"><img src="docs/assets/sell.png" alt="Wicket Sell tab: 0.01 sAVAX in, 0.009993 AVAX out now at a 0.066% fee, versus BENQI's queue: 48 h, no fee" width="520"></p>

**Try it:** https://wicket-rust.vercel.app (Avalanche Fuji testnet; Core or MetaMask; steps in [section 7](#7-demo)). No wallet? Type an amount on the site and you still see the exact quote. · **Video (2:27):** https://youtu.be/r31VHUpI_IY

**What is real, what is a stand-in:**
- **Real, live on Avalanche Fuji** (a public test network): the vault ([`ExitVault`](https://testnet.snowtrace.io/address/0x96fcdd8936ef8b54654f060b2d7d1f45116600c5), source verified), the fee and the depositors' shares.
- **Stand-in for BENQI:** BENQI is not deployed on Fuji, so a clearly labelled contract ([`MockStakedAvax`](https://testnet.snowtrace.io/address/0xea0610d499baddbbe37041dff8b2f54cb2365271)) plays sAVAX and its queue. The 48-hour wait is shortened to 3 minutes so the demo fits in one sitting.
- **Tested against the real BENQI:** the same vault code is tested against the real BENQI contract on a local copy of Avalanche mainnet ("mainnet-fork" tests). Nothing is deployed on mainnet, and there is no admin key.

**Check it yourself:** [the sale in the demo video](https://testnet.snowtrace.io/tx/0xb7d4acdfb55810bf72af02d7cabb4ea4a13b92e04197becd48fcde0000167170) (0.01 sAVAX in, 0.0099934 AVAX out, same transaction), [the Collect after it](https://testnet.snowtrace.io/tx/0x374cdcba0379188d12d34f9a4b8087764dcb213ca82dd71d159c58f382cb0cf1) (1 `wEXIT` from 1.000098 to 1.000131 AVAX) and `forge test` in `contracts/` (section 11).

---

## 1. At a glance

<!-- The jury reads this table first. Every row is required unless it says optional. Use full URLs. -->

| | |
|---|---|
| **Event** | DeFi Hackathon · 4Vision × Team1 Türkiye · 2–5 Dec 2026 · Arkhaus İstanbul |
| **Challenge / track** | Lending & Yield (depositors earn the exit fee on the AVAX they supply) |
| **Short description** | sAVAX is BENQI's liquid staking token on Avalanche. Turning it back into AVAX means waiting 48 hours in BENQI's unstaking queue, or selling on a DEX, where a large sale moves the price. Wicket is a vault that buys sAVAX at BENQI's own rate minus a small fee, pays AVAX in the same transaction and waits in BENQI's queue itself; depositors supply the AVAX and earn the fee. The fee is 0.066% for the 48-hour wait, plus a premium under 0.16% that rises as more of the vault's AVAX is waiting in the queue. |
| **Repository** | https://github.com/mrvipek259-ui/wicket |
| **Live demo** | https://wicket-rust.vercel.app |
| **Demo video** | https://youtu.be/r31VHUpI_IY (2 min 27 s) |
| **Pitch deck** | N/A |
| **Network** | Avalanche Fuji (43113) |
| **L1 bonus claimed** | No. The event gives a bonus to teams that run their own Avalanche L1; Wicket runs on C-Chain, where sAVAX and BENQI live. |
| **Tech stack** | Solidity, Foundry, OpenZeppelin ERC-4626 (standard vault), Next.js, wagmi, viem, Tailwind CSS, Vercel |
| **Team** | [Marwa İpek](#14-team), solo builder |
| **Status** | Working end to end on Fuji. BENQI's sAVAX is a declared mock there, because BENQI is not on Fuji ([section 13](#13-what-works-what-does-not)) |

## 2. Event partner technologies

<!--
Avalanche is the partner of this event, and Avalanche Integration is 20% of
the score. Describe the feature that relies on it, not just "we deployed on
Avalanche". A project that would work the same on any EVM chain scores in the
middle; that is fine if it is true. DT Cloud and Boundless support the event;
list them if you used them.
-->

**Partner(s) of this event:** Avalanche (main). DT Cloud and Boundless (supporters).

**Did you use the partner's products?** Yes: Avalanche C-Chain (Fuji for the contracts, mainnet read-only for BENQI) and the Core wallet. DT Cloud and Boundless: no, because Wicket has no backend and no AI component.

**What Avalanche does in this product:** Wicket is built around an Avalanche-native asset. sAVAX is BENQI's liquid staking token: you stake AVAX through BENQI and receive sAVAX, whose value in AVAX grows with staking rewards. About 23.56 million AVAX are staked through it (`totalPooledAvax()` on [BENQI's sAVAX contract](https://snowtrace.io/address/0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE), read on 4 Dec 2026). The vault is written against that contract: it prices sAVAX with BENQI's `getPooledAvaxByShares` and `cooldownPeriod`, queues it with `requestUnlock` and collects the AVAX with `redeem`. The mainnet-fork tests make these calls on BENQI's real contract; on Fuji the vault makes them on the declared mock. Sellers are paid in native AVAX.

**What you would lose on another EVM chain:** the product itself. sAVAX lives on Avalanche C-Chain, and BENQI's unstaking queue exists only there, so on another chain there is no queue for the vault to wait in. The pattern (buy a liquid staking token at its issuer's rate, then wait in the issuer's queue) could be rebuilt for another chain's token, but that would be a different integration.

| Partner | Product | What it does in your project | How central is it? |
|---|---|---|---|
| Avalanche | C-Chain (Fuji testnet) | Hosts `ExitVault` and the mock; every sale, deposit and collect is a Fuji transaction | Core |
| Avalanche (ecosystem) | BENQI liquid staking (sAVAX) on C-Chain | The asset Wicket buys and the queue it waits in. Mocked on Fuji; real in the mainnet-fork tests (`test_sellQueueCollect_onRealBenqi`, and BENQI pausing sAVAX or lengthening its cooldown); the frontend reads BENQI's live `cooldownPeriod()` from mainnet, read-only | Core |
| Avalanche | Core wallet | The wallet the frontend was tested with on Fuji: a full sale, Collect, a deposit and a withdrawal | Supporting |

**Bonus tasks attempted:** None.

## 3. Onchain deployments

<!--
Every contract the product uses and every transaction the demo shows, also
listed in hackathon.json. scripts/check-submission.mjs checks each address for
code, each deploy transaction for its date, each demo transaction for success,
and the explorer for verified source. If your project deploys nothing, write
"N/A" and one line on why (expect a low Avalanche Integration score).
-->

### 3.1 Contracts

| Network | Contract / purpose | Address | Explorer link | Verified source |
|---|---|---|---|---|
| Avalanche Fuji (43113) | `ExitVault`: the Wicket vault. ERC-4626, asset WAVAX, share `wEXIT` (24 decimals). Buys sAVAX at BENQI's rate minus a fee, pays native AVAX in the same transaction, queues the sAVAX in BENQI's unstaking queue (on Fuji, the declared mock below) and collects the AVAX after the cooldown. | `0x96fcdd8936ef8b54654f060b2d7d1f45116600c5` | [Snowtrace](https://testnet.snowtrace.io/address/0x96fcdd8936ef8b54654f060b2d7d1f45116600c5) | Yes |
| Avalanche Fuji (43113) | `MockStakedAvax`: **declared mock** of BENQI's sAVAX, because BENQI is not deployed on Fuji. Implements the part of BENQI's interface that the vault uses, with the same revert strings and withdrawal funding formula; 1:1 rate, no rewards; the 48-hour queue matures in 180 seconds (x960). | `0xea0610d499baddbbe37041dff8b2f54cb2365271` | [Snowtrace](https://testnet.snowtrace.io/address/0xea0610d499baddbbe37041dff8b2f54cb2365271) | Yes |

- **Deploy transactions:** [`ExitVault`](https://testnet.snowtrace.io/tx/0x5bd276e370cd7fa0777aa9e8af6ec0fd820e2aae934cc78dcbf5046f94fa263a) and [`MockStakedAvax`](https://testnet.snowtrace.io/tx/0xcc35675c3eccf5f2ca97dc740de032947a5014a60e581c514f0f53310460ab29), both in Fuji block 62084970 on 4 Dec 2026.
- **Not deployed by us:** the vault's asset is the existing Fuji WAVAX, [`0xd00ae08403B9bbb9124bB305C09058E32C39A48c`](https://testnet.snowtrace.io/address/0xd00ae08403B9bbb9124bB305C09058E32C39A48c). On mainnet the vault would use the real BENQI sAVAX, [`0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE`](https://snowtrace.io/address/0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE); a mainnet-fork test runs the full flow against it. Nothing is deployed on mainnet.
- **Vault parameters** (set in the constructor; no owner, no admin, no setters, no upgrade):

  | Parameter | Value | Meaning |
  |---|---|---|
  | `feeAprBps` | 1200 | 12% a year for BENQI's 48-hour cooldown: about 0.066% of each sale |
  | `utilPremiumBps` | 20 | plus 0.20% × utilization before the sale; a sale needs utilization under 80%, so this part stays under 0.16% |
  | `maxSaleBps` | 5000 | one sale pays out at most 50% of the vault's liquid AVAX |
  | `maxUtilizationBps` | 8000 | a sale cannot push queued AVAX above 80% of assets, so at least 20% stays liquid after every sale |
  | `maxOpenRequests` | 30 | at most 30 open BENQI unlock requests |
  | `minSaleAvax` | 0.001 AVAX | smallest sale |

### 3.2 Transactions the demo shows

| What happens | Network | Explorer link |
|---|---|---|
| A depositor seeds the vault: deposits 0.2 WAVAX and receives `wEXIT` shares | Avalanche Fuji | [tx 0x7da9…5949](https://testnet.snowtrace.io/tx/0x7da9fb68e7402e99e5b49156dddb94b78668ff860244338224218ccbc6845949) |
| A holder gets test sAVAX from the mock: 0.021 AVAX in, 0.021 sAVAX out at the mock's 1:1 rate | Avalanche Fuji | [tx 0x2aa3…0cc6](https://testnet.snowtrace.io/tx/0x2aa347474680b92bf0671370b06647aab1e1135f682ad05c938fec4d446e0cc6) |
| The holder sells 0.02 sAVAX and receives 0.0199868 AVAX in the same transaction. The 0.00001315 AVAX fee stays in the vault, and the vault queues the 0.02 sAVAX in the mock's unstaking queue | Avalanche Fuji | [tx 0x6f81…73df](https://testnet.snowtrace.io/tx/0x6f81c515f86c5c9f66e95a4c16af6e25f539d89c98af75051c0706674b0273df) |
| After the 180-second wait (this call came 228 s after the sale), `collect()` brings the 0.02 AVAX back into the vault. Anyone can call it. 1 `wEXIT` is now worth 1.0000657 AVAX | Avalanche Fuji | [tx 0x34e8…c8a0](https://testnet.snowtrace.io/tx/0x34e8610923e6f8815382ffcef361227b63f3e050fe92b215c2d52d168bf3c8a0) |
| From the live site with the Core wallet, a depositor wraps 0.01 AVAX into WAVAX, approves the vault once, then deposits it and receives 0.009999 `wEXIT` | Avalanche Fuji | [tx 0x173c…f090](https://testnet.snowtrace.io/tx/0x173ca824ec79157b705b1b66925f3d49361a810cf450270d1f39331e1ffef090) |
| The same depositor withdraws 0.009999 AVAX, paid in WAVAX, and unwraps it into AVAX in the next transaction | Avalanche Fuji | [tx 0x2fc3…f54f](https://testnet.snowtrace.io/tx/0x2fc30fcaccfaaac4a15d88000d13342e9682f542d7715fcdfbb8c7f15ce7f54f) |
| In the demo video, from the live site with a new Core account: the holder sells 0.01 sAVAX and receives 0.0099934 AVAX in the same transaction. The 0.000006575 AVAX fee stays in the vault, and the vault queues the 0.01 sAVAX in the mock's unstaking queue | Avalanche Fuji | [tx 0xb7d4…7170](https://testnet.snowtrace.io/tx/0xb7d4acdfb55810bf72af02d7cabb4ea4a13b92e04197becd48fcde0000167170) |
| In the demo video, after the countdown, `collect()` brings the 0.01 AVAX back into the vault. 1 `wEXIT` is worth 1.000131 AVAX, up from 1.000098 before the sale | Avalanche Fuji | [tx 0x374c…0cf1](https://testnet.snowtrace.io/tx/0x374cdcba0379188d12d34f9a4b8087764dcb213ca82dd71d159c58f382cb0cf1) |

### 3.3 Own Avalanche L1

N/A: we run on C-Chain (Fuji).

## 4. Built at the event

<!--
The project starts at kickoff (2 Dec 2026, 19:00 Istanbul). Code written
before kickoff and existing projects are not accepted; the oldest project
commit and every deployment must be after kickoff, and the judge tool checks.
An idea you had earlier is fine. Open-source libraries, frameworks and
starter kits are fine; list them. AI use is unlimited; say how you used it.
-->

- **First commit of the project:** 4 Dec 2026, 13:26 TRT (UTC+3), [`b6f8ad5`](https://github.com/mrvipek259-ui/wicket/commit/b6f8ad5cbeb840422c31efb5c2b7318ab72d8665). The three commits before it (30 Nov 2026) are the event template's. Both contracts were deployed on 4 Dec 2026 (section 3.1). Before the repository went public, the author e-mail of our commits was changed to GitHub's noreply address; dates, messages and code are unchanged, so the Foundry broadcast files still name the earlier commit hashes.
- **Open-source libraries / starter kits:** [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts) v5.7.0 (`ERC4626`, `ERC20`, `SafeERC20`, `Math`, `ReentrancyGuard`), [forge-std](https://github.com/foundry-rs/forge-std), `create-next-app` (Next.js 16 with Tailwind CSS), [wagmi](https://wagmi.sh), [viem](https://viem.sh) and TanStack Query. BENQI's interface (`IStakedAvax`) was written from BENQI's verified source; no BENQI code was copied.
- **How you used AI:** Claude Code wrote the contracts, the Foundry tests, the deploy script, the frontend and this README, and read BENQI's verified source and mainnet state with read-only calls. Every deployment, onchain transaction and push needed the builder's explicit approval.

---

## 5. Problem

An sAVAX holder who needs AVAX today, to repay a loan, unwind a leveraged position or take another trade, has two ways out:

1. **Wait in BENQI's unstaking queue.** `requestUnlock` burns the sAVAX and fixes the AVAX amount, which can be claimed after `cooldownPeriod()`, 172,800 seconds (48 hours) on 4 Dec 2026, and only once BENQI has funded the request. No staking rewards accrue while waiting. On 4 Dec 2026, requests for 170,924 AVAX were open in this queue (`outstandingWithdrawalAvax()` on [BENQI's sAVAX contract](https://snowtrace.io/address/0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE)). BENQI cut this wait from 15 days to 48 hours on 24 Nov 2026, and in the 11 days since, holders asked to unstake 546,769 AVAX, about 50,000 AVAX a day (readings in section 15).
2. **Sell on a DEX.** The sAVAX/WAVAX pools usually trade close to BENQI's rate, but size moves the price. Chaos Labs found the market rate generally within 0.2% of BENQI's over six months, with gaps of up to 0.5% that it traced to a few large trades; for example, a single 14.79K sAVAX sale, when the pool held $7M, temporarily pushed the market rate away from BENQI's ([Chaos Labs on the Aave governance forum, September 2025](https://governance.aave.com/t/arfc-savax-ltv-lt-adjustment/23080), in a proposal on sAVAX's collateral settings on Aave).

So a small holder is served well enough, while a large holder has to choose between two days of waiting and a price that depends on the pool. Solana has the same problem and an answer for it: Sanctum pays out instantly from a reserve, typically for about 0.1%, instead of the 2–3 day unstaking wait ([Sanctum's guide, 14 Jan 2026](https://sanctum.so/blog/how-to-unstake-solana-lsts-instant-vs-delayed-guide)).

## 6. Solution

Wicket is an ERC-4626 vault (the standard for tokenized vaults: deposit an asset, receive shares) that takes on BENQI's wait for the seller.

1. **The seller** opens the Sell tab and enters an amount of sAVAX. The page shows what Wicket pays now next to what BENQI's queue pays in 48 hours, and one button walks through the steps: approve the vault once, then sell.
2. **The vault** (`sellSAvax`) values the sAVAX at BENQI's own rate and queues it in BENQI with `requestUnlock`; BENQI fixes the AVAX amount at that moment. The vault keeps the fee and, as the last step of the same transaction, pays the rest in native AVAX.
3. **When the 48 hours are over,** anyone can call `collect()` (the Collect button on the Earn tab). BENQI pays the AVAX into the vault, which wraps it back into WAVAX.
4. **Depositors** put in AVAX (the app wraps it into WAVAX), receive `wEXIT` shares and earn every fee. They can withdraw the liquid part at any time; at least 20% of the vault stays liquid after every sale.

**What makes it different:**
- **The price does not come from a market.** Wicket pays BENQI's rate minus a fee set by the wait and by how much of the vault is already in the queue, not by the size of the sale. The seller sees the payout before signing, and the app sends the quote minus 0.5% as the minimum (`minAvaxOut`): if the payout falls further before the sale is mined, the sale reverts.
- **The vault never sells sAVAX.** It waits in BENQI's queue and receives BENQI's full amount, so depositors take no market risk on sAVAX; their risk is BENQI paying late or not at all (section 8.1). There is no owner, no admin and no upgrade: every parameter is fixed in the constructor (section 3.1).

**Business model:** sellers pay the fee and depositors earn it. The fee is 12% a year for BENQI's 48-hour cooldown, which is 0.066% of a sale, plus 0.20% × the share of the vault already in the queue (under 0.16%, because a sale cannot push that share above 80%). Example with an empty queue: sAVAX worth 100 AVAX at BENQI's rate pays 99.934 AVAX now, instead of 100 AVAX after 48 hours in BENQI's queue, and 0.066 AVAX goes to depositors. AVAX waiting in the queue therefore earns about 12% a year plus the premium; idle AVAX earns nothing, so the depositors' return depends on how much sAVAX is sold. Today the whole fee goes to depositors. Planned, not implemented: 10% of each fee to the protocol.

## 7. Demo

<!-- Screenshots or GIFs of the real product. Put the files in docs/assets/. -->

Screenshots of the live site, 4 Dec 2026.

**Sell:** what you sell and what you receive, Wicket next to BENQI's queue, and one button that walks through the steps. Taken with a read-only test wallet connected.

![Sell tab: 0.01 sAVAX in, 0.009993 AVAX out; Wicket pays now at a 0.066% fee, BENQI's queue pays in 48 h with no fee; step 1 of 3](docs/assets/sell.png)

**Earn:** the vault's AVAX, what one share is worth, what is ready for sellers and what waits in BENQI's queue; deposit and withdraw; the queue with a countdown and a Collect button anyone can press.

![Earn tab: 0.2 AVAX in the vault, 1 wEXIT worth 1.000098 AVAX, 0.2 AVAX ready for sellers, 0 AVAX in BENQI's queue](docs/assets/earn.png)

**How to try it** (the sale takes about two minutes):

1. Open https://wicket-rust.vercel.app and connect Core or MetaMask on Avalanche Fuji. 0.02 test AVAX is enough; get it from the [Avalanche faucet](https://build.avax.network/console/primary-network/faucet), which needs a free Builder Hub login.
2. On **Sell**, keep 0.01 sAVAX and press the red button once per step: get test sAVAX (the mock mints it 1:1 for test AVAX), approve the vault once, sell. The sale pays the AVAX into your wallet in the same transaction.
3. On **Earn**, the vault's BENQI queue now lists your sale with a countdown: 3 minutes here, 48 hours on BENQI. The vault waits, not you. When the countdown ends, anyone can press **Collect** and the AVAX goes back into the vault.
4. To take the other side, deposit AVAX on **Earn**: wrap, approve once, deposit. Each sale's fee raises what 1 wEXIT is worth.

No private keys or special accounts are needed: any browser wallet on Fuji works.

## 8. Architecture

<!--
Edit the diagram below (GitHub renders Mermaid). Show the real components
and the real data flow: frontend, wallet, contracts, oracles, backend or
indexer, AI model calls, other protocols.
-->

```mermaid
flowchart LR
    Seller(["sAVAX holder"]) --> App["Wicket app: Next.js on Vercel"]
    Depositor(["Depositor"]) --> App
    App --> Wallet["Browser wallet: Core or MetaMask"]
    Wallet -->|"sell, deposit, withdraw, collect"| Vault[("ExitVault, ERC-4626, Fuji")]
    Vault -->|"wrap and unwrap"| WAVAX[("WAVAX, Fuji")]
    Vault -->|"rate, requestUnlock, redeem"| Mock[("MockStakedAvax, declared mock, Fuji")]
    App -.->|"reads every 5 s, public RPC"| Vault
    App -.->|"reads cooldownPeriod, read-only"| Benqi[("BENQI sAVAX, C-Chain mainnet")]
    Fork["Mainnet-fork test"] -.->|"same vault code"| Benqi
```

**Components**

| Component | Responsibility | Tech |
|---|---|---|
| `ExitVault` | ERC-4626 vault: quotes and buys sAVAX, pays native AVAX, queues the sAVAX in BENQI, `collect()`, deposits and withdrawals of liquid assets | Solidity 0.8.28, OpenZeppelin `ERC4626` and `ReentrancyGuard` |
| `MockStakedAvax` (Fuji only) | Declared mock of BENQI's sAVAX: `submit`, `requestUnlock`, both `redeem`s and the views the vault uses; 1:1 rate, the 48-hour queue in 180 seconds | Solidity |
| BENQI sAVAX (C-Chain mainnet) | The real asset and queue: used by the mainnet-fork test, and read by the app for the live cooldown | BENQI's `StakedAvax` behind a proxy |
| WAVAX (Fuji) | The vault's ERC-4626 asset; the vault unwraps it to pay sellers and wraps the AVAX it collects | Existing Fuji WAVAX |
| Wicket app | Sell and Earn tabs; reads the contracts every 5 seconds and simulates every write before the wallet opens | Next.js 16, wagmi, viem, Tailwind CSS, on Vercel |
| `Deploy.s.sol` | Deploys the mock, then the vault with WAVAX and the mock's address | Foundry script |

**Key flows:** a sale, `sellSAvax(shares, minAvaxOut)`. The vault asks BENQI what the shares are worth (`getPooledAvaxByShares`) and computes the fee from the live `cooldownPeriod()` and the vault's utilization. It checks the smallest sale, the 30 open requests, the payout against liquid AVAX (at most 50% of it in one sale), utilization of at most 80% after the sale, and `minAvaxOut`. Then it pulls the sAVAX, calls BENQI's `requestUnlock`, checks that BENQI fixed exactly the quoted AVAX amount, unwraps the WAVAX it needs, and sends native AVAX to the seller as the last call. Later, `collect()` calls BENQI's argument-less `redeem()`, which pays every matured and funded request, and wraps the AVAX into WAVAX.

**Design decisions:**
- **BENQI's rate, not a market price.** The vault pays what BENQI itself will pay after the queue, minus the fee. There is no oracle to manipulate, and depositors never sell sAVAX at a discount.
- **The fee is booked at the sale.** `totalAssets()` counts queued requests at the AVAX amount BENQI fixed, so the share price rises by the fee when the sale happens, not when the AVAX arrives. The caps limit the front-running this allows (section 8.1).
- **No admin, one code path for Fuji and mainnet.** Every parameter is `immutable` and nothing is upgradeable. The vault calls only BENQI's argument-less `redeem()`, because BENQI's request indexes shift when a request is paid. Only the constructor addresses change between Fuji and mainnet (WAVAX and sAVAX): the mock implements the part of BENQI's interface that the vault uses.

### 8.1 Security and risks

<!--
Technical Execution & Security is 25% of the score. For each risk: does it
apply, how is it handled, which test covers it. "N/A" plus a reason is a
valid answer; an empty row is not.
-->

| Risk | Applies? | How it is handled | Test |
|---|---|---|---|
| Reentrancy | Yes: the vault sends native AVAX to sellers and receives AVAX from WAVAX and BENQI | Every function that moves funds (`sellSAvax`, `collect`, `deposit`, `mint`, `withdraw`, `redeem`) is `nonReentrant`. Checks run first and the payout to the seller is the last call. `receive()` only checks the sender: it accepts AVAX from WAVAX and BENQI and nothing else | `test_reentrancy_*FromPayout_fails` (a seller contract re-enters sell, deposit, mint, withdraw, redeem and collect from its payout), `test_receive_rejectsOtherSenders` |
| Oracle manipulation / stale prices | Partly: the only price input is BENQI's sAVAX rate | No market price and no oracle. sAVAX is valued at BENQI's own rate (`getPooledAvaxByShares`), which is what BENQI pays after the queue. BENQI fixes that amount at `requestUnlock`; the vault reverts if it differs from the quote | `test_sell_revertsIfBenqiFixesADifferentAmount`; `test_sellQueueCollect_onRealBenqi` (mainnet fork) |
| Liquidation / insolvency / bad debt | No liquidation: nothing is borrowed. Solvency: payouts come only from liquid assets. What remains is BENQI not paying the queued AVAX (see "What if" below) | Payout ≤ liquid assets; one sale ≤ 50% of liquid; utilization ≤ 80% after a sale | `test_sell_revertsWithoutLiquidity`, `test_avaxUsdDrop40Percent_shareValueInAvaxUnchanged_vaultSolvent`, `invariant_everyWeiIsAccountedFor` |
| Access control (admin, upgrade, pause) | No admin | No owner, no setters, no pause, no proxy; every parameter is `immutable`. `collect()` is open to anyone and always pays the vault | `test_constructor_setsParameters`, `test_collect_byStranger_paysTheVault` |
| Decimals and rounding | Yes | WAVAX and sAVAX have 18 decimals, vault shares 24 (`_decimalsOffset` 6). The fee is computed with `Math.mulDiv` and rounded up once; ERC-4626 conversions round in the vault's favor | `testFuzz_quoteSell_feeMathRoundingAndMonotonic`, `testFuzz_roundTrips_neverProfit`, `invariant_sharePriceNeverFalls` |
| Front-running / MEV | Seller: yes. Depositor: accepted risk | The app sends `minAvaxOut` = the quote minus 0.5%; the sale reverts if the payout falls below it, for example because the rate or utilization moved. A depositor could deposit just before a large sale and withdraw right after, taking part of that sale's fee without the wait. The gain is less than that one fee, which is about 0.066% to 0.23% of a sale, and one sale pays out at most 50% of liquid AVAX | `test_sell_revertsOnSlippage` |
| First-depositor / share inflation (vaults) | Yes | Virtual shares and assets (`_decimalsOffset` 6); the Fuji vault was also seeded with 0.2 WAVAX | `test_firstDepositorDonationAttack_doesNotProfit`, `testFuzz_donationAttack_neverProfits` |

**What if…** BENQI, the market or other users behave badly:

| What if… | What happens | Test |
|---|---|---|
| BENQI has not funded a matured request yet | `collect()` does not revert: BENQI's `redeem()` skips the request and pays nothing. The request stays open and a later `collect()` pays it | `test_collect_maturedButUnfunded_paysNothing_thenFundingArrives`; on real BENQI: `test_sellQueueCollect_onRealBenqi` (mainnet fork) |
| BENQI lengthens the cooldown | Past sales keep the fee they were priced with (the live `cooldownPeriod()` at sale time); the next sale is priced with the new value. Open requests mature later, so depositors wait longer: this time risk is theirs | `test_benqiCooldownChange_openRequestMaturesLater_nextSalePricedWithNewValue_onRealBenqi` (mainnet fork: BENQI's admin sets 72 hours), `test_cooldownChangedAfterSale_feeUsedSaleTimeValue_maturityFollowsNewValue`, `test_cooldownChange_appliesToOpenRequests` (mock) |
| BENQI pauses sAVAX | A sale reverts as a whole (BENQI reverts with `Pausable: paused`, as the fork test shows), so the seller keeps their sAVAX. `collect()` reverts and the queued AVAX waits until BENQI resumes; then `collect()` pays it. Deposits and withdrawals of liquid assets keep working, because they call no paused BENQI function | `test_benqiPause_saleReverts_collectWaits_liquidStillMoves_onRealBenqi` (mainnet fork: the accounts holding BENQI's pause and resume roles pause, then resume) |
| BENQI upgrades sAVAX (it is a proxy) | Every sale checks that BENQI fixed exactly the quoted amount, or reverts (`UnexpectedUnlockAmount`). The implementation is `0x97F85201…6c82` both at the fork tests' block and on 4 Dec 2026 | `test_sell_revertsIfBenqiFixesADifferentAmount` |
| BENQI never pays the queued AVAX | Depositors lose the AVAX still in the queue. The fee pays depositors for the 48-hour wait; it is not insurance against this | None: accepted risk |
| Many sellers arrive at once | One sale pays out at most 50% of liquid AVAX and cannot push utilization above 80%. `maxSaleAvaxValue()` returns a sale size that always passes (it leaves the fee out, so a slightly larger sale can still pass); a sale 1% larger reverts with a named error (`SaleTooLarge` or `UtilizationCapExceeded`). Nothing is paid partially | `test_sell_revertsAboveMaxSaleShare`, `test_sell_utilizationCap_oneWeiOverReverts_justUnderPasses`, `testFuzz_maxSaleAvaxValue_sellingItPasses_onePercentMoreFails`, `invariant_salesFailOnlyOnALimit` |
| Depositors rush to withdraw | Withdrawals pay from liquid assets only. The 20% reserve keeps liquidity after every sale; the queued part comes back when requests mature (48 h on BENQI) and anyone calls `collect()` | `test_reserve_salesBlockedByTheCap_depositorStillWithdrawsAllLiquid`, `testFuzz_reserve_atLeast20PercentLiquidAfterEverySale`, `invariant_everySaleLeaves20PercentLiquid`, `test_withdrawAndRedeem_beyondLiquid_revert` |
| AVAX/USD falls 40% | Nothing changes in AVAX terms: the vault holds and owes only AVAX, borrows nothing and has no liquidation | `test_avaxUsdDrop40Percent_shareValueInAvaxUnchanged_vaultSolvent` |
| sAVAX's rate changes after a sale | The open request's AVAX amount was fixed by BENQI at `requestUnlock` | `test_requestUnlock_burnsSharesAndFixesAmount` (mock: the amount is stored at `requestUnlock`; no test changes the rate after a sale) |
| sAVAX trades below BENQI's rate on DEXes | Sellers come to Wicket. The vault still pays BENQI's rate minus the fee and receives BENQI's full amount after the queue, so depositors earn the fee; the caps limit how much liquidity gets locked | None needed: no market price is read |
| Someone fills all 30 open-request slots | New sales revert (`TooManyOpenRequests`) until BENQI pays requests through `collect()`, which frees their slots (48 h on BENQI, 180 s on Fuji). Deposits, withdrawals and `collect()` keep working; `collect()` with 30 open requests costs 1.26M gas on real BENQI. Each slot costs the attacker one fee and gas; `minSaleAvax` (0.001 AVAX on Fuji, for the demo) sets the smallest sale | `test_sell_revertsWhenTooManyOpenRequests_untilCollected`, `test_gas_collect_withMaxOpenRequests_onRealBenqi` (mainnet fork) |
| BENQI's request indexes shift (swap-and-pop on payout) | The vault stores no index and calls only the argument-less `redeem()` | `test_indexShift_afterSwapAndPop_redeemAllStillCollectsEverything` (mock), `test_collect_paysEveryMaturedRequest_skipsImmature` |
| The seller's wallet rejects AVAX | The whole sale reverts; the seller keeps their sAVAX | `test_sell_revertsWhenSellerRejectsAvax` |

**Invariant test:** `test/ExitVaultInvariant.t.sol` runs 256 random sequences of 100 steps on the mock: deposits, withdrawals, redemptions, sales of any size up to twice the liquid AVAX plus 1 AVAX, waits and `collect()`. The open-request cap is lowered to 5 there, so that the sequences reach it. After every step it checks six rules:
- 1 wEXIT never loses value;
- every sale leaves at least 20% of the vault liquid;
- every sale pays exactly the quote;
- a sale within `maxSaleAvaxValue()` always passes, and a larger one fails only on a named limit;
- `collect()` leaves `totalAssets()` unchanged;
- every wei is accounted for: `totalAssets()` equals deposits plus fees minus withdrawals, the queue holds what was sold and not yet collected, the vault holds no sAVAX, and open requests stay within the cap.

To check that the rules catch bugs, three bugs were put into the vault one at a time, each for one run: no utilization check, `maxSaleAvaxValue()` ignoring the request cap, and withdrawals paying 1 wei too much. Each run failed (recorded in commit `f5bf86c`; the bugs are not kept in the repo).

**Static analysis:** `forge lint src` (Foundry 1.8.3), 4 Dec 2026: 18 warnings, each reviewed:
- `ExitVault`, 2 × `reentrancy-events`: the `Sold` and `Collected` events come after the WAVAX and BENQI calls. Both functions are `nonReentrant`, so no other vault event can come in between.
- `MockStakedAvax`, 15: request and redeem logic that mirrors BENQI's (`require` and an AVAX transfer inside the redeem loop, events after that transfer, `block.timestamp` for maturity, state changed without an event).
- `MockStakedAvax`, 1 false positive: `uint256 i` is read before assignment, but Solidity starts it at zero.

Slither 0.11.6 (`slither . --filter-paths lib/` in `contracts/`, 102 detectors), 4 Dec 2026: 10 results, each reviewed; none needed a code change:
- `ExitVault`, `arbitrary-send-eth` and `low-level-calls`: `sellSAvax` pays native AVAX to `msg.sender` with `call`. The receiver is the seller who handed over the sAVAX in the same transaction; the call is the last step, its result is checked (`NativeTransferFailed`) and the function is `nonReentrant`.
- `ExitVault`, `reentrancy-balance`: `avaxValue` is the quote, read before BENQI's `requestUnlock` on purpose: after the call the vault checks that BENQI fixed exactly that amount, or reverts (`UnexpectedUnlockAmount`). The native balance for the payout is read after the call.
- `ExitVault`, `incorrect-equality`: `total == 0` in `_utilization` only avoids a division by zero.
- `ExitVault`, `dead-code`, a false positive: `_transferOut` overrides OpenZeppelin's hook, which ERC-4626's `_withdraw` calls; `test_withdraw_wrapsNativeBeforePaying` covers it.
- `MockStakedAvax`, 5 (`calls-loop`, `costly-loop`, 2 × `timestamp`, `low-level-calls`): the redeem loop and the maturity check that mirror BENQI's.

## 9. Tech stack

| Layer | Technology | Why this choice |
|---|---|---|
| Contracts | Solidity 0.8.28 (EVM `shanghai`), Foundry 1.8.3, OpenZeppelin Contracts 5.7.0 | ERC-4626 and `ReentrancyGuard` are audited building blocks; Foundry runs fuzz tests (1,000 runs), an invariant test and fork tests against real BENQI |
| Frontend | Next.js 16, React 19, wagmi 2, viem 2, Tailwind CSS 4, on Vercel | Works with any browser wallet (Core, MetaMask) and needs no API key; `simulateContract` shows a revert reason before the wallet opens |
| Backend / indexing | None | All state comes from the contracts through public RPCs. `collect()` is a button anyone can press, so no bot or server is needed |
| Oracles / data | None: BENQI's own `getPooledAvaxByShares` and `cooldownPeriod()` | The vault pays what BENQI will pay; a market price would add manipulation risk |
| AI / ML | N/A | The product has no AI component (section 10) |
| Blockchain | Avalanche C-Chain: Fuji (43113) for the contracts, mainnet read-only for BENQI | sAVAX and its unstaking queue live on C-Chain |

## 10. AI and agents

<!-- If your project has no AI component, write "N/A". -->

N/A: Wicket has no AI component. No model makes a decision or touches funds; prices and limits come from the contracts. AI was used to build the project (section 4).

## 11. Getting started

<!--
Never put real API keys, private keys, seed phrases or passwords anywhere in
this repo. Name the services someone needs an account for; they bring their own.
-->

**Prerequisites:** Node.js 20.9+ (for Next.js 16), [Foundry](https://book.getfoundry.sh/) for the contracts, and a browser wallet with Fuji test AVAX from https://build.avax.network/console/primary-network/faucet (free Builder Hub login).

```bash
git clone --recurse-submodules https://github.com/mrvipek259-ui/wicket
cd wicket
cp .env.example .env   # only to deploy; the app and the tests need no variables
cd contracts && forge build && forge test && cd ..
cd frontend && npm install && npm run dev   # http://localhost:3000
```

The app reads Fuji and BENQI through public RPCs and uses the addresses in `frontend/src/lib/contracts.generated.ts`; see [frontend/README.md](frontend/README.md). Deploying is described in [contracts/README.md](contracts/README.md).

**Environment variables:** variable names and what they are for. Values stay in your own `.env`, which is never committed.

| Variable | Required | What it is for |
|---|---|---|
| `FUJI_RPC_URL` | Only to deploy and for the Fuji-fork test | Fuji RPC endpoint |
| `PRIVATE_KEY` | Only to deploy | Fuji-only deployer key |
| `MAINNET_RPC_URL` | Only for the mainnet-fork tests | Read-only Avalanche C-Chain RPC; the fork tests run against real BENQI sAVAX and never send a transaction |

**Tests:** from `contracts/`:

```bash
forge test
```

74 tests: every function that moves funds, reentrancy from the seller's payout, donation attacks, the 20% reserve, fee math and rounding (fuzz, 1,000 runs), gas at 30 open requests, and an invariant test with six rules (section 8.1). The 7 fork tests are skipped unless their RPC is set:

```bash
MAINNET_RPC_URL=https://api.avax.network/ext/bc/C/rpc forge test --match-path 'test/fork/*'
```

runs sell, queue and collect against real BENQI sAVAX on a mainnet fork (read-only), and what happens when BENQI pauses sAVAX or lengthens its cooldown.

```bash
FUJI_RPC_URL=https://api.avax-test.network/ext/bc/C/rpc forge test --match-path 'test/fork/*'
```

runs the deploy script and the full flow on a Fuji fork with the real WAVAX.

Last run on 5 Dec 2026: 74 passed with no RPC set; with both RPCs set, all 81 passed, including the 5 tests against real BENQI sAVAX.

## 12. Project structure

```text
.
├── contracts/                Foundry project (see contracts/README.md)
│   ├── src/                  ExitVault.sol, MockStakedAvax.sol, interfaces/ (IStakedAvax, IWAVAX)
│   ├── test/                 unit, fuzz, invariant and gas tests; fork/ holds the mainnet-fork and Fuji-fork tests
│   ├── script/Deploy.s.sol   deploys the mock, then the vault
│   └── broadcast/            the record of the Fuji deployment
├── frontend/                 Next.js app with the Sell and Earn tabs, deployed on Vercel (see frontend/README.md)
├── docs/assets/              screenshots of the live site
├── scripts/                  check-submission.mjs from the event template
├── hackathon.json            facts for the jury and the judge tool
└── .env.example              variable names with dummy values
```

## 13. What works, what does not

<!-- We want a real, live product. Mock data only for a feature that cannot run live yet, and always declared here and in hackathon.json → mocked. Claiming mocked parts as real costs more than declaring them. -->

| Feature | Status | Notes |
|---|---|---|
| Sell sAVAX, get AVAX in the same transaction (`sellSAvax`) | ✅ Working | On Fuji against the declared mock; on a mainnet fork against real BENQI |
| Price and limits (`quoteSell`, `maxSaleAvaxValue`) | ✅ Working | Read-only views: payout, fee and a sale size that always passes |
| Queue in BENQI and collect (`requestUnlock`, `collect`) | ✅ Working | 180 s on Fuji (mock), 48 h on BENQI; anyone can call `collect()` |
| Depositor side (ERC-4626 `deposit`, `mint`, `withdraw`, `redeem`) | ✅ Working | Withdrawals are limited to liquid assets |
| BENQI sAVAX on Fuji | 🧪 Mocked | `MockStakedAvax`, declared, because BENQI is not on Fuji: 1:1 rate, no rewards, 180 s maturity |
| Integration with real BENQI sAVAX | ✅ Working on a mainnet fork | `test_sellQueueCollect_onRealBenqi`, plus BENQI pausing sAVAX and lengthening its cooldown; nothing is deployed on mainnet |
| Frontend and live demo | ✅ Working | https://wicket-rust.vercel.app (`frontend/`, Next.js and wagmi/viem on Vercel) reads and writes the Fuji contracts. A sale, a Collect, a deposit and a withdrawal were made with this frontend and the Core wallet; section 3.2 lists the deposit, the withdrawal, and the sale and Collect from the demo video |

**Known limitations:**
- On Fuji, BENQI is a declared mock: 1:1 rate, no rewards, and the 48-hour queue shortened to 180 seconds.
- On Fuji the stand-in queue matures in 3 minutes, but the fee is still priced for BENQI's real 48-hour wait. So the share-price rise in the demo is one 48-hour fee earned in 3 minutes; the "about 12% a year" figure assumes BENQI's real 48-hour queue on mainnet.
- Depositors can withdraw only liquid assets; the queued part comes back as BENQI pays (48 h on mainnet).
- At most 30 open BENQI requests. Minimum-size sales can fill them and block new sales until BENQI pays them (see 8.1).
- The fee is booked when the sale happens, so a deposit made just before a sale shares that fee without the wait (see 8.1).
- No independent audit yet: the tests and the static analysis (`forge lint`, Slither) are our own.

**Next steps:** in the next three months: an independent audit of `ExitVault`; a launch on C-Chain mainnet against real BENQI with low caps; then the protocol share of 10% of each fee. What we need: a budget for the audit, and a conversation with BENQI, whose contract can change the cooldown and is upgradeable (section 8.1).

## 14. Team

| Name | Role in this project | GitHub | Contact (X / LinkedIn) |
|---|---|---|---|
| Marwa İpek | Solo builder | [mrvipek259-ui](https://github.com/mrvipek259-ui) | [x.com/marwaipek](https://x.com/marwaipek) |

**After the hackathon:** I will keep building Wicket, about 5 hours a week, if a prize or a grant covers the audit and the mainnet launch (see Next steps).

## 15. Anything else

<!--
Free space. Anything the jury should know that did not fit above: user
interviews, research, market size, extra demos, lessons learned, answers to
the questions judges usually ask (HACKATHON.md, Procedure step 6). Use
whatever format you like, or delete the section.
-->

**Questions judges usually ask** (HACKATHON.md, procedure step 6):

1. **Which parts of the demo run on real contracts, and which on mock data?** The vault (`ExitVault`), WAVAX, the fee and the depositor shares are real contracts on Fuji. Only BENQI's sAVAX and its queue are a declared mock (`MockStakedAvax`), because BENQI is not on Fuji; the mainnet-fork tests run the same vault against real BENQI.
2. **What is the biggest security risk, and how did you handle it?** BENQI not paying the AVAX the vault queued: depositors would lose that part. The fee pays them for the 48-hour wait, not as insurance against that; a sale cannot push the queued share above 80%, and every sale checks that BENQI fixed exactly the quoted amount. The contract has no admin or upgrade path, and reentrancy, rounding and BENQI's pause are covered by tests and a Slither review (section 8.1).
3. **Who uses this first, and how do they solve the problem today?** An sAVAX holder who needs AVAX today, to repay a loan, unwind a leveraged position or take another trade. Today they wait 48 hours in BENQI's unstaking queue, or sell on a DEX, where a large sale moves the price (section 5). Since BENQI cut its wait from 15 days to 48 hours on 24 Nov 2026, holders have asked to unstake about 547,000 AVAX in 11 days, about 50,000 AVAX a day.
4. **Why Avalanche? What would you lose on another EVM chain?** The product itself: sAVAX lives on Avalanche C-Chain, BENQI's unstaking queue exists only there, and the vault is written against BENQI's contract to price, queue and collect (on Fuji it calls the declared mock; the mainnet-fork tests call BENQI itself), using BENQI's 48-hour queue, live since 24 Nov 2026 (section 2).
5. **Why your own L1 instead of C-Chain?** N/A: there is no own L1. sAVAX and BENQI's queue live on C-Chain.
6. **How does it make money?** Sellers pay a fee, 0.066% for the 48-hour wait plus under 0.16% when the vault is busy, and today all of it goes to depositors. Planned, not implemented: 10% of each fee to the protocol. Fees grow with the exit flow: since 24 Nov 2026, about 50,000 AVAX a day has been requested for unstaking from BENQI (section 5).
7. **What existed before kickoff, and what did you build this week?** Before kickoff, only the event template and the open-source libraries in section 4. The contracts, tests, deploy script, frontend and README were built at the event; the first project commit and both deployments are from 4 Dec 2026.
8. **Will you keep building after the hackathon, and how much time can the team give it?** Yes, about 5 hours a week, if a prize or a grant covers the audit and the mainnet launch.
9. **What do you want to achieve in the next 3 months, and what do you need for it?** An independent audit of `ExitVault`, then a launch on C-Chain mainnet against real BENQI with low caps. That needs a budget for the audit and a conversation with BENQI, whose contract can change the cooldown and is upgradeable.

**Where the numbers come from.** BENQI's values were read from [BENQI's sAVAX contract](https://snowtrace.io/address/0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE) at C-Chain block 102197334 (4 Dec 2026, 15:11 UTC), with read-only calls:

| Value | Reading |
|---|---|
| `cooldownPeriod()` | 172,800 s (48 hours) |
| `totalPooledAvax()` | 23,557,071 AVAX |
| `outstandingWithdrawalAvax()` | 170,924 AVAX, all of it funded (the contract held the same amount) |
| `getPooledAvaxByShares(1e18)` | 1 sAVAX = 1.2985 AVAX |
| Implementation (EIP-1967 slot) | `0x97F85201c422Fb5A4f229279B95FeB5057666c82`, the same as at the fork tests' block |

```bash
cast call 0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE "outstandingWithdrawalAvax()(uint256)" --rpc-url https://api.avax.network/ext/bc/C/rpc
```

**Since BENQI's upgrade of 24 Nov 2026.** `cooldownPeriod()` returned 1,296,000 s (15 days) at block 101247074 and 172,800 s (48 hours) from block 101247075 (24 Nov 2026, 09:59 UTC). `totalWithdrawalAvaxRequested()` returned 264,860 AVAX at block 101247075 and 811,629 AVAX at block 102278246 (5 Dec 2026, 10:14 UTC): 546,769 AVAX requested in 11 days.

The Fuji values are on the explorer links in section 3. Sources outside the chain: [Chaos Labs on the Aave governance forum](https://governance.aave.com/t/arfc-savax-ltv-lt-adjustment/23080) (September 2025) and [Sanctum's unstaking guide](https://sanctum.so/blog/how-to-unstake-solana-lsts-instant-vs-delayed-guide) (14 Jan 2026).

## 16. License

MIT, see [LICENSE](LICENSE).

---

<sub>Built at the DeFi Hackathon by 4Vision × Team1 Türkiye. Started from the DeFi Hackathon template, based on the <a href="https://github.com/Team1-Turkiye/hackathon-template">Team1 Türkiye hackathon template</a>.</sub>
