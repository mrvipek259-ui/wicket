# Wicket

**Your sAVAX becomes AVAX now, not after BENQI's 48-hour unstaking queue. Depositors who take on the wait earn the fee.**

**Status:** working end to end on Avalanche Fuji. Live demo: https://wicket-rust.vercel.app. On Fuji, BENQI's sAVAX is a declared mock (see section 13).

<!-- Optional: a logo or a hero screenshot. Put images in docs/assets/. -->
<!-- ![Screenshot](docs/assets/hero.png) -->

---

## 1. At a glance

<!-- The jury reads this table first. Every row is required unless it says optional. Use full URLs. -->

| | |
|---|---|
| **Event** | DeFi Hackathon · 4Vision × Team1 Türkiye · 2–5 Dec 2026 · Arkhaus İstanbul |
| **Challenge / track** | Lending & Yield |
| **Short description** | TODO: 2 to 3 sentences. The problem, what you built, why it matters. |
| **Repository** | https://github.com/mrvipek259-ui/wicket |
| **Live demo** | https://wicket-rust.vercel.app |
| **Demo video** | TODO: 2.5 minutes at most (YouTube, Loom, Drive with public access) |
| **Pitch deck** | TODO: link with public access, or "N/A" (optional) |
| **Network** | Avalanche Fuji (43113) |
| **L1 bonus claimed** | No |
| **Tech stack** | TODO: one line, e.g. Solidity, Foundry, Next.js, viem, Chainlink |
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

**Did you use the partner's products?** TODO: Yes / No. If no, one line on why.

**What Avalanche does in this product:** TODO: the feature that relies on it.

**What you would lose on another EVM chain:** TODO: one or two concrete points, or "Nothing specific; we chose it because …".

| Partner | Product | What it does in your project | How central is it? |
|---|---|---|---|
| Avalanche | TODO: e.g. C-Chain, own L1, ICM, ICTT, Builder Console, Avalanche MCP | TODO: the feature that relies on it | TODO: Core (the project does not work without it) / Supporting / Minor |
| TODO | TODO | TODO | TODO |

**Bonus tasks attempted:** TODO: "L1 bonus" (details in section 3.3), or "None".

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
| Avalanche Fuji (43113) | `ExitVault`: the Wicket vault. ERC-4626, asset WAVAX, share `wEXIT` (24 decimals). Buys sAVAX at BENQI's rate minus a fee, pays native AVAX in the same transaction, queues the sAVAX in BENQI and collects the AVAX after the cooldown. | `0x96fcdd8936ef8b54654f060b2d7d1f45116600c5` | [Snowtrace](https://testnet.snowtrace.io/address/0x96fcdd8936ef8b54654f060b2d7d1f45116600c5) | Yes |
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
| 180 seconds later, `collect()` brings the 0.02 AVAX back into the vault. Anyone can call it. 1 `wEXIT` is now worth 1.0000657 AVAX | Avalanche Fuji | [tx 0x34e8…c8a0](https://testnet.snowtrace.io/tx/0x34e8610923e6f8815382ffcef361227b63f3e050fe92b215c2d52d168bf3c8a0) |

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

- **First commit of the project:** TODO: date and time, with timezone (after kickoff)
- **Open-source libraries / starter kits:** TODO: name and link, e.g. OpenZeppelin, `forge init`, `create-next-app`. Or "None".
- **How you used AI:** TODO: which tools (e.g. Claude Code with the Avalanche MCP server, Cursor, Codex) and what for (contracts, tests, frontend, docs, debugging).

---

## 5. Problem

TODO: Who has this problem, how they deal with it today, and why that is not good enough. Concrete beats general: one real scenario is better than three abstract claims.

## 6. Solution

TODO: What you built and how it solves the problem. Describe the user's path through the product step by step.

1. TODO: The user does …
2. TODO: The contract / system does …
3. TODO: The result is …

**What makes it different:** TODO: one or two points that set this apart from existing protocols.

**Business model:** TODO: who pays, for what, how much.

## 7. Demo

<!-- Screenshots or GIFs of the real product. Put the files in docs/assets/. -->

Screenshots of the live site, 4 Dec 2026.

**Sell:** what you sell and what you receive, Wicket next to BENQI's queue, and one button that walks through the steps. Taken with a read-only test wallet connected.

![Sell tab: 0.01 sAVAX in, 0.009993 AVAX out; Wicket pays now at a 0.066% fee, BENQI's queue pays in 48 h with no fee; step 1 of 3](docs/assets/sell.png)

**Earn:** the vault's AVAX, what one share is worth, what is ready for sellers and what waits in BENQI's queue; deposit and withdraw; the queue with a countdown and a Collect button anyone can press.

![Earn tab: 0.2 AVAX in the vault, 1 wEXIT worth 1.000098 AVAX, 0.2 AVAX ready for sellers, 0 AVAX in BENQI's queue](docs/assets/earn.png)

**How to try it** (the sale takes about two minutes):

1. Open https://wicket-rust.vercel.app and connect Core or MetaMask on Avalanche Fuji. 0.02 test AVAX is enough; get it from the [Avalanche faucet](https://build.avax.network/console/primary-network/faucet).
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
    User([User]) --> Frontend[TODO: Frontend]
    Frontend --> Wallet[TODO: Wallet]
    Wallet --> Contracts[(TODO: Contracts on Fuji / L1)]
    Contracts --> Oracle[TODO: Oracle / price feed]
    Frontend --> Backend[TODO: Backend / indexer, if any]
```

**Components**

| Component | Responsibility | Tech |
|---|---|---|
| TODO | TODO | TODO |

**Key flows:** TODO: walk through the most important transaction end to end, e.g. "When the user deposits, the vault reads the price from X, mints shares and …"

**Design decisions:** TODO: the two or three choices that shaped the system and why you made them.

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
| Liquidation / insolvency / bad debt | No liquidation: nothing is borrowed. Solvency: payouts come only from liquid assets. What remains is BENQI not paying the queued AVAX (see "What if" below) | Payout ≤ liquid assets; one sale ≤ 50% of liquid; utilization ≤ 80% after a sale | `test_sell_revertsWithoutLiquidity`, `test_avaxUsdDrop40Percent_shareValueInAvaxUnchanged_vaultSolvent` |
| Access control (admin, upgrade, pause) | No admin | No owner, no setters, no pause, no proxy; every parameter is `immutable`. `collect()` is open to anyone and always pays the vault | `test_constructor_setsParameters`, `test_collect_byStranger_paysTheVault` |
| Decimals and rounding | Yes | WAVAX and sAVAX have 18 decimals, vault shares 24 (`_decimalsOffset` 6). The fee is computed with `Math.mulDiv` and rounded up once; ERC-4626 conversions round in the vault's favor | `testFuzz_quoteSell_feeMathRoundingAndMonotonic`, `testFuzz_roundTrips_neverProfit` |
| Front-running / MEV | Seller: yes. Depositor: accepted risk | The seller sets `minAvaxOut`; the sale reverts if the payout falls below it, for example because the rate or utilization moved. A depositor could deposit just before a large sale and withdraw right after, taking part of that sale's fee without the wait. The gain is less than that one fee, which is about 0.066% to 0.23% of a sale, and one sale pays out at most 50% of liquid AVAX | `test_sell_revertsOnSlippage` |
| First-depositor / share inflation (vaults) | Yes | Virtual shares and assets (`_decimalsOffset` 6); the Fuji vault was also seeded with 0.2 WAVAX | `test_firstDepositorDonationAttack_doesNotProfit`, `testFuzz_donationAttack_neverProfits` |

**What if…** BENQI, the market or other users behave badly:

| What if… | What happens | Test |
|---|---|---|
| BENQI has not funded a matured request yet | `collect()` does not revert: BENQI's `redeem()` skips the request and pays nothing. The request stays open and a later `collect()` pays it | `test_collect_maturedButUnfunded_paysNothing_thenFundingArrives`; on real BENQI: `test_sellQueueCollect_onRealBenqi` (mainnet fork) |
| BENQI lengthens the cooldown | Past sales keep the fee they were priced with (the live `cooldownPeriod()` at sale time). Open requests mature later, so depositors wait longer: this time risk is theirs | `test_cooldownChangedAfterSale_feeUsedSaleTimeValue_maturityFollowsNewValue`, `test_cooldownChange_appliesToOpenRequests` (mock) |
| BENQI pauses sAVAX | A sale reverts as a whole (BENQI's `requestUnlock` and transfers are `whenNotPaused`), so the seller keeps their sAVAX. `collect()` reverts and the queued AVAX waits until BENQI resumes. Deposits and withdrawals of liquid assets keep working, because they call no paused BENQI function | Not tested: the mock has no pause. Behavior read from BENQI's verified source |
| BENQI upgrades sAVAX (it is a proxy) | Every sale checks that BENQI fixed exactly the quoted amount, or reverts (`UnexpectedUnlockAmount`). The implementation is `0x97F85201…6c82` both at the fork tests' block and on 4 Dec 2026 | `test_sell_revertsIfBenqiFixesADifferentAmount` |
| BENQI never pays the queued AVAX | Depositors lose the AVAX still in the queue. This counterparty risk is what the fee pays depositors for | None: accepted risk |
| Many sellers arrive at once | One sale pays out at most 50% of liquid AVAX and cannot push utilization above 80%. `maxSaleAvaxValue()` returns the largest sale that passes; a larger one reverts with a named error. Nothing is paid partially | `test_sell_revertsAboveMaxSaleShare`, `test_sell_utilizationCap_oneWeiOverReverts_justUnderPasses`, `testFuzz_maxSaleAvaxValue_sellingItPasses_onePercentMoreFails` |
| Depositors rush to withdraw | Withdrawals pay from liquid assets only. The 20% reserve keeps liquidity after every sale; the queued part comes back when requests mature (48 h on BENQI) and anyone calls `collect()` | `test_reserve_salesBlockedByTheCap_depositorStillWithdrawsAllLiquid`, `testFuzz_reserve_atLeast20PercentLiquidAfterEverySale`, `test_withdrawAndRedeem_beyondLiquid_revert` |
| AVAX/USD falls 40% | Nothing changes in AVAX terms: the vault holds and owes only AVAX, borrows nothing and has no liquidation | `test_avaxUsdDrop40Percent_shareValueInAvaxUnchanged_vaultSolvent` |
| sAVAX's rate changes after a sale | The open request's AVAX amount was fixed by BENQI at `requestUnlock` | `test_requestUnlock_burnsSharesAndFixesAmount` (mock) |
| sAVAX trades below BENQI's rate on DEXes | Sellers come to Wicket. The vault still pays BENQI's rate minus the fee and receives BENQI's full amount after the queue, so depositors earn the fee; the caps limit how much liquidity gets locked | None needed: no market price is read |
| Someone fills all 30 open-request slots | New sales revert (`TooManyOpenRequests`) until BENQI pays requests through `collect()`, which frees their slots (48 h on BENQI, 180 s on Fuji). Deposits, withdrawals and `collect()` keep working; `collect()` with 30 open requests costs 1.26M gas on real BENQI. Each slot costs the attacker one fee and gas; `minSaleAvax` (0.001 AVAX on Fuji, for the demo) sets the smallest sale | `test_sell_revertsWhenTooManyOpenRequests_untilCollected`, `test_gas_collect_withMaxOpenRequests_onRealBenqi` (mainnet fork) |
| BENQI's request indexes shift (swap-and-pop on payout) | The vault stores no index and calls only the argument-less `redeem()` | `test_indexShift_afterSwapAndPop_redeemAllStillCollectsEverything` (mock), `test_collect_paysEveryMaturedRequest_skipsImmature` |
| The seller's wallet rejects AVAX | The whole sale reverts; the seller keeps their sAVAX | `test_sell_revertsWhenSellerRejectsAvax` |

**Static analysis:** `forge lint src` (Foundry 1.8.3), 4 Dec 2026: 18 warnings, each reviewed:
- `ExitVault`, 2 × `reentrancy-events`: the `Sold` and `Collected` events come after the WAVAX and BENQI calls. Both functions are `nonReentrant`, so no other vault event can come in between.
- `MockStakedAvax`, 15: request and redeem logic that mirrors BENQI's (`require` and an AVAX transfer inside the redeem loop, events after that transfer, `block.timestamp` for maturity, state changed without an event).
- `MockStakedAvax`, 1 false positive: `uint256 i` is read before assignment, but Solidity starts it at zero.
- Slither: not run.

## 9. Tech stack

| Layer | Technology | Why this choice |
|---|---|---|
| Contracts | TODO: e.g. Solidity, Foundry, OpenZeppelin | TODO |
| Frontend | TODO | TODO |
| Backend / indexing | TODO | TODO |
| Oracles / data | TODO | TODO |
| AI / ML | TODO: model, provider, framework, or "N/A" | TODO |
| Blockchain | TODO: network, language, tooling | TODO |

## 10. AI and agents

<!-- If your project has no AI component, write "N/A". -->

- **Model(s) and provider:** TODO
- **What the AI decides on its own:** TODO: which decisions the agent takes without a human, and which still need one.
- **Tools / onchain actions available to the agent:** TODO, with their limits (spending caps, allowlists, session keys).
- **Agent loop:** TODO: how it observes, decides and acts, and how often.
- **Guardrails:** TODO: limits, validations, human approval steps, what happens when the model is wrong.

## 11. Getting started

<!--
Never put real API keys, private keys, seed phrases or passwords anywhere in
this repo. Name the services someone needs an account for; they bring their own.
-->

**Prerequisites:** TODO: runtimes and versions (e.g. Node.js 22+, Foundry), and a wallet with Fuji test AVAX from https://build.avax.network/console/primary-network/faucet.

```bash
git clone TODO: your repo URL
cd TODO: repo folder
cp .env.example .env   # then add your own keys
TODO: install command
TODO: run command
```

**Environment variables:** variable names and what they are for. Values stay in your own `.env`, which is never committed.

| Variable | Required | What it is for |
|---|---|---|
| `FUJI_RPC_URL` | Yes | Fuji RPC endpoint |
| `PRIVATE_KEY` | Only to deploy | Fuji-only deployer key |
| `MAINNET_RPC_URL` | Only for the mainnet-fork tests | Read-only Avalanche C-Chain RPC; the fork tests run against real BENQI sAVAX and never send a transaction |

**Tests:** from `contracts/`:

```bash
forge test
```

73 tests: every function that moves funds, reentrancy from the seller's payout, donation attacks, the 20% reserve, fee math and rounding (fuzz, 1,000 runs), and gas at 30 open requests. The 5 fork tests are skipped unless their RPC is set:

```bash
MAINNET_RPC_URL=https://api.avax.network/ext/bc/C/rpc forge test --match-path 'test/fork/*'
```

runs sell, queue and collect against real BENQI sAVAX on a mainnet fork (read-only).

```bash
FUJI_RPC_URL=https://api.avax-test.network/ext/bc/C/rpc forge test --match-path 'test/fork/*'
```

runs the deploy script and the full flow on a Fuji fork with the real WAVAX.

## 12. Project structure

```text
TODO: a short tree of the important folders and files, e.g.
.
├── contracts/      Solidity contracts, tests and deploy scripts
├── app/            frontend
├── hackathon.json  facts for the jury and the judge tool
└── docs/           diagrams and screenshots
```

## 13. What works, what does not

<!-- We want a real, live product. Mock data only for a feature that cannot run live yet, and always declared here and in hackathon.json → mocked. Claiming mocked parts as real costs more than declaring them. -->

| Feature | Status | Notes |
|---|---|---|
| Sell sAVAX, get AVAX in the same transaction (`sellSAvax`) | ✅ Working | On Fuji against the declared mock; on a mainnet fork against real BENQI |
| Price and limits (`quoteSell`, `maxSaleAvaxValue`) | ✅ Working | Read-only views: payout, fee and the largest sale that passes |
| Queue in BENQI and collect (`requestUnlock`, `collect`) | ✅ Working | 180 s on Fuji (mock), 48 h on BENQI; anyone can call `collect()` |
| Depositor side (ERC-4626 `deposit`, `mint`, `withdraw`, `redeem`) | ✅ Working | Withdrawals are limited to liquid assets |
| BENQI sAVAX on Fuji | 🧪 Mocked | `MockStakedAvax`, declared, because BENQI is not on Fuji: 1:1 rate, no rewards, 180 s maturity |
| Integration with real BENQI sAVAX | ✅ Working on a mainnet fork | `test_sellQueueCollect_onRealBenqi`; nothing is deployed on mainnet |
| Frontend and live demo | ✅ Working | https://wicket-rust.vercel.app (`frontend/`, Next.js and wagmi/viem on Vercel) reads and writes the Fuji contracts. A sale and a Collect were made with this frontend and the Core wallet; deposit and withdraw from the UI are not yet tried with a wallet |

**Known limitations:**
- On Fuji, BENQI is a declared mock: 1:1 rate, no rewards, and the 48-hour queue shortened to 180 seconds.
- Depositors can withdraw only liquid assets; the queued part comes back as BENQI pays (48 h on mainnet).
- At most 30 open BENQI requests. Minimum-size sales can fill them and block new sales until BENQI pays them (see 8.1).
- The fee is booked when the sale happens, so a deposit made just before a sale shares that fee without the wait (see 8.1).
- BENQI's pause is not tested on a fork yet; static analysis is `forge lint` only.

**Next steps:** TODO: what you would build in the next 3 months, and what you need for it.

## 14. Team

| Name | Role in this project | GitHub | Contact (X / LinkedIn) |
|---|---|---|---|
| Marwa İpek | Solo builder | [mrvipek259-ui](https://github.com/mrvipek259-ui) | TODO |

**After the hackathon:** TODO: will you keep building, and how much time can the team give it?

## 15. Anything else

<!--
Free space. Anything the jury should know that did not fit above: user
interviews, research, market size, extra demos, lessons learned, answers to
the questions judges usually ask (HACKATHON.md, Procedure step 6). Use
whatever format you like, or delete the section.
-->

TODO: or delete this section.

## 16. License

TODO: e.g. MIT, see [LICENSE](LICENSE). The template ships with MIT; change it if you need to.

---

<sub>Built at the DeFi Hackathon by 4Vision × Team1 Türkiye. Started from the DeFi Hackathon template, based on the <a href="https://github.com/Team1-Turkiye/hackathon-template">Team1 Türkiye hackathon template</a>.</sub>
