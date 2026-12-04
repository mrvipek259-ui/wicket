# contracts/

Foundry project for Wicket's smart contracts (Solidity 0.8.28, EVM `shanghai`, optimizer 200 runs).

Dependencies are git submodules under `lib/`: forge-std and OpenZeppelin Contracts v5.7.0.

```sh
git submodule update --init --recursive   # after cloning the repo
cd contracts
forge build
forge test
```
