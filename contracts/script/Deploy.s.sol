// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {ExitVault} from "../src/ExitVault.sol";
import {MockStakedAvax} from "../src/MockStakedAvax.sol";
import {IStakedAvax} from "../src/interfaces/IStakedAvax.sol";
import {IWAVAX} from "../src/interfaces/IWAVAX.sol";

/// @notice Deploys Wicket on Avalanche Fuji: the declared MockStakedAvax (BENQI is not on Fuji), then ExitVault on
///         Fuji's real WAVAX. The vault code is the same as on mainnet; only the constructor addresses differ.
/// @dev No key or secret in this file: the broadcaster comes from the command line.
///      Dry run (sends nothing): forge script script/Deploy.s.sol --rpc-url $FUJI_RPC_URL
///      Deploy: add --broadcast and a Fuji-only key (--account <keystore> or --private-key), and --verify.
contract Deploy is Script {
    uint256 internal constant FUJI_CHAIN_ID = 43113;
    address internal constant FUJI_WAVAX = 0xd00ae08403B9bbb9124bB305C09058E32C39A48c;

    uint256 internal constant FEE_APR_BPS = 1200; // 12% a year over BENQI's cooldown
    uint256 internal constant UTIL_PREMIUM_BPS = 20; // +0.20% at 100% utilization, linear
    uint256 internal constant MAX_SALE_BPS = 5000; // one payout <= 50% of liquid assets
    uint256 internal constant MAX_UTILIZATION_BPS = 8000; // a sale leaves <= 80% queued: a 20% liquid reserve
    uint256 internal constant MAX_OPEN_REQUESTS = 30; // gas bound, see test/ExitVaultGas.t.sol
    uint256 internal constant MIN_SALE_AVAX = 0.001 ether;

    function run() external returns (MockStakedAvax mock, ExitVault vault) {
        require(block.chainid == FUJI_CHAIN_ID, "Deploy: Fuji only; mainnet uses the real BENQI sAVAX");
        vm.startBroadcast();
        mock = new MockStakedAvax();
        vault = new ExitVault(
            IWAVAX(FUJI_WAVAX),
            IStakedAvax(address(mock)),
            FEE_APR_BPS,
            UTIL_PREMIUM_BPS,
            MAX_SALE_BPS,
            MAX_UTILIZATION_BPS,
            MAX_OPEN_REQUESTS,
            MIN_SALE_AVAX
        );
        vm.stopBroadcast();

        console.log("MockStakedAvax:", address(mock));
        console.log("ExitVault:     ", address(vault));
    }
}
