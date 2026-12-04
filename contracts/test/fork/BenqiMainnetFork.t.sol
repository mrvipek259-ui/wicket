// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test, console} from "forge-std/Test.sol";
import {ExitVault} from "../../src/ExitVault.sol";
import {IStakedAvax} from "../../src/interfaces/IStakedAvax.sol";
import {IWAVAX} from "../../src/interfaces/IWAVAX.sol";

/// @notice BENQI's role-gated admin functions. The tests call them from the addresses that hold each role on the
///         fork (read with getRoleMember), the way BENQI's own admin would.
interface IBenqiAdmin {
    function ROLE_PAUSE() external view returns (bytes32);
    function ROLE_RESUME() external view returns (bytes32);
    function getRoleMember(bytes32 role, uint256 index) external view returns (address);
    function paused() external view returns (bool);
    function pause() external;
    function resume() external;
    function setCooldownPeriod(uint256 newCooldownPeriod) external;
}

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

    /// @notice BENQI pauses sAVAX. A sale reverts as a whole, so the seller keeps their sAVAX; collect() reverts and the
    ///         queued AVAX waits; deposits and withdrawals of liquid assets keep working, because they call no paused
    ///         BENQI function. Once BENQI resumes, collect() pays the request.
    function test_benqiPause_saleReverts_collectWaits_liquidStillMoves_onRealBenqi() public {
        if (!forked) vm.skip(true);
        IBenqiAdmin benqi = IBenqiAdmin(address(SAVAX));

        _deposit(vault, 300 ether);
        uint256 shares = _stake(100 ether);
        vm.startPrank(seller);
        SAVAX.approve(address(vault), shares);
        vault.sellSAvax(shares / 2, 0);
        vm.stopPrank();
        IStakedAvax.WithdrawalRequest[] memory r = vault.openRequests();
        assertEq(r.length, 1);

        vm.prank(benqi.getRoleMember(benqi.ROLE_PAUSE(), 0));
        benqi.pause();
        assertTrue(benqi.paused());

        // a sale reverts as a whole: the seller keeps their sAVAX and the vault pays nothing
        uint256 rest = SAVAX.balanceOf(seller);
        uint256 sellerAvax = seller.balance;
        uint256 assetsBefore = vault.totalAssets();
        vm.prank(seller);
        vm.expectRevert(bytes("Pausable: paused"));
        vault.sellSAvax(rest, 0);
        assertEq(SAVAX.balanceOf(seller), rest, "seller keeps sAVAX");
        assertEq(seller.balance, sellerAvax, "no AVAX moved");
        assertEq(vault.totalAssets(), assetsBefore);

        // the request matures and BENQI funds it, but collect() reverts while BENQI is paused
        vm.warp(r[0].startedAt + SAVAX.cooldownPeriod());
        vm.deal(address(SAVAX), address(SAVAX).balance + r[0].avaxAmount);
        vm.expectRevert(bytes("Pausable: paused"));
        vault.collect();
        assertEq(vault.queuedAssets(), r[0].avaxAmount, "the AVAX waits in BENQI's queue");

        // deposits and withdrawals of liquid assets still work
        address other = makeAddr("other depositor");
        vm.deal(other, 10 ether);
        vm.startPrank(other);
        WAVAX.deposit{value: 10 ether}();
        WAVAX.approve(address(vault), 10 ether);
        vault.deposit(10 ether, other);
        vm.stopPrank();
        uint256 maxOut = vault.maxWithdraw(depositor);
        assertGt(maxOut, 0);
        vm.prank(depositor);
        vault.withdraw(maxOut, depositor, depositor);
        assertEq(WAVAX.balanceOf(depositor), maxOut, "depositor withdrew liquid AVAX during the pause");

        // BENQI resumes: collect() pays the request
        vm.prank(benqi.getRoleMember(benqi.ROLE_RESUME(), 0));
        benqi.resume();
        assertEq(vault.collect(), r[0].avaxAmount);
        assertEq(vault.queuedAssets(), 0);
    }

    /// @notice BENQI lengthens the cooldown from 48 to 72 hours after a sale. The open request matures 24 hours later
    ///         (the depositors' time risk), and the next sale is priced with the new value.
    function test_benqiCooldownChange_openRequestMaturesLater_nextSalePricedWithNewValue_onRealBenqi() public {
        if (!forked) vm.skip(true);
        IBenqiAdmin benqi = IBenqiAdmin(address(SAVAX));

        _deposit(vault, 300 ether);
        uint256 shares = _stake(100 ether);
        uint256 half = shares / 2;
        (, uint256 feeAt48h,) = vault.quoteSell(half); // empty queue: no utilization premium

        vm.startPrank(seller);
        SAVAX.approve(address(vault), shares);
        vault.sellSAvax(half, 0);
        vm.stopPrank();
        IStakedAvax.WithdrawalRequest[] memory r = vault.openRequests();
        uint256 assetsAfterSale = vault.totalAssets();

        vm.prank(benqi.getRoleMember(bytes32(0), 0)); // DEFAULT_ADMIN_ROLE
        benqi.setCooldownPeriod(72 hours);
        assertEq(SAVAX.cooldownPeriod(), 72 hours);
        assertEq(vault.totalAssets(), assetsAfterSale, "the sale's fee is already booked");

        // 48 hours after the sale, BENQI has funded the request but it is not mature under the new cooldown
        vm.warp(r[0].startedAt + 48 hours);
        vm.deal(address(SAVAX), address(SAVAX).balance + r[0].avaxAmount);
        assertEq(vault.collect(), 0, "the request now matures at 72 hours");
        assertEq(vault.queuedAssets(), r[0].avaxAmount);

        vm.warp(r[0].startedAt + 72 hours);
        assertEq(vault.collect(), r[0].avaxAmount);
        assertEq(vault.queuedAssets(), 0);
        assertEq(vault.totalAssets(), assetsAfterSale, "collect() moves AVAX from the queue to liquid, value unchanged");

        // with the queue empty again, the same sale costs 1.5 times the fee: 72 hours instead of 48
        (, uint256 feeAt72h,) = vault.quoteSell(half);
        assertApproxEqAbs(feeAt72h, feeAt48h * 3 / 2, 2);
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
