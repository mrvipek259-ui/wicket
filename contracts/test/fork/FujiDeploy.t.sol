// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {Deploy} from "../../script/Deploy.s.sol";
import {ExitVault} from "../../src/ExitVault.sol";
import {MockStakedAvax} from "../../src/MockStakedAvax.sol";
import {IWAVAX} from "../../src/interfaces/IWAVAX.sol";

/// @notice Runs script/Deploy.s.sol on a fork of Avalanche Fuji and drives the whole flow with Fuji's real WAVAX.
///         Read-only: nothing is sent to Fuji. Skipped when FUJI_RPC_URL is unset.
///         Run: FUJI_RPC_URL=https://api.avax-test.network/ext/bc/C/rpc forge test --match-path 'test/fork/*' -vv
contract FujiDeployForkTest is Test {
    IWAVAX internal constant WAVAX = IWAVAX(0xd00ae08403B9bbb9124bB305C09058E32C39A48c);

    bool internal forked;
    address internal lp = makeAddr("lp");
    address internal seller = makeAddr("seller");

    function setUp() public {
        string memory rpc = vm.envOr("FUJI_RPC_URL", string(""));
        if (bytes(rpc).length == 0) return;
        vm.createSelectFork(rpc);
        forked = true;
    }

    function test_fujiWavax_isWeth9Style() public {
        if (!forked) vm.skip(true);
        assertEq(WAVAX.balanceOf(lp), 0);
        vm.deal(lp, 3 ether);
        vm.startPrank(lp);
        WAVAX.deposit{value: 3 ether}();
        assertEq(WAVAX.balanceOf(lp), 3 ether, "deposit() wraps 1:1");
        WAVAX.withdraw(1 ether);
        vm.stopPrank();
        assertEq(WAVAX.balanceOf(lp), 2 ether, "withdraw(uint) unwraps 1:1");
        assertEq(lp.balance, 1 ether);
    }

    function test_deployScript_thenFullFlow_onFujiWavax() public {
        if (!forked) vm.skip(true);
        (MockStakedAvax mock, ExitVault vault) = new Deploy().run();

        assertEq(vault.asset(), address(WAVAX));
        assertEq(address(vault.wavax()), address(WAVAX));
        assertEq(address(vault.stakedAvax()), address(mock));
        assertEq(vault.feeAprBps(), 1200);
        assertEq(vault.utilPremiumBps(), 20);
        assertEq(vault.maxSaleBps(), 5000);
        assertEq(vault.maxUtilizationBps(), 8000);
        assertEq(vault.maxOpenRequests(), 30);
        assertEq(vault.minSaleAvax(), 0.001 ether);
        assertEq(vault.decimals(), 24);
        assertEq(mock.cooldownPeriod() / mock.SPEEDUP(), 180);

        // depositor provides 10 WAVAX
        vm.deal(lp, 10 ether);
        vm.startPrank(lp);
        WAVAX.deposit{value: 10 ether}();
        WAVAX.approve(address(vault), 10 ether);
        uint256 lpShares = vault.deposit(10 ether, lp);
        vm.stopPrank();

        // seller stakes 2 AVAX in the mock and sells the sAVAX: the vault unwraps real WAVAX
        // (WETH9 `transfer`, 2300 gas into the vault's receive) and pays native AVAX
        vm.deal(seller, 2 ether);
        vm.startPrank(seller);
        uint256 shares = mock.submit{value: 2 ether}();
        mock.approve(address(vault), shares);
        (, uint256 fee, uint256 quoted) = vault.quoteSell(shares);
        uint256 payout = vault.sellSAvax(shares, quoted);
        vm.stopPrank();
        assertEq(payout, quoted);
        assertEq(seller.balance, payout);
        assertEq(vault.totalAssets(), 10 ether + fee);

        // after 180 s anyone collects; the vault wraps the AVAX into real WAVAX
        vm.warp(block.timestamp + 180);
        assertEq(vault.collect(), 2 ether);
        assertEq(WAVAX.balanceOf(address(vault)), 10 ether + fee);
        assertEq(address(vault).balance, 0);

        vm.prank(lp);
        uint256 out = vault.redeem(lpShares, lp, lp);
        assertGe(out, 10 ether + fee - 1, "depositor gets the deposit plus the fee");
    }
}
