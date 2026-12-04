// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ExitVault} from "../../src/ExitVault.sol";
import {IStakedAvax} from "../../src/interfaces/IStakedAvax.sol";

/// @notice TEST-ONLY seller that tries to re-enter the vault from the native-AVAX payout of sellSAvax.
contract ReentrantSeller {
    enum Mode {
        None,
        Sell,
        Deposit,
        Mint,
        Withdraw,
        Redeem,
        Collect
    }

    ExitVault public immutable vault;
    IStakedAvax public immutable sAvax;
    Mode public mode;
    bool public attempted;
    bool public reentrySucceeded;
    bytes public reentryError;
    uint256 public totalAssetsSeenInCallback;

    constructor(ExitVault vault_, IStakedAvax sAvax_) {
        vault = vault_;
        sAvax = sAvax_;
    }

    function stake() external payable {
        sAvax.submit{value: msg.value}();
    }

    function sell(uint256 shares, Mode mode_) external returns (uint256) {
        mode = mode_;
        sAvax.approve(address(vault), shares);
        return vault.sellSAvax(shares, 0);
    }

    receive() external payable {
        if (mode == Mode.None) return;
        attempted = true;
        totalAssetsSeenInCallback = vault.totalAssets();
        bytes memory data;
        if (mode == Mode.Sell) data = abi.encodeCall(ExitVault.sellSAvax, (1 ether, 0));
        else if (mode == Mode.Deposit) data = abi.encodeCall(ExitVault.deposit, (1 ether, address(this)));
        else if (mode == Mode.Mint) data = abi.encodeCall(ExitVault.mint, (1e24, address(this)));
        else if (mode == Mode.Withdraw) data = abi.encodeCall(ExitVault.withdraw, (1, address(this), address(this)));
        else if (mode == Mode.Redeem) data = abi.encodeCall(ExitVault.redeem, (1, address(this), address(this)));
        else data = abi.encodeCall(ExitVault.collect, ());
        (reentrySucceeded, reentryError) = address(vault).call(data);
    }
}
