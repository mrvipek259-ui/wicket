// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {MockStakedAvax} from "../../src/MockStakedAvax.sol";

/// @notice TEST-ONLY subclass of the mock. It reproduces two BENQI admin effects the deployed mock cannot have:
///         a cooldown change (BENQI's setCooldownPeriod, which also applies to open requests) and a rate other
///         than 1:1 (BENQI's rewards), used to reach the ZERO_WITHDRAWAL_AVAX branch and to price at 1.2984.
contract MockStakedAvaxHarness is MockStakedAvax {
    uint256 internal cooldown = 172800;

    function setCooldownPeriod(uint256 newCooldownPeriod) external {
        cooldown = newCooldownPeriod;
    }

    function cooldownPeriod() public view override returns (uint256) {
        return cooldown;
    }

    /// @dev Changes the AVAX backing of the shares without moving AVAX, like BENQI's reward accrual.
    function setTotalPooledAvax(uint256 newTotalPooledAvax) external {
        totalPooledAvax = newTotalPooledAvax;
    }
}
