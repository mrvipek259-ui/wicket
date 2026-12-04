// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";

/// @title IStakedAvax
/// @notice Wicket's own interface for the part of BENQI's liquid staking token (sAVAX) that Wicket uses.
/// @dev Written from the verified source of BENQI's StakedAvax implementation on Avalanche C-Chain mainnet
///      (proxy 0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE, implementation
///      0x97F85201c422Fb5A4f229279B95FeB5057666c82, solc 0.6.12). The ERC-20 functions work on shares
///      (sAVAX is not rebasing); `getPooledAvaxByShares` gives their AVAX value.
///
///      Behaviour Wicket relies on, as found in that source:
///      - `requestUnlock(shares)` reverts "Invalid unlock amount" (0), "Unlock amount too large" (more than the
///        caller's balance) or "ZERO_WITHDRAWAL_AVAX" (worth 0 AVAX). It burns the shares and fixes the AVAX amount
///        at the current rate; the request earns nothing while it waits.
///      - A request is redeemable when `startedAt + cooldownPeriod() <= block.timestamp` (the current cooldown, so
///        an admin change also applies to open requests) and it is funded: `cumulativeEnd <= fundedWithdrawalAvax()`.
///      - `redeem()` pays every redeemable request of the caller in one loop and skips the rest without reverting.
///      - `redeem(uint)` reverts "Unlock request is not redeemable" or "WITHDRAWAL_NOT_FUNDED". Paying a request
///        moves the caller's last request into its slot, so indexes are not stable: Wicket never stores or uses them.
///      - Payouts are sent with a plain call that forwards all gas.
interface IStakedAvax is IERC20Metadata {
    /// @notice One open unlock request, as returned by `getWithdrawalRequests` (field order as in BENQI).
    struct WithdrawalRequest {
        uint256 startedAt;
        uint256 shareAmount;
        uint256 avaxAmount;
        uint256 cumulativeEnd;
    }

    /// @notice Stakes `msg.value` AVAX and mints sAVAX shares to the caller.
    function submit() external payable returns (uint256);

    /// @notice Burns `shareAmount` shares of the caller and opens an unlock request for their current AVAX value.
    function requestUnlock(uint256 shareAmount) external;

    /// @notice Pays all of the caller's matured and funded requests; never reverts because one is not payable.
    function redeem() external;

    /// @notice Pays one request; reverts if it is not matured or not funded.
    function redeem(uint256 unlockIndex) external;

    function getPooledAvaxByShares(uint256 shareAmount) external view returns (uint256);

    function getSharesByPooledAvax(uint256 avaxAmount) external view returns (uint256);

    function getUnlockRequestCount(address user) external view returns (uint256);

    /// @notice Requests `from` (inclusive) to `to` (exclusive, clamped to the count) of `user`.
    function getWithdrawalRequests(address user, uint256 from, uint256 to)
        external
        view
        returns (WithdrawalRequest[] memory);

    /// @notice Waiting time of an unlock request, in seconds (172800 on mainnet on 4 Dec 2026).
    function cooldownPeriod() external view returns (uint256);

    function totalPooledAvax() external view returns (uint256);

    function totalShares() external view returns (uint256);

    function totalWithdrawalAvaxRequested() external view returns (uint256);

    function totalWithdrawalAvaxClaimed() external view returns (uint256);

    /// @notice AVAX owed to open unlock requests: requested minus claimed.
    function outstandingWithdrawalAvax() external view returns (uint256);

    /// @notice claimed + min(AVAX balance, outstanding). A request is funded when its cumulativeEnd is at most this.
    function fundedWithdrawalAvax() external view returns (uint256);
}
