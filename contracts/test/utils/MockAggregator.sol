// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @notice TEST-ONLY AVAX/USD price feed with Chainlink's latestRoundData shape (8 decimals).
///         The vault never reads a price; tests use this only to show that a price move changes nothing in AVAX terms.
contract MockAggregator {
    uint8 public constant decimals = 8;
    int256 public answer;

    constructor(int256 initialAnswer) {
        answer = initialAnswer;
    }

    function setAnswer(int256 newAnswer) external {
        answer = newAnswer;
    }

    function latestRoundData() external view returns (uint80, int256, uint256, uint256, uint80) {
        return (1, answer, block.timestamp, block.timestamp, 1);
    }
}
