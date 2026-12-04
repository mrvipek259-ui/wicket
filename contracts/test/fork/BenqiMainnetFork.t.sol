// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test, console} from "forge-std/Test.sol";
import {ExitVault} from "../../src/ExitVault.sol";
import {IStakedAvax} from "../../src/interfaces/IStakedAvax.sol";
import {IWAVAX} from "../../src/interfaces/IWAVAX.sol";

/// @notice ExitVault against the REAL BENQI sAVAX on a fork of Avalanche C-Chain mainnet at a pinned block.
///         Read-only: nothing is sent to mainnet. Skipped when MAINNET_RPC_URL is unset.
///         Run: MAINNET_RPC_URL=https://api.avax.network/ext/bc/C/rpc forge test --match-path 'test/fork/*' -vv
/// @dev Adapted from the team's BENQI probe (contract -> requestUnlock -> wait -> fund -> redeem()). Two steps stand
///      in for BENQI's operator: the seller's freshly submitted AVAX is removed from BENQI's balance, as BENQI stakes
///      it out, and funding is simulated by adding AVAX to BENQI's balance instead of its role-gated deposit().
contract BenqiMainnetForkTest is Test {
    uint256 internal constant FORK_BLOCK = 102173507;
    IStakedAvax internal constant SAVAX = IStakedAvax(0x2b2C81e08f1Af8835a78Bb2A90AE924ACE0eA4bE);
    IWAVAX internal constant WAVAX = IWAVAX(0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7);
    address internal constant SAVAX_IMPLEMENTATION = 0x97F85201c422Fb5A4f229279B95FeB5057666c82;

    uint256 internal constant MAX_OPEN_REQUESTS = 30; // same as script/Deploy.s.sol

    bool internal forked;
    ExitVault internal vault;
    address internal depositor = makeAddr("depositor");
    address internal seller = makeAddr("seller");

    function setUp() public {
        string memory rpc = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(rpc).length == 0) return;
        vm.createSelectFork(rpc, FORK_BLOCK);
        forked = true;
        vault = _newVault(MAX_OPEN_REQUESTS);
    }

    function _newVault(uint256 maxOpen) internal returns (ExitVault) {
        return new ExitVault(WAVAX, SAVAX, 1200, 20, 5000, 8000, maxOpen, 0.001 ether);
    }

    function _deposit(ExitVault v, uint256 assets) internal {
        vm.deal(depositor, assets);
        vm.startPrank(depositor);
        WAVAX.deposit{value: assets}();
        WAVAX.approve(address(v), assets);
        v.deposit(assets, depositor);
        vm.stopPrank();
    }

    /// @dev The seller gets sAVAX through submit(); BENQI's balance is then put back, as BENQI stakes that AVAX out.
    function _stake(uint256 avax) internal returns (uint256 shares) {
        uint256 benqiBalance = address(SAVAX).balance;
        vm.deal(seller, avax);
        vm.prank(seller);
        shares = SAVAX.submit{value: avax}();
        vm.deal(address(SAVAX), benqiBalance);
    }

    function test_sellQueueCollect_onRealBenqi() public {
        if (!forked) vm.skip(true);
        assertEq(SAVAX.cooldownPeriod(), 172800);

        _deposit(vault, 300 ether);
        uint256 initial = vault.totalAssets();
        assertEq(initial, 300 ether);

        uint256 shares = _stake(100 ether);
        (uint256 avaxValue, uint256 fee, uint256 payout) = vault.quoteSell(shares);
        assertEq(avaxValue, SAVAX.getPooledAvaxByShares(shares), "quote uses BENQI's own rate");
        console.log("shares sold", shares);
        console.log("avaxValue  ", avaxValue);
        console.log("fee        ", fee);
        console.log("payout     ", payout);

        vm.startPrank(seller);
        SAVAX.approve(address(vault), shares);
        assertEq(vault.sellSAvax(shares, payout), payout);
        vm.stopPrank();
        assertEq(seller.balance, payout, "seller received native AVAX");

        // a contract (the vault) could call requestUnlock; BENQI fixed the sale-time AVAX value
        assertEq(SAVAX.getUnlockRequestCount(address(vault)), 1);
        IStakedAvax.WithdrawalRequest[] memory r = vault.openRequests();
        assertEq(r[0].shareAmount, shares);
        assertEq(r[0].avaxAmount, avaxValue, "avaxAmount fixed at the sale-time rate");
        assertEq(SAVAX.balanceOf(address(vault)), 0, "shares burnt");
        assertEq(vault.totalAssets(), initial + fee, "totalAssets += fee");

        // cooldown over, but BENQI has not funded the request yet: collect pays 0 and the request stays
        vm.warp(block.timestamp + SAVAX.cooldownPeriod());
        assertEq(vault.collect(), 0, "matured but unfunded");
        assertEq(SAVAX.getUnlockRequestCount(address(vault)), 1);
        assertEq(vault.totalAssets(), initial + fee);

        // BENQI funds it
        uint256 liquidBefore = vault.liquidAssets();
        vm.deal(address(SAVAX), address(SAVAX).balance + r[0].avaxAmount);
        assertEq(vault.collect(), r[0].avaxAmount);
        assertEq(vault.liquidAssets(), liquidBefore + r[0].avaxAmount, "liquid += avaxAmount");
        assertEq(SAVAX.getUnlockRequestCount(address(vault)), 0);

        // end state: initial assets + fee, all liquid (as WAVAX)
        assertEq(vault.totalAssets(), initial + fee);
        assertEq(vault.liquidAssets(), initial + fee);
        assertEq(vault.queuedAssets(), 0);
        assertEq(WAVAX.balanceOf(address(vault)), initial + fee);
    }

    function test_gas_collect_withMaxOpenRequests_onRealBenqi() public {
        if (!forked) vm.skip(true);
        _logGas(MAX_OPEN_REQUESTS, true);
    }

    /// @dev Run with -vv to see how gas grows on real BENQI.
    function test_gas_scaling_onRealBenqi() public {
        if (!forked) vm.skip(true);
        uint256[3] memory ns = [uint256(10), 50, 70];
        for (uint256 i; i < ns.length; ++i) {
            uint256 snap = vm.snapshotState();
            _logGas(ns[i], false);
            vm.revertToState(snap);
        }
    }

    function _logGas(uint256 n, bool enforce) internal {
        ExitVault v = _newVault(n);
        _deposit(v, 1000 ether);
        uint256 shares = _stake(n * 1 ether);
        vm.startPrank(seller);
        SAVAX.approve(address(v), shares);
        uint256 each = shares / n;
        for (uint256 i; i + 1 < n; ++i) {
            v.sellSAvax(each, 0);
        }
        _cool(v);
        uint256 start = gasleft();
        v.sellSAvax(each, 0);
        uint256 gasSell = start - gasleft();
        vm.stopPrank();

        uint256 queued = v.queuedAssets();
        _cool(v);
        uint256 g0 = gasleft();
        v.totalAssets();
        uint256 gasTotalAssets = g0 - gasleft();

        vm.warp(block.timestamp + SAVAX.cooldownPeriod());
        vm.deal(address(SAVAX), address(SAVAX).balance + queued);
        _cool(v);
        g0 = gasleft();
        uint256 received = v.collect();
        uint256 gasCollect = g0 - gasleft();
        assertEq(received, queued, "all requests paid in one collect");
        assertEq(SAVAX.getUnlockRequestCount(address(v)), 0);

        console.log("real BENQI, open requests", n);
        console.log("  totalAssets()        ", gasTotalAssets);
        console.log("  sellSAvax (last slot)", gasSell);
        console.log("  collect (all paid)   ", gasCollect);
        if (enforce) {
            assertLt(gasCollect, 3_000_000, "collect() worst case");
            assertLt(gasTotalAssets, 1_000_000, "totalAssets() worst case");
        }
    }

    function _cool(ExitVault v) internal {
        vm.cool(address(v));
        vm.cool(address(SAVAX));
        vm.cool(SAVAX_IMPLEMENTATION);
        vm.cool(address(WAVAX));
    }
}
