# Wicket

**Your sAVAX becomes AVAX now, not after BENQI's 48-hour unstaking queue. Depositors who take on the wait earn the fee.**

**Status:** in development; live demo and contracts by 5 Dec, 16:30 Istanbul.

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
| **Live demo** | TODO: URL of the deployed frontend that talks to your contracts (required; Vercel or similar, not localhost, not a tunnel) |
| **Demo video** | TODO: 2.5 minutes at most (YouTube, Loom, Drive with public access) |
| **Pitch deck** | TODO: link with public access, or "N/A" (optional) |
| **Network** | Avalanche Fuji (43113) |
| **L1 bonus claimed** | No |
| **Tech stack** | TODO: one line, e.g. Solidity, Foundry, Next.js, viem, Chainlink |
| **Team** | TODO: names, linked to the [Team](#14-team) section |
| **Status** | TODO: Working end to end / Partially working / Prototype with mocked parts |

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
| Avalanche Fuji (43113) | `MockStakedAvax`: **declared mock** of BENQI's sAVAX, because BENQI is not deployed on Fuji. Same interface, revert strings and withdrawal funding formula as BENQI; 1:1 rate, no rewards; the 48-hour queue matures in 180 seconds (x960). | `0xea0610d499baddbbe37041dff8b2f54cb2365271` | [Snowtrace](https://testnet.snowtrace.io/address/0xea0610d499baddbbe37041dff8b2f54cb2365271) | Yes |

- **Deploy transactions:** [`ExitVault`](https://testnet.snowtrace.io/tx/0x5bd276e370cd7fa0777aa9e8af6ec0fd820e2aae934cc78dcbf5046f94fa263a) and [`MockStakedAvax`](https://testnet.snowtrace.io/tx/0xcc35675c3eccf5f2ca97dc740de032947a5014a60e581c514f0f53310460ab29), both in Fuji block 62084970 on 4 Dec 2026.
- **Not deployed by us:** the vault's asset is the existing Fuji WAVAX, [`0xd00ae08403B9bbb9124bB305C09058E32C39A48c`](https://testnet.snowtrace.io/address/0xd00ae08403B9bbb9124bB305C09058E32C39A48c). On mainnet the vault would use the real BENQI sAVAX, [`0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE`](https://snowtrace.io/address/0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE); a mainnet-fork test runs the full flow against it. Nothing is deployed on mainnet.
- **Vault parameters** (set in the constructor; no owner, no admin, no setters, no upgrade):

  | Parameter | Value | Meaning |
  |---|---|---|
  | `feeAprBps` | 1200 | 12% a year for BENQI's 48-hour cooldown: about 0.066% of each sale |
  | `utilPremiumBps` | 20 | plus up to 0.20%, in proportion to utilization before the sale |
  | `maxSaleBps` | 5000 | one sale takes at most 50% of the vault's liquid AVAX |
  | `maxUtilizationBps` | 8000 | queued AVAX stays at or below 80% of assets, so 20% stays liquid for withdrawals |
  | `maxOpenRequests` | 30 | at most 30 open BENQI unlock requests |
  | `minSaleAvax` | 0.001 AVAX | smallest sale |

### 3.2 Transactions the demo shows

| What happens | Network | Explorer link |
|---|---|---|
| A depositor seeds the vault: deposits 0.2 WAVAX and receives `wEXIT` shares | Avalanche Fuji | [tx 0x7da9…5949](https://testnet.snowtrace.io/tx/0x7da9fb68e7402e99e5b49156dddb94b78668ff860244338224218ccbc6845949) |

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

TODO: Screenshots of the key screens.

<!-- ![Main screen](docs/assets/screenshot-1.png) -->

**How to try it:** TODO: "do X - see Y" steps a judge can finish in under two minutes, plus any test wallet, faucet link or sample input they need. Never put real secrets or private keys here.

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
| Reentrancy | TODO | TODO | TODO |
| Oracle manipulation / stale prices | TODO | TODO | TODO |
| Liquidation / insolvency / bad debt | TODO | TODO | TODO |
| Access control (admin, upgrade, pause) | TODO | TODO | TODO |
| Decimals and rounding | TODO | TODO | TODO |
| Front-running / MEV | TODO | TODO | TODO |
| First-depositor / share inflation (vaults) | TODO | TODO | TODO |

**Static analysis:** TODO: e.g. `slither .` results, or "Not run".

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

**Tests:** TODO: how to run them and what they cover, e.g. `forge test` → every function that moves funds.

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
| TODO | ✅ Working / 🟡 Partial / 🧪 Mocked / ❌ Not started | TODO |

**Known limitations:** TODO

**Next steps:** TODO: what you would build in the next 3 months, and what you need for it.

## 14. Team

| Name | Role in this project | GitHub | Contact (X / LinkedIn) |
|---|---|---|---|
| TODO | TODO | TODO | TODO |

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
