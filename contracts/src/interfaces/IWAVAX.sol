// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @title IWAVAX
/// @notice Wrapped AVAX (WETH9-style). Fuji: 0xd00ae08403B9bbb9124bB305C09058E32C39A48c,
///         C-Chain mainnet: 0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7.
/// @dev WETH9's `withdraw` pays with `transfer`, which forwards only 2300 gas to the receiver.
interface IWAVAX is IERC20 {
    /// @notice Wraps `msg.value` AVAX into the same amount of WAVAX for the caller.
    function deposit() external payable;

    /// @notice Burns `wad` WAVAX of the caller and sends the caller `wad` AVAX.
    function withdraw(uint256 wad) external;
}
