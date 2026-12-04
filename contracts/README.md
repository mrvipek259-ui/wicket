# contracts/

Foundry project for Wicket's smart contracts: Solidity 0.8.28, EVM `shanghai`, optimizer on (200 runs).
Dependencies are git submodules under `lib/`: forge-std v1.17.0 and OpenZeppelin Contracts v5.7.0.

## Contracts

| File | What it is |
|---|---|
| `src/ExitVault.sol` | ERC-4626 vault, asset WAVAX. Buys BENQI sAVAX at BENQI's own rate minus a fee and pays the seller native AVAX at once (`sellSAvax`), queues the sAVAX in BENQI's unstaking (`requestUnlock`), and later collects the AVAX (`collect`, callable by anyone). Depositors earn the fees. No owner, no admin, no setters: all parameters are constructor immutables. |
| `src/MockStakedAvax.sol` | **Declared mock, Fuji only.** BENQI is not on Fuji, so this contract implements exactly the `IStakedAvax` subset the vault uses, with BENQI's revert strings and funding formula, a 1:1 rate and maturity sped up 960x (48 h -> 180 s). The vault code is the same on both networks; only constructor addresses differ. |
| `src/interfaces/IStakedAvax.sol` | Our own interface for BENQI sAVAX, written from the verified source of the mainnet implementation `0x97F85201c422Fb5A4f229279B95FeB5057666c82`. |
| `src/interfaces/IWAVAX.sol` | WETH9-style wrapped AVAX. |
| `script/Deploy.s.sol` | Fuji deployment: `MockStakedAvax`, then `ExitVault` on Fuji WAVAX `0xd00ae08403B9bbb9124bB305C09058E32C39A48c`. Refuses any other chain. |

Vault parameters used on Fuji: fee 12% a year over BENQI's cooldown (`feeAprBps = 1200`), utilization premium 0.20% at 100% utilization (`utilPremiumBps = 20`), one payout at most 50% of liquid assets (`maxSaleBps = 5000`), a sale may leave at most 80% of `totalAssets` queued, so at least 20% stays liquid for withdrawals (`maxUtilizationBps = 8000`), at most 30 open BENQI requests (`maxOpenRequests = 30`), smallest sale 0.001 AVAX. Vault shares have 24 decimals (6 virtual-share decimals against the first-depositor inflation attack).

Accounting: `totalAssets = liquid (WAVAX + native AVAX) + queued (AVAX of the vault's open BENQI requests, read live from BENQI)`. A sale raises `totalAssets` by exactly the fee; `collect` moves AVAX from queued to liquid and leaves `totalAssets` unchanged. Withdrawals are capped by liquid assets. Sales stop at 80% utilization, so the 20% reserve is there for withdrawals at sale time; withdrawals may then use it, and deposits and `collect` refill it. `maxSaleAvaxValue()` gives the UI the largest sale that passes right now (in AVAX; the UI converts it to sAVAX with BENQI's `getSharesByPooledAvax`), or 0 when selling is not possible.

## Build and test

```sh
git submodule update --init --recursive   # once, after cloning
cd contracts
forge build
forge test          # unit, fuzz, invariant and gas tests; needs no RPC (fork tests are skipped)
forge test -vv --match-contract ExitVaultGasTest   # gas numbers with the request slots full
```

Fork tests (read-only, nothing is sent to any network):

```sh
# real BENQI sAVAX on a C-Chain mainnet fork at block 102173507: sale, queue and collect, BENQI pausing, a longer cooldown
MAINNET_RPC_URL=https://api.avax.network/ext/bc/C/rpc forge test --match-path 'test/fork/*' -vv
# Deploy.s.sol plus the full flow on a Fuji fork with Fuji's real WAVAX
FUJI_RPC_URL=https://api.avax-test.network/ext/bc/C/rpc forge test --match-path 'test/fork/*' -vv
```

## Deploy (Fuji)

```sh
# dry run on a Fuji fork, sends nothing
forge script script/Deploy.s.sol --rpc-url $FUJI_RPC_URL
# real deployment: add --broadcast, a Fuji-only key (--account or --private-key) and --verify
```
