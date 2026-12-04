// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {ERC4626} from "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {ExitVault} from "../src/ExitVault.sol";
import {MockStakedAvax} from "../src/MockStakedAvax.sol";
import {IStakedAvax} from "../src/interfaces/IStakedAvax.sol";
import {IWAVAX} from "../src/interfaces/IWAVAX.sol";
import {MockStakedAvaxHarness} from "./utils/MockStakedAvaxHarness.sol";
import {WAVAXMock} from "./utils/WAVAXMock.sol";
import {MockAggregator} from "./utils/MockAggregator.sol";
import {ReentrantSeller} from "./utils/ReentrantSeller.sol";
import {RejectingReceiver} from "./utils/RejectingReceiver.sol";

abstract contract VaultTestBase is Test {
    uint256 internal constant FEE_APR_BPS = 1200;
    uint256 internal constant UTIL_PREMIUM_BPS = 20;
    uint256 internal constant MAX_SALE_BPS = 5000;
    uint256 internal constant MAX_UTILIZATION_BPS = 8000;
    uint256 internal constant MAX_OPEN_REQUESTS = 30;
    uint256 internal constant MIN_SALE_AVAX = 0.001 ether;
    uint256 internal constant COOLDOWN = 172800;
    uint256 internal constant MATURITY = 180; // mock: 172800 / 960
    uint256 internal constant ONE_SHARE = 1e24; // vault shares have 24 decimals

    WAVAXMock internal wavax;
    MockStakedAvax internal sAvax;
    ExitVault internal vault;

    address internal lp = makeAddr("lp");
    address internal lp2 = makeAddr("lp2");
    address internal seller = makeAddr("seller");
    address internal stranger = makeAddr("stranger");

    function setUp() public virtual {
        wavax = new WAVAXMock();
        sAvax = new MockStakedAvax();
        vault = _newVault(sAvax, MAX_OPEN_REQUESTS);
    }

    function _newVault(MockStakedAvax s, uint256 maxOpen) internal returns (ExitVault) {
        return new ExitVault(
            IWAVAX(address(wavax)),
            IStakedAvax(address(s)),
            FEE_APR_BPS,
            UTIL_PREMIUM_BPS,
            MAX_SALE_BPS,
            MAX_UTILIZATION_BPS,
            maxOpen,
            MIN_SALE_AVAX
        );
    }

    function _wrap(address who, uint256 amount) internal {
        vm.deal(who, who.balance + amount);
        vm.prank(who);
        wavax.deposit{value: amount}();
    }

    function _deposit(ExitVault v, address who, uint256 assets) internal returns (uint256 shares) {
        _wrap(who, assets);
        vm.startPrank(who);
        wavax.approve(address(v), assets);
        shares = v.deposit(assets, who);
        vm.stopPrank();
    }

    function _stake(MockStakedAvax s, address who, uint256 avax) internal returns (uint256) {
        vm.deal(who, who.balance + avax);
        vm.prank(who);
        return s.submit{value: avax}();
    }

    function _sell(ExitVault v, address who, uint256 shares) internal returns (uint256 payout) {
        vm.startPrank(who);
        v.stakedAvax().approve(address(v), shares);
        payout = v.sellSAvax(shares, 0);
        vm.stopPrank();
    }

    /// @dev Independent re-implementation of the fee: ceil(v * rate), capped at v.
    function _expectedFee(uint256 avaxValue, uint256 cooldown, uint256 utilBps) internal pure returns (uint256) {
        uint256 num = FEE_APR_BPS * cooldown * 10_000 + UTIL_PREMIUM_BPS * utilBps * 365 days;
        uint256 den = 1e8 * 365 days;
        uint256 fee = (avaxValue * num + den - 1) / den;
        return fee > avaxValue ? avaxValue : fee;
    }
}

contract ExitVaultTest is VaultTestBase {
    // ------------------------------------------------------------------ construction

    function test_constructor_setsParameters() public view {
        assertEq(address(vault.wavax()), address(wavax));
        assertEq(vault.asset(), address(wavax));
        assertEq(address(vault.stakedAvax()), address(sAvax));
        assertEq(vault.feeAprBps(), FEE_APR_BPS);
        assertEq(vault.utilPremiumBps(), UTIL_PREMIUM_BPS);
        assertEq(vault.maxSaleBps(), MAX_SALE_BPS);
        assertEq(vault.maxUtilizationBps(), MAX_UTILIZATION_BPS);
        assertEq(vault.maxOpenRequests(), MAX_OPEN_REQUESTS);
        assertEq(vault.minSaleAvax(), MIN_SALE_AVAX);
        assertEq(vault.decimals(), 24, "18 + 6 virtual-share decimals");
        assertEq(vault.totalAssets(), 0);
        assertEq(vault.utilizationBps(), 0);
    }

    function test_constructor_rejectsZeroAddressesAndBadParameters() public {
        IWAVAX w = IWAVAX(address(wavax));
        IStakedAvax s = IStakedAvax(address(sAvax));
        vm.expectRevert(ExitVault.ZeroAddress.selector);
        new ExitVault(IWAVAX(address(0)), s, 1200, 20, 5000, 8000, 30, 1);
        vm.expectRevert(ExitVault.ZeroAddress.selector);
        new ExitVault(w, IStakedAvax(address(0)), 1200, 20, 5000, 8000, 30, 1);
        vm.expectRevert(ExitVault.InvalidParameter.selector);
        new ExitVault(w, s, 10_001, 20, 5000, 8000, 30, 1);
        vm.expectRevert(ExitVault.InvalidParameter.selector);
        new ExitVault(w, s, 1200, 10_001, 5000, 8000, 30, 1);
        vm.expectRevert(ExitVault.InvalidParameter.selector);
        new ExitVault(w, s, 1200, 20, 0, 8000, 30, 1);
        vm.expectRevert(ExitVault.InvalidParameter.selector);
        new ExitVault(w, s, 1200, 20, 10_001, 8000, 30, 1);
        vm.expectRevert(ExitVault.InvalidParameter.selector);
        new ExitVault(w, s, 1200, 20, 5000, 0, 30, 1);
        vm.expectRevert(ExitVault.InvalidParameter.selector);
        new ExitVault(w, s, 1200, 20, 5000, 10_001, 30, 1);
        vm.expectRevert(ExitVault.InvalidParameter.selector);
        new ExitVault(w, s, 1200, 20, 5000, 8000, 0, 1);
        // the bounds themselves are valid: no reserve at all (100%) is allowed
        assertEq(new ExitVault(w, s, 1200, 20, 10_000, 10_000, 30, 1).maxUtilizationBps(), 10_000);
    }

    // ------------------------------------------------------------------ ERC-4626

    function test_deposit() public {
        uint256 shares = _deposit(vault, lp, 100 ether);
        assertEq(shares, 100 ether * 1e6, "first deposit: 1e6 shares per wei");
        assertEq(vault.balanceOf(lp), shares);
        assertEq(vault.totalAssets(), 100 ether);
        assertEq(vault.liquidAssets(), 100 ether);
        assertEq(wavax.balanceOf(address(vault)), 100 ether);
        assertEq(vault.convertToAssets(shares), 100 ether);
    }

    function test_mint() public {
        _wrap(lp, 10 ether);
        vm.startPrank(lp);
        wavax.approve(address(vault), 10 ether);
        uint256 assets = vault.mint(5 * ONE_SHARE, lp);
        vm.stopPrank();
        assertEq(assets, 5 ether);
        assertEq(vault.balanceOf(lp), 5 * ONE_SHARE);
        assertEq(wavax.balanceOf(lp), 5 ether);
    }

    function test_withdraw() public {
        _deposit(vault, lp, 100 ether);
        vm.prank(lp);
        uint256 burnt = vault.withdraw(40 ether, lp2, lp);
        assertEq(wavax.balanceOf(lp2), 40 ether, "receiver gets WAVAX");
        assertEq(burnt, 40 ether * 1e6, "shares burnt at 1e6 per wei");
        assertEq(vault.totalAssets(), 60 ether);
    }

    function test_redeem() public {
        uint256 shares = _deposit(vault, lp, 100 ether);
        vm.prank(lp);
        uint256 assets = vault.redeem(shares, lp, lp);
        assertEq(assets, 100 ether);
        assertEq(wavax.balanceOf(lp), 100 ether);
        assertEq(vault.balanceOf(lp), 0);
    }

    function test_withdrawAndRedeem_beyondLiquid_revert() public {
        uint256 shares = _deposit(vault, lp, 10 ether);
        _sell(vault, seller, _stake(sAvax, seller, 4 ether));

        uint256 liquid = vault.liquidAssets();
        uint256 claim = vault.convertToAssets(shares);
        assertGt(claim, liquid, "part of the claim is queued");
        assertEq(vault.maxWithdraw(lp), liquid, "capped by liquid assets");
        assertLt(vault.maxRedeem(lp), shares);

        vm.startPrank(lp);
        vm.expectRevert(abi.encodeWithSelector(ERC4626.ERC4626ExceededMaxWithdraw.selector, lp, claim, liquid));
        vault.withdraw(claim, lp, lp);
        uint256 maxShares = vault.maxRedeem(lp);
        vm.expectRevert(abi.encodeWithSelector(ERC4626.ERC4626ExceededMaxRedeem.selector, lp, shares, maxShares));
        vault.redeem(shares, lp, lp);

        // exactly the liquid part can leave
        vault.withdraw(liquid, lp, lp);
        vm.stopPrank();
        assertEq(vault.liquidAssets(), 0);
        assertEq(wavax.balanceOf(lp), liquid);
    }

    function test_withdraw_wrapsNativeBeforePaying() public {
        _deposit(vault, lp, 10 ether);
        // turn the vault's WAVAX into native AVAX (as if a forced transfer had arrived)
        vm.prank(address(vault));
        wavax.withdraw(10 ether);
        assertEq(address(vault).balance, 10 ether);
        assertEq(vault.totalAssets(), 10 ether, "native AVAX counts as liquid");

        vm.prank(lp);
        vault.withdraw(10 ether, lp, lp);
        assertEq(wavax.balanceOf(lp), 10 ether);
        assertEq(address(vault).balance, 0, "all native wrapped first");
    }

    // ------------------------------------------------------------------ sell

    function test_sell_happyPath() public {
        _deposit(vault, lp, 100 ether);
        uint256 shares = _stake(sAvax, seller, 10 ether);
        (uint256 avaxValue, uint256 fee, uint256 payout) = vault.quoteSell(shares);
        assertEq(avaxValue, 10 ether);
        assertEq(fee, _expectedFee(10 ether, COOLDOWN, 0));
        assertEq(payout + fee, avaxValue);

        uint256 totalBefore = vault.totalAssets();
        uint256 lpValueBefore = vault.convertToAssets(vault.balanceOf(lp));
        uint256 sellerAvaxBefore = seller.balance;

        vm.startPrank(seller);
        sAvax.approve(address(vault), shares);
        vm.expectEmit(address(vault));
        emit ExitVault.Sold(seller, shares, avaxValue, fee, payout);
        uint256 out = vault.sellSAvax(shares, payout);
        vm.stopPrank();

        assertEq(out, payout);
        assertEq(seller.balance - sellerAvaxBefore, payout, "seller receives native AVAX");
        assertEq(sAvax.balanceOf(seller), 0);
        assertEq(sAvax.balanceOf(address(vault)), 0, "shares burnt by requestUnlock");

        IStakedAvax.WithdrawalRequest[] memory r = vault.openRequests();
        assertEq(r.length, 1);
        assertEq(r[0].avaxAmount, avaxValue, "BENQI fixed exactly the quoted value");
        assertEq(r[0].shareAmount, shares);
        assertEq(vault.queuedAssets(), avaxValue);
        assertEq(vault.liquidAssets(), 100 ether - payout);
        assertEq(vault.totalAssets(), totalBefore + fee, "totalAssets rises by exactly the fee");
        assertGt(vault.convertToAssets(vault.balanceOf(lp)), lpValueBefore, "depositor earns the fee");
        assertEq(address(vault).balance, 0, "no native AVAX left behind");
        assertEq(vault.utilizationBps(), avaxValue * 10_000 / vault.totalAssets());
    }

    function test_sell_usesNativeBalanceBeforeUnwrapping() public {
        _deposit(vault, lp, 100 ether);
        vm.prank(address(vault));
        wavax.withdraw(3 ether); // vault now holds 3 native + 97 WAVAX
        uint256 shares = _stake(sAvax, seller, 10 ether);
        (,, uint256 payout) = vault.quoteSell(shares);

        _sell(vault, seller, shares);
        assertEq(wavax.balanceOf(address(vault)), 97 ether - (payout - 3 ether), "unwrapped only the shortfall");
        assertEq(address(vault).balance, 0);
    }

    function test_sell_revertsOnZeroShares() public {
        _deposit(vault, lp, 100 ether);
        vm.prank(seller);
        vm.expectRevert(ExitVault.ZeroShares.selector);
        vault.sellSAvax(0, 0);
    }

    function test_sell_revertsBelowMinimum() public {
        _deposit(vault, lp, 100 ether);
        uint256 shares = _stake(sAvax, seller, 1 ether);
        vm.startPrank(seller);
        sAvax.approve(address(vault), shares);
        vm.expectRevert(abi.encodeWithSelector(ExitVault.SaleBelowMinimum.selector, MIN_SALE_AVAX - 1, MIN_SALE_AVAX));
        vault.sellSAvax(MIN_SALE_AVAX - 1, 0);
        vault.sellSAvax(MIN_SALE_AVAX, 0); // exactly the minimum is fine
        vm.stopPrank();
    }

    function test_sell_revertsWhenTooManyOpenRequests_untilCollected() public {
        ExitVault v = _newVault(sAvax, 2);
        _deposit(v, lp, 100 ether);
        uint256 shares = _stake(sAvax, seller, 3 ether);
        vm.startPrank(seller);
        sAvax.approve(address(v), shares);
        v.sellSAvax(1 ether, 0);
        v.sellSAvax(1 ether, 0);
        vm.expectRevert(abi.encodeWithSelector(ExitVault.TooManyOpenRequests.selector, 2, 2));
        v.sellSAvax(1 ether, 0);
        vm.stopPrank();

        vm.warp(block.timestamp + MATURITY);
        v.collect();
        vm.prank(seller);
        v.sellSAvax(1 ether, 0); // slots freed by collect
        assertEq(v.openRequests().length, 1);
    }

    function test_sell_revertsWithoutLiquidity() public {
        uint256 shares = _stake(sAvax, seller, 1 ether);
        (,, uint256 payout) = vault.quoteSell(shares);
        vm.startPrank(seller);
        sAvax.approve(address(vault), shares);
        vm.expectRevert(abi.encodeWithSelector(ExitVault.InsufficientLiquidity.selector, payout, 0));
        vault.sellSAvax(shares, 0);
        vm.stopPrank();
    }

    function test_sell_revertsAboveMaxSaleShare() public {
        _deposit(vault, lp, 10 ether);
        uint256 shares = _stake(sAvax, seller, 6 ether);
        (,, uint256 payout) = vault.quoteSell(shares);
        vm.startPrank(seller);
        sAvax.approve(address(vault), shares);
        vm.expectRevert(abi.encodeWithSelector(ExitVault.SaleTooLarge.selector, payout, 5 ether));
        vault.sellSAvax(shares, 0);
        vault.sellSAvax(5 ether, 0); // payout just under 50% of liquid is fine
        vm.stopPrank();
    }

    function test_sell_revertsOnSlippage() public {
        _deposit(vault, lp, 100 ether);
        uint256 shares = _stake(sAvax, seller, 10 ether);
        (,, uint256 payout) = vault.quoteSell(shares);
        vm.startPrank(seller);
        sAvax.approve(address(vault), shares);
        vm.expectRevert(abi.encodeWithSelector(ExitVault.SlippageExceeded.selector, payout, payout + 1));
        vault.sellSAvax(shares, payout + 1);
        vm.stopPrank();
    }

    function test_sell_revertsWithoutApproval() public {
        _deposit(vault, lp, 100 ether);
        uint256 shares = _stake(sAvax, seller, 1 ether);
        vm.prank(seller);
        vm.expectRevert(bytes("TRANSFER_AMOUNT_EXCEEDS_ALLOWANCE"));
        vault.sellSAvax(shares, 0);
    }

    function test_sell_revertsWhenSellerRejectsAvax() public {
        _deposit(vault, lp, 100 ether);
        RejectingReceiver r = new RejectingReceiver();
        vm.deal(address(r), 1 ether);
        r.exec(address(sAvax), 1 ether, abi.encodeWithSignature("submit()"));
        r.exec(address(sAvax), 0, abi.encodeWithSignature("approve(address,uint256)", address(vault), 1 ether));
        vm.expectRevert(ExitVault.NativeTransferFailed.selector);
        r.exec(address(vault), 0, abi.encodeCall(ExitVault.sellSAvax, (1 ether, 0)));
        assertEq(vault.openRequests().length, 0, "whole sale rolled back");
        assertEq(sAvax.balanceOf(address(r)), 1 ether);
    }

    function test_sell_revertsIfBenqiFixesADifferentAmount() public {
        _deposit(vault, lp, 100 ether);
        uint256 shares = _stake(sAvax, seller, 1 ether);
        // The vault's quote sees 1 wei more than requestUnlock will fix (e.g. a changed BENQI implementation).
        vm.mockCall(address(sAvax), abi.encodeCall(IStakedAvax.getPooledAvaxByShares, (shares)), abi.encode(shares + 1));
        vm.startPrank(seller);
        sAvax.approve(address(vault), shares);
        vm.expectRevert(abi.encodeWithSelector(ExitVault.UnexpectedUnlockAmount.selector, shares + 1, shares));
        vault.sellSAvax(shares, 0);
        vm.stopPrank();
    }

    // ------------------------------------------------------------------ liquidity reserve (utilization cap)

    /// @dev The property the cap exists for: right after a sale, at least 20% of totalAssets is liquid.
    function _assertReserve(ExitVault v) internal view {
        assertGe(v.liquidAssets() * 10_000, (10_000 - MAX_UTILIZATION_BPS) * v.totalAssets(), "20% liquid reserve");
    }

    /// @dev Utilization a sale of `shares` would leave, rounded up as UtilizationCapExceeded reports it.
    function _utilizationAfter(ExitVault v, uint256 shares) internal view returns (uint256) {
        (uint256 avaxValue, uint256 fee,) = v.quoteSell(shares);
        uint256 queuedAfter = v.queuedAssets() + avaxValue;
        uint256 totalAfter = v.liquidAssets() + v.queuedAssets() + fee;
        return (queuedAfter * 10_000 + totalAfter - 1) / totalAfter;
    }

    /// @dev Sale that returns its revert data instead of failing the test. The seller approves exactly `shares`
    ///      first, so a revert comes from the vault's own checks.
    function _trySell(ExitVault v, uint256 shares) internal returns (bool ok, bytes memory err) {
        vm.startPrank(seller);
        v.stakedAvax().approve(address(v), shares);
        (ok, err) = address(v).call(abi.encodeCall(ExitVault.sellSAvax, (shares, 0)));
        vm.stopPrank();
    }

    /// @dev Sells the UI's maximum (`getSharesByPooledAvax(maxSaleAvaxValue())`) until the view returns 0.
    function _sellToCap(ExitVault v) internal returns (uint256 sales) {
        for (uint256 m = v.maxSaleAvaxValue(); m != 0; m = v.maxSaleAvaxValue()) {
            _sell(v, seller, v.stakedAvax().getSharesByPooledAvax(m));
            _assertReserve(v);
            assertLt(++sales, 10, "converges");
        }
    }

    /// @dev 100 AVAX deposited, then sales of 50 and 25 AVAX (each within the 50% sale cap): about 75% queued.
    function _fillTo75Percent() internal {
        _deposit(vault, lp, 100 ether);
        _stake(sAvax, seller, 100 ether);
        _sell(vault, seller, 50 ether);
        _sell(vault, seller, 25 ether);
        assertEq(vault.utilizationBps(), 7494);
    }

    /// @dev The largest passing sale is found independently: the fee re-implementation and a binary search to the wei.
    function test_sell_utilizationCap_oneWeiOverReverts_justUnderPasses() public {
        _fillTo75Percent();
        uint256 liquid = vault.liquidAssets();
        uint256 queued = vault.queuedAssets();
        uint256 util = vault.utilizationBps();

        uint256 lo; // selling nothing stays within 80%
        uint256 hi = liquid; // queuing all of it would not
        while (hi - lo > 1) {
            uint256 mid = (lo + hi) / 2;
            uint256 totalAfter = liquid + queued + _expectedFee(mid, COOLDOWN, util);
            if ((queued + mid) * 10_000 <= MAX_UTILIZATION_BPS * totalAfter) lo = mid;
            else hi = mid;
        }
        (,, uint256 payoutOver) = vault.quoteSell(hi);
        assertLt(payoutOver, liquid * MAX_SALE_BPS / 10_000, "within the 50% sale cap: only the 80% cap decides");
        uint256 utilOver = _utilizationAfter(vault, hi);
        assertEq(utilOver, MAX_UTILIZATION_BPS + 1, "reported rounded up, so above the cap");

        vm.startPrank(seller);
        sAvax.approve(address(vault), hi);
        vm.expectRevert(
            abi.encodeWithSelector(ExitVault.UtilizationCapExceeded.selector, utilOver, MAX_UTILIZATION_BPS)
        );
        vault.sellSAvax(hi, 0);
        vault.sellSAvax(lo, 0); // one wei less
        vm.stopPrank();

        assertLe(vault.queuedAssets() * 10_000, MAX_UTILIZATION_BPS * vault.totalAssets(), "at most 80% queued");
        assertGe(vault.utilizationBps(), MAX_UTILIZATION_BPS - 1, "and just under it");
        _assertReserve(vault);
    }

    function test_sell_checkOrder_saleTooLarge_thenUtilizationCap_thenSlippage() public {
        _fillTo75Percent();
        uint256 maxPayout = vault.liquidAssets() * MAX_SALE_BPS / 10_000;
        (,, uint256 payout20) = vault.quoteSell(20 ether);
        (,, uint256 payout10) = vault.quoteSell(10 ether);
        assertLt(payout10, maxPayout);
        uint256 utilAfter10 = _utilizationAfter(vault, 10 ether);
        assertGt(utilAfter10, MAX_UTILIZATION_BPS);

        vm.startPrank(seller);
        sAvax.approve(address(vault), 20 ether);
        // 20 AVAX breaks the 50% sale cap and the 80% utilization cap: the sale cap is reported
        vm.expectRevert(abi.encodeWithSelector(ExitVault.SaleTooLarge.selector, payout20, maxPayout));
        vault.sellSAvax(20 ether, 0);
        // 10 AVAX breaks the 80% utilization cap and the seller's minimum payout: the utilization cap is reported
        vm.expectRevert(
            abi.encodeWithSelector(ExitVault.UtilizationCapExceeded.selector, utilAfter10, MAX_UTILIZATION_BPS)
        );
        vault.sellSAvax(10 ether, payout10 + 1);
        vm.stopPrank();
    }

    function test_reserve_salesBlockedByTheCap_depositorStillWithdrawsAllLiquid() public {
        _deposit(vault, lp, 100 ether);
        _stake(sAvax, seller, 100 ether);
        assertEq(_sellToCap(vault), 4, "50 and 25 AVAX on the sale cap, then the 80% room in two steps");
        uint256 liquid = vault.liquidAssets();
        _assertReserve(vault);

        // a 1 AVAX sale fits the 50% sale cap but not the 80% utilization cap
        uint256 utilAfter = _utilizationAfter(vault, 1 ether);
        vm.startPrank(seller);
        sAvax.approve(address(vault), 1 ether);
        vm.expectRevert(
            abi.encodeWithSelector(ExitVault.UtilizationCapExceeded.selector, utilAfter, MAX_UTILIZATION_BPS)
        );
        vault.sellSAvax(1 ether, 0);
        vm.stopPrank();

        // the depositor can still take out everything liquid
        assertEq(vault.maxWithdraw(lp), liquid);
        vm.prank(lp);
        vault.withdraw(liquid, lp, lp);
        assertEq(wavax.balanceOf(lp), liquid);
        assertEq(vault.liquidAssets(), 0);
        assertEq(vault.maxSaleAvaxValue(), 0, "reserve used up: no sales");

        // collect refills liquidity and sales resume
        vm.warp(vm.getBlockTimestamp() + MATURITY);
        vault.collect();
        assertGt(vault.maxSaleAvaxValue(), 0);
    }

    /// @dev Even steps sell a random amount within maxSaleAvaxValue() (must pass), odd steps a random amount up to
    ///      twice it (may revert); random collects refill liquidity. After every sale that passes, at least 20% of
    ///      totalAssets is liquid.
    function testFuzz_reserve_atLeast20PercentLiquidAfterEverySale(uint256 lpAssets, uint256[12] memory seeds) public {
        lpAssets = bound(lpAssets, 1 ether, 1_000_000 ether);
        _deposit(vault, lp, lpAssets);
        _stake(sAvax, seller, 8 * lpAssets + 10 ether);

        for (uint256 i; i < seeds.length; ++i) {
            uint256 maxValue = vault.maxSaleAvaxValue();
            if (i % 2 == 0 && maxValue != 0) {
                _sell(vault, seller, bound(seeds[i], MIN_SALE_AVAX, maxValue)); // 1:1 mock: shares == AVAX value
                _assertReserve(vault);
            } else {
                (bool ok,) = _trySell(vault, bound(seeds[i], MIN_SALE_AVAX, 2 * maxValue + 1 ether));
                if (ok) _assertReserve(vault);
            }
            if (seeds[i] % 3 == 0) {
                vm.warp(vm.getBlockTimestamp() + MATURITY);
                vault.collect();
            }
        }
    }

    // ------------------------------------------------------------------ maxSaleAvaxValue

    function test_maxSaleAvaxValue_isTheTighterOfTheSaleCapAndTheUtilizationRoom() public {
        _deposit(vault, lp, 100 ether);
        assertEq(vault.maxSaleAvaxValue(), 50 ether, "50% of liquid binds; the 80% room would allow 80");
        _stake(sAvax, seller, 100 ether);
        _sell(vault, seller, 50 ether);
        _sell(vault, seller, 25 ether);

        uint256 liquid = vault.liquidAssets();
        uint256 queued = vault.queuedAssets();
        uint256 room = (liquid + queued) * MAX_UTILIZATION_BPS / 10_000 - queued;
        assertLt(room, liquid * MAX_SALE_BPS / 10_000);
        assertEq(vault.maxSaleAvaxValue(), room, "near the cap the 80% room binds");
    }

    function test_maxSaleAvaxValue_zeroForAnEmptyVault() public view {
        assertEq(vault.maxSaleAvaxValue(), 0);
    }

    function test_maxSaleAvaxValue_zeroAtTheRequestCap() public {
        ExitVault v = _newVault(sAvax, 2);
        _deposit(v, lp, 100 ether);
        _stake(sAvax, seller, 2 ether);
        _sell(v, seller, 1 ether);
        assertGt(v.maxSaleAvaxValue(), 0);
        _sell(v, seller, 1 ether);
        assertEq(v.maxSaleAvaxValue(), 0, "every request slot taken, with about 98 AVAX liquid");

        vm.warp(vm.getBlockTimestamp() + MATURITY);
        v.collect();
        assertGt(v.maxSaleAvaxValue(), 0, "slots freed by collect");
    }

    function test_maxSaleAvaxValue_zeroWhenTheCapLeavesLessThanTheMinimum() public {
        _deposit(vault, lp, 100 ether);
        _stake(sAvax, seller, 100 ether);
        _sellToCap(vault);
        uint256 liquid = vault.liquidAssets();
        uint256 queued = vault.queuedAssets();
        assertGe(liquid * MAX_SALE_BPS / 10_000, MIN_SALE_AVAX, "the 50% sale cap alone would allow a sale");
        assertLt((liquid + queued) * MAX_UTILIZATION_BPS / 10_000 - queued, MIN_SALE_AVAX, "the 80% room does not");
        assertEq(vault.maxSaleAvaxValue(), 0);

        // and indeed even the smallest sale fails on the cap
        uint256 utilAfter = _utilizationAfter(vault, MIN_SALE_AVAX);
        vm.startPrank(seller);
        sAvax.approve(address(vault), MIN_SALE_AVAX);
        vm.expectRevert(
            abi.encodeWithSelector(ExitVault.UtilizationCapExceeded.selector, utilAfter, MAX_UTILIZATION_BPS)
        );
        vault.sellSAvax(MIN_SALE_AVAX, 0);
        vm.stopPrank();
    }

    /// @dev Random state (a deposit, up to four earlier sales within the maximum, maybe a collect) and a BENQI-like
    ///      rate of 1.0 to 1.5 AVAX per share. The UI sells getSharesByPooledAvax(maxSaleAvaxValue()).
    function testFuzz_maxSaleAvaxValue_sellingItPasses_onePercentMoreFails(
        uint256 lpAssets,
        uint256 rateSeed,
        uint256[4] memory earlierSales,
        bool collectMidway
    ) public {
        MockStakedAvaxHarness h = new MockStakedAvaxHarness();
        ExitVault v = _newVault(h, MAX_OPEN_REQUESTS);
        lpAssets = bound(lpAssets, 1 ether, 1_000_000 ether);
        _deposit(v, lp, lpAssets);
        _stake(h, seller, 4 * lpAssets);
        h.setTotalPooledAvax(bound(rateSeed, h.totalShares(), h.totalShares() * 3 / 2)); // rate 1.0 .. 1.5

        for (uint256 i; i < earlierSales.length; ++i) {
            uint256 m = v.maxSaleAvaxValue();
            if (m < MIN_SALE_AVAX + 2) break;
            // +2 wei: BENQI's two roundings at a rate <= 1.5 lose at most 2 wei, so the value stays >= the minimum
            _sell(v, seller, h.getSharesByPooledAvax(bound(earlierSales[i], MIN_SALE_AVAX + 2, m)));
            if (collectMidway && i == 1) {
                vm.warp(vm.getBlockTimestamp() + MATURITY);
                v.collect();
            }
        }

        uint256 maxValue = v.maxSaleAvaxValue();
        if (maxValue == 0) {
            // four sales leave request slots free, so the room must be below the minimum
            uint256 liquid = v.liquidAssets();
            uint256 queued = v.queuedAssets();
            uint256 maxQueued = (liquid + queued) * MAX_UTILIZATION_BPS / 10_000;
            uint256 room = maxQueued > queued ? maxQueued - queued : 0;
            assertTrue(liquid * MAX_SALE_BPS / 10_000 < MIN_SALE_AVAX || room < MIN_SALE_AVAX, "zero only if no room");
            return;
        }
        uint256 shares = h.getSharesByPooledAvax(maxValue);
        uint256 value = h.getPooledAvaxByShares(shares);
        assertLe(value, maxValue, "the UI's shares are worth at most the maximum");
        assertGe(value + 2, maxValue, "BENQI's rounding costs at most 2 wei");

        (bool ok, bytes memory err) = _trySell(v, h.getSharesByPooledAvax(maxValue * 101 / 100));
        assertFalse(ok, "1% more fails");
        bytes4 reason = bytes4(err);
        assertTrue(
            reason == ExitVault.SaleTooLarge.selector || reason == ExitVault.UtilizationCapExceeded.selector, "on a cap"
        );

        if (value < MIN_SALE_AVAX) {
            // the documented edge: a maximum within 2 wei of the minimum can round below it
            assertLt(maxValue, MIN_SALE_AVAX + 2);
            return;
        }
        _sell(v, seller, shares);
        _assertReserve(v);
    }

    // ------------------------------------------------------------------ collect

    function test_collect_beforeMaturity_returnsZero() public {
        _deposit(vault, lp, 100 ether);
        _sell(vault, seller, _stake(sAvax, seller, 10 ether));
        uint256 total = vault.totalAssets();
        uint256 liquid = vault.liquidAssets();

        vm.warp(block.timestamp + MATURITY - 1);
        vm.expectEmit(address(vault));
        emit ExitVault.Collected(address(this), 0);
        assertEq(vault.collect(), 0);
        assertEq(vault.liquidAssets(), liquid);
        assertEq(vault.totalAssets(), total);
        assertEq(vault.openRequests().length, 1);
    }

    function test_collect_afterMaturity_movesQueuedToLiquid() public {
        _deposit(vault, lp, 100 ether);
        _sell(vault, seller, _stake(sAvax, seller, 10 ether));
        uint256 total = vault.totalAssets();
        uint256 liquid = vault.liquidAssets();
        uint256 avaxAmount = vault.openRequests()[0].avaxAmount;

        vm.warp(block.timestamp + MATURITY);
        assertEq(vault.collect(), avaxAmount);
        assertEq(vault.liquidAssets(), liquid + avaxAmount, "liquid += avaxAmount");
        assertEq(vault.totalAssets(), total, "totalAssets unchanged");
        assertEq(vault.queuedAssets(), 0);
        assertEq(vault.openRequests().length, 0);
        assertEq(address(vault).balance, 0, "collected AVAX is wrapped");
        assertEq(wavax.balanceOf(address(vault)), liquid + avaxAmount);
    }

    function test_collect_maturedButUnfunded_paysNothing_thenFundingArrives() public {
        _deposit(vault, lp, 100 ether);
        _sell(vault, seller, _stake(sAvax, seller, 10 ether));
        uint256 total = vault.totalAssets();
        uint256 avaxAmount = vault.openRequests()[0].avaxAmount;
        vm.warp(block.timestamp + MATURITY);

        vm.deal(address(sAvax), 0); // BENQI has staked the AVAX out: matured but unfunded
        assertEq(vault.collect(), 0, "no revert, nothing paid");
        assertEq(vault.openRequests().length, 1, "request stays open");
        assertEq(vault.totalAssets(), total, "totalAssets unchanged");

        vm.deal(address(sAvax), avaxAmount); // funding arrives
        assertEq(vault.collect(), avaxAmount);
        assertEq(vault.openRequests().length, 0);
        assertEq(vault.totalAssets(), total);
    }

    function test_collect_withNoRequests_returnsZero() public {
        assertEq(vault.collect(), 0);
        _deposit(vault, lp, 1 ether);
        assertEq(vault.collect(), 0);
        assertEq(vault.totalAssets(), 1 ether);
    }

    function test_collect_byStranger_paysTheVault() public {
        _deposit(vault, lp, 100 ether);
        _sell(vault, seller, _stake(sAvax, seller, 10 ether));
        uint256 liquid = vault.liquidAssets();
        vm.warp(block.timestamp + MATURITY);

        uint256 strangerBalance = stranger.balance;
        vm.prank(stranger);
        uint256 received = vault.collect();
        assertEq(received, 10 ether);
        assertEq(stranger.balance, strangerBalance, "stranger gets nothing");
        assertEq(vault.liquidAssets(), liquid + received, "the vault gets the AVAX");
    }

    function test_collect_paysEveryMaturedRequest_skipsImmature() public {
        _deposit(vault, lp, 100 ether);
        uint256 shares = _stake(sAvax, seller, 3 ether);
        uint256 t0 = block.timestamp;
        _sell(vault, seller, 1 ether);
        vm.warp(t0 + 60);
        _sell(vault, seller, 1 ether);
        vm.warp(t0 + 120);
        _sell(vault, seller, shares - 2 ether);

        vm.warp(t0 + 60 + MATURITY); // first two matured
        assertEq(vault.collect(), 2 ether);
        assertEq(vault.openRequests().length, 1);
        vm.warp(t0 + 120 + MATURITY);
        assertEq(vault.collect(), 1 ether);
        assertEq(vault.openRequests().length, 0);
    }

    // ------------------------------------------------------------------ receive

    function test_receive_rejectsOtherSenders() public {
        vm.deal(stranger, 1 ether);
        vm.prank(stranger);
        (bool ok, bytes memory err) = address(vault).call{value: 1 ether}("");
        assertFalse(ok);
        assertEq(err, abi.encodeWithSelector(ExitVault.UnexpectedSender.selector, stranger));

        RejectingReceiver c = new RejectingReceiver();
        vm.deal(address(c), 1 ether);
        vm.expectRevert(abi.encodeWithSelector(ExitVault.UnexpectedSender.selector, address(c)));
        c.exec(address(vault), 1 ether, "");
    }

    function test_receive_acceptsWavaxWithin2300Gas_andStakedAvax() public {
        vm.deal(address(wavax), 1 ether);
        vm.prank(address(wavax));
        payable(address(vault)).transfer(1); // `transfer` forwards only the 2300 gas stipend

        vm.deal(address(sAvax), 1 ether);
        vm.prank(address(sAvax));
        (bool ok,) = address(vault).call{value: 1}("");
        assertTrue(ok);
    }

    // ------------------------------------------------------------------ reentrancy

    function _reentryCase(ReentrantSeller.Mode mode) internal {
        _deposit(vault, lp, 100 ether);
        ReentrantSeller attacker = new ReentrantSeller(vault, IStakedAvax(address(sAvax)));
        attacker.stake{value: 10 ether}();

        uint256 totalBefore = vault.totalAssets();
        (, uint256 fee,) = vault.quoteSell(5 ether);
        attacker.sell(5 ether, mode);

        assertTrue(attacker.attempted(), "attacker tried to re-enter");
        assertFalse(attacker.reentrySucceeded(), "re-entry failed");
        assertEq(attacker.reentryError(), abi.encodeWithSelector(ReentrancyGuard.ReentrancyGuardReentrantCall.selector));
        assertEq(attacker.totalAssetsSeenInCallback(), totalBefore + fee, "views are consistent during the payout");
        assertEq(vault.totalAssets(), totalBefore + fee);
    }

    function test_reentrancy_sellFromPayout_fails() public {
        _reentryCase(ReentrantSeller.Mode.Sell);
    }

    function test_reentrancy_depositFromPayout_fails() public {
        _reentryCase(ReentrantSeller.Mode.Deposit);
    }

    function test_reentrancy_mintFromPayout_fails() public {
        _reentryCase(ReentrantSeller.Mode.Mint);
    }

    function test_reentrancy_withdrawFromPayout_fails() public {
        _reentryCase(ReentrantSeller.Mode.Withdraw);
    }

    function test_reentrancy_redeemFromPayout_fails() public {
        _reentryCase(ReentrantSeller.Mode.Redeem);
    }

    function test_reentrancy_collectFromPayout_fails() public {
        _reentryCase(ReentrantSeller.Mode.Collect);
    }

    // ------------------------------------------------------------------ inflation (donation) attack

    function test_firstDepositorDonationAttack_doesNotProfit() public {
        address attacker = makeAddr("attacker");
        address victim = makeAddr("victim");

        _deposit(vault, attacker, 1); // 1 wei
        _wrap(attacker, 100 ether);
        vm.prank(attacker);
        wavax.transfer(address(vault), 100 ether); // donation to inflate the share price

        uint256 victimShares = _deposit(vault, victim, 1 ether);
        assertGt(victimShares, 0, "victim still gets shares");

        vm.startPrank(attacker);
        uint256 attackerOut = vault.redeem(vault.balanceOf(attacker), attacker, attacker);
        vm.stopPrank();
        assertLt(attackerOut, 100 ether + 1, "attacker loses money");

        vm.prank(victim);
        uint256 victimOut = vault.redeem(victimShares, victim, victim);
        assertGe(victimOut, 1 ether - 1 ether / 10_000, "victim keeps at least 99.99%");
    }

    function testFuzz_donationAttack_neverProfits(uint256 seed, uint256 donation, uint256 victimAssets) public {
        address attacker = makeAddr("attacker");
        address victim = makeAddr("victim");
        uint256 seedAssets = bound(seed, 1, 1 ether);
        donation = bound(donation, 0, 1_000_000 ether);
        victimAssets = bound(victimAssets, 1, 1_000_000 ether);

        _deposit(vault, attacker, seedAssets);
        if (donation > 0) {
            _wrap(attacker, donation);
            vm.prank(attacker);
            wavax.transfer(address(vault), donation);
        }
        _deposit(vault, victim, victimAssets); // may round to 0 shares: that is the attack

        vm.startPrank(attacker);
        uint256 attackerOut = vault.redeem(vault.maxRedeem(attacker), attacker, attacker);
        vm.stopPrank();
        attackerOut += vault.previewRedeem(vault.balanceOf(attacker));
        assertLe(attackerOut, seedAssets + donation, "attacker never profits");
    }

    // ------------------------------------------------------------------ fee: cooldown and utilization

    function test_cooldownChangedAfterSale_feeUsedSaleTimeValue_maturityFollowsNewValue() public {
        MockStakedAvaxHarness h = new MockStakedAvaxHarness();
        ExitVault v = _newVault(h, MAX_OPEN_REQUESTS);
        _deposit(v, lp, 100 ether);
        _stake(h, seller, 11 ether); // 1 AVAX stays staked so BENQI keeps quoting a rate
        uint256 shares = 10 ether;
        uint256 saleFee = _expectedFee(10 ether, COOLDOWN, 0);
        uint256 total = v.totalAssets();
        uint256 t0 = block.timestamp;

        vm.startPrank(seller);
        h.approve(address(v), shares);
        vm.expectEmit(address(v));
        emit ExitVault.Sold(seller, shares, 10 ether, saleFee, 10 ether - saleFee);
        v.sellSAvax(shares, 0);
        vm.stopPrank();
        assertEq(v.totalAssets(), total + saleFee);

        h.setCooldownPeriod(2 * COOLDOWN); // BENQI admin doubles the cooldown
        assertEq(v.totalAssets(), total + saleFee, "the past sale's fee is not repriced");
        (, uint256 newFee,) = v.quoteSell(1 ether);
        assertEq(newFee, _expectedFee(1 ether, 2 * COOLDOWN, v.utilizationBps()), "new sales use the new cooldown");

        vm.warp(t0 + MATURITY);
        assertEq(v.collect(), 0, "old maturity no longer enough");
        vm.warp(t0 + 2 * MATURITY);
        assertEq(v.collect(), 10 ether, "matures with the new cooldown");
        assertEq(v.totalAssets(), total + saleFee);
    }

    function test_utilizationPremium_secondSaleRateIsHigher() public {
        _deposit(vault, lp, 100 ether);
        uint256 shares = _stake(sAvax, seller, 20 ether);

        (uint256 v1, uint256 fee1,) = vault.quoteSell(10 ether);
        assertEq(vault.utilizationBps(), 0);
        assertEq(fee1, _expectedFee(v1, COOLDOWN, 0));
        _sell(vault, seller, 10 ether);

        uint256 util = vault.utilizationBps();
        assertGt(util, 900, "about 10% of assets now queued");
        (uint256 v2, uint256 fee2,) = vault.quoteSell(shares - 10 ether);
        assertEq(v2, v1);
        assertEq(fee2, _expectedFee(v2, COOLDOWN, util));
        assertGt(fee2, fee1, "same size, higher fee");
        assertGt(fee2 * 1e18 / v2, fee1 * 1e18 / v1, "higher rate");
    }

    function test_fee_isTwelvePercentAprOverFortyEightHours_plusUtilizationPremium() public {
        (uint256 emptyPoolValue,,) = vault.quoteSell(1000 ether);
        assertEq(emptyPoolValue, 0, "an empty pool quotes 0, like BENQI");

        _deposit(vault, lp, 3000 ether);
        _stake(sAvax, seller, 1100 ether);
        (uint256 avaxValue, uint256 fee, uint256 payout) = vault.quoteSell(1000 ether);
        // 1000 AVAX * 12% * 172800 s / 365 days = 0.6575342465753424657... AVAX, rounded up
        assertEq(avaxValue, 1000 ether);
        assertEq(fee, 657534246575342466);
        assertEq(payout, 1000 ether - 657534246575342466);

        _sell(vault, seller, 1000 ether);
        uint256 util = vault.utilizationBps();
        assertEq(util, 3332, "1000 of 3000.66 AVAX queued");
        // 100 AVAX: 0.065753424657534246.6 time fee + 100 * 0.20% * 33.32% premium, rounded up once
        (, fee,) = vault.quoteSell(100 ether);
        assertEq(fee, 65753424657534247 + 100 ether * 20 * util / 1e8);
    }

    // ------------------------------------------------------------------ AVAX/USD price shock

    function test_avaxUsdDrop40Percent_shareValueInAvaxUnchanged_vaultSolvent() public {
        MockAggregator feed = new MockAggregator(40e8); // $40
        uint256 lpShares = _deposit(vault, lp, 100 ether);
        uint256 lp2Shares = _deposit(vault, lp2, 50 ether);
        _sell(vault, seller, _stake(sAvax, seller, 30 ether));

        uint256 sharePriceAvax = vault.convertToAssets(ONE_SHARE);
        uint256 total = vault.totalAssets();
        (, int256 p0,,,) = feed.latestRoundData();
        uint256 usdBefore = total * uint256(p0) / 1e8;

        feed.setAnswer(24e8); // -40%
        (, int256 p1,,,) = feed.latestRoundData();
        uint256 usdAfter = vault.totalAssets() * uint256(p1) / 1e8;

        assertEq(vault.convertToAssets(ONE_SHARE), sharePriceAvax, "share value in AVAX unchanged");
        assertEq(vault.totalAssets(), total);
        assertEq(usdAfter, usdBefore * 60 / 100, "only the USD valuation moves");
        // Solvent: every claim is AVAX and is covered by AVAX; there is no debt, so nothing to liquidate.
        assertGe(vault.totalAssets(), vault.convertToAssets(vault.totalSupply()));

        vm.warp(block.timestamp + MATURITY);
        vault.collect();
        vm.prank(lp);
        uint256 out1 = vault.redeem(lpShares, lp, lp);
        vm.prank(lp2);
        uint256 out2 = vault.redeem(lp2Shares, lp2, lp2);
        assertGt(out1, 100 ether, "lp exits in full, plus fees");
        assertGt(out2, 50 ether, "lp2 exits in full, plus fees");
        assertEq(vault.totalSupply(), 0);
        assertLe(vault.totalAssets(), 2, "only rounding dust left");
    }

    // ------------------------------------------------------------------ fuzz

    function testFuzz_quoteSell_feeMathRoundingAndMonotonic(
        uint256 a,
        uint256 b,
        uint256 saleSeed,
        uint256 rateSeed,
        uint256 cooldown
    ) public {
        MockStakedAvaxHarness h = new MockStakedAvaxHarness();
        ExitVault v = _newVault(h, MAX_OPEN_REQUESTS);
        _deposit(v, lp, 1000 ether);
        _stake(h, seller, 1000 ether);
        uint256 sale = bound(saleSeed, 0, 400 ether);
        if (sale >= MIN_SALE_AVAX) _sell(v, seller, sale); // sets a utilization between 0 and ~40%

        h.setTotalPooledAvax(bound(rateSeed, h.totalShares(), h.totalShares() * 3 / 2)); // rate 1.0 .. 1.5
        cooldown = bound(cooldown, 0, 50 * 365 days); // includes absurd cooldowns where the fee cap binds
        h.setCooldownPeriod(cooldown);

        a = bound(a, 0, 1e27);
        b = bound(b, a, 1e27);
        (uint256 va, uint256 fa, uint256 pa) = v.quoteSell(a);
        (uint256 vb, uint256 fb, uint256 pb) = v.quoteSell(b);

        assertLe(fa, va, "fee <= avaxValue");
        assertEq(pa + fa, va, "payout + fee == avaxValue");
        assertEq(pb + fb, vb);
        assertEq(fa, _expectedFee(va, cooldown, v.utilizationBps()), "fee rounds up once");
        assertLe(va, vb, "value monotonic");
        assertLe(fa, fb, "fee monotonic");
        assertLe(pa, pb, "payout monotonic");
    }

    function testFuzz_roundTrips_neverProfit(uint256 lpAssets, uint256 saleAvax, uint256 userAssets) public {
        address user = makeAddr("user");
        lpAssets = bound(lpAssets, 1 ether, 1_000_000 ether);
        _deposit(vault, lp, lpAssets);
        saleAvax = bound(saleAvax, 0, lpAssets / 3);
        if (saleAvax >= MIN_SALE_AVAX) _sell(vault, seller, _stake(sAvax, seller, saleAvax));
        userAssets = bound(userAssets, 1, 1_000_000 ether);

        // deposit -> redeem
        uint256 shares = _deposit(vault, user, userAssets);
        vm.prank(user);
        uint256 out = vault.redeem(shares, user, user);
        assertLe(out, userAssets, "deposit/redeem never profits");

        // mint -> redeem
        uint256 mintShares = vault.previewDeposit(userAssets);
        vm.assume(mintShares > 0);
        _wrap(user, userAssets);
        vm.startPrank(user);
        wavax.approve(address(vault), type(uint256).max);
        uint256 paid = vault.mint(mintShares, user);
        out = vault.redeem(mintShares, user, user);
        vm.stopPrank();
        assertLe(out, paid, "mint/redeem never profits");

        // deposit -> withdraw everything withdrawable
        shares = _deposit(vault, user, userAssets);
        vm.startPrank(user);
        uint256 maxOut = vault.maxWithdraw(user);
        vault.withdraw(maxOut, user, user);
        vm.stopPrank();
        assertLe(maxOut, userAssets, "deposit/withdraw never profits");
    }
}
