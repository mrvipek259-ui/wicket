// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {MockStakedAvax} from "../src/MockStakedAvax.sol";
import {IStakedAvax} from "../src/interfaces/IStakedAvax.sol";
import {MockStakedAvaxHarness} from "./utils/MockStakedAvaxHarness.sol";
import {RejectingReceiver} from "./utils/RejectingReceiver.sol";

contract MockStakedAvaxTest is Test {
    MockStakedAvax internal mock;
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    uint256 internal constant MATURITY = 180; // 172800 / 960

    function setUp() public {
        mock = new MockStakedAvax();
        vm.deal(alice, 1000 ether);
        vm.deal(bob, 1000 ether);
    }

    // ------------------------------------------------------------ helpers

    function _submit(MockStakedAvax m, address user, uint256 amount) internal returns (uint256) {
        vm.prank(user);
        return m.submit{value: amount}();
    }

    function _unlock(MockStakedAvax m, address user, uint256 shareAmount) internal {
        vm.prank(user);
        m.requestUnlock(shareAmount);
    }

    function _redeemAll(MockStakedAvax m, address user) internal returns (uint256 received) {
        uint256 before = user.balance;
        vm.prank(user);
        m.redeem();
        received = user.balance - before;
    }

    function _requests(address user) internal view returns (IStakedAvax.WithdrawalRequest[] memory) {
        return mock.getWithdrawalRequests(user, 0, type(uint256).max);
    }

    // ------------------------------------------------------------ metadata and submit

    function test_metadataAndConstants() public view {
        assertEq(mock.name(), "Mock sAVAX (Wicket demo)");
        assertEq(mock.symbol(), "mock-sAVAX");
        assertEq(mock.decimals(), 18);
        assertEq(mock.cooldownPeriod(), 172800);
        assertEq(mock.SPEEDUP(), 960);
        assertEq(mock.cooldownPeriod() / mock.SPEEDUP(), MATURITY);
    }

    function test_submit_mintsOneToOne() public {
        assertEq(mock.getSharesByPooledAvax(1 ether), 0, "empty pool quotes 0 shares, like BENQI");
        assertEq(mock.getPooledAvaxByShares(1 ether), 0);

        assertEq(_submit(mock, alice, 10 ether), 10 ether, "first submit mints 1:1");
        assertEq(_submit(mock, bob, 3 ether), 3 ether);

        assertEq(mock.balanceOf(alice), 10 ether);
        assertEq(mock.balanceOf(bob), 3 ether);
        assertEq(mock.totalShares(), 13 ether);
        assertEq(mock.totalSupply(), 13 ether);
        assertEq(mock.totalPooledAvax(), 13 ether);
        assertEq(address(mock).balance, 13 ether, "submitted AVAX stays in the mock");
        assertEq(mock.getPooledAvaxByShares(1 ether), 1 ether);
        assertEq(mock.getSharesByPooledAvax(1 ether), 1 ether);
    }

    function test_submit_revertsOnZero() public {
        vm.prank(alice);
        vm.expectRevert(bytes("ZERO_DEPOSIT"));
        mock.submit{value: 0}();
    }

    function test_plainAvaxTransferReverts() public {
        vm.prank(alice);
        (bool ok,) = address(mock).call{value: 1 ether}("");
        assertFalse(ok, "mock has no receive()");
    }

    // ------------------------------------------------------------ requestUnlock

    function test_requestUnlock_burnsSharesAndFixesAmount() public {
        _submit(mock, alice, 10 ether);
        _submit(mock, bob, 5 ether);

        _unlock(mock, alice, 4 ether);
        _unlock(mock, bob, 5 ether);

        IStakedAvax.WithdrawalRequest[] memory a = _requests(alice);
        assertEq(a.length, 1);
        assertEq(a[0].startedAt, block.timestamp);
        assertEq(a[0].shareAmount, 4 ether);
        assertEq(a[0].avaxAmount, 4 ether);
        assertEq(a[0].cumulativeEnd, 4 ether);
        IStakedAvax.WithdrawalRequest[] memory b = _requests(bob);
        assertEq(b[0].cumulativeEnd, 9 ether, "cumulativeEnd is the global running total");

        assertEq(mock.getUnlockRequestCount(alice), 1);
        assertEq(mock.balanceOf(alice), 6 ether, "shares burnt");
        assertEq(mock.balanceOf(bob), 0);
        assertEq(mock.totalShares(), 6 ether);
        assertEq(mock.totalPooledAvax(), 6 ether);
        assertEq(mock.totalWithdrawalAvaxRequested(), 9 ether);
        assertEq(mock.outstandingWithdrawalAvax(), 9 ether);
        assertEq(address(mock).balance, 15 ether, "AVAX stays until redeemed");
    }

    function test_requestUnlock_revertsOnZero() public {
        _submit(mock, alice, 1 ether);
        vm.prank(alice);
        vm.expectRevert(bytes("Invalid unlock amount"));
        mock.requestUnlock(0);
    }

    function test_requestUnlock_revertsAboveBalance() public {
        _submit(mock, alice, 1 ether);
        vm.prank(alice);
        vm.expectRevert(bytes("Unlock amount too large"));
        mock.requestUnlock(1 ether + 1);

        vm.prank(bob);
        vm.expectRevert(bytes("Unlock amount too large"));
        mock.requestUnlock(1);
    }

    function test_requestUnlock_revertsWhenWorthZeroAvax() public {
        MockStakedAvaxHarness h = new MockStakedAvaxHarness();
        _submit(h, alice, 10 ether);
        h.setTotalPooledAvax(5 ether); // rate 0.5: one share is worth 0 wei
        vm.prank(alice);
        vm.expectRevert(bytes("ZERO_WITHDRAWAL_AVAX"));
        h.requestUnlock(1);
    }

    // ------------------------------------------------------------ redeem()

    function test_redeemAll_withNoRequests_doesNothing() public {
        assertEq(_redeemAll(mock, alice), 0);
        assertEq(mock.getUnlockRequestCount(alice), 0);
    }

    function test_redeemAll_skipsImmatureWithoutReverting() public {
        _submit(mock, alice, 10 ether);
        _unlock(mock, alice, 10 ether);
        uint256 t0 = block.timestamp;

        vm.warp(t0 + MATURITY - 1);
        assertEq(_redeemAll(mock, alice), 0, "immature: nothing paid");
        assertEq(mock.getUnlockRequestCount(alice), 1, "request still open");

        vm.warp(t0 + MATURITY);
        assertEq(_redeemAll(mock, alice), 10 ether, "matured exactly at startedAt + 180 s");
        assertEq(mock.getUnlockRequestCount(alice), 0);
        assertEq(mock.totalWithdrawalAvaxClaimed(), 10 ether);
        assertEq(mock.outstandingWithdrawalAvax(), 0);
    }

    function test_redeemAll_skipsUnfundedWithoutReverting_thenPaysWhenFunded() public {
        _submit(mock, alice, 10 ether);
        _unlock(mock, alice, 10 ether);
        vm.warp(block.timestamp + MATURITY);

        vm.deal(address(mock), 0); // the AVAX left (as if staked out)
        assertEq(mock.fundedWithdrawalAvax(), 0);
        assertEq(_redeemAll(mock, alice), 0, "matured but unfunded: nothing paid");
        assertEq(mock.getUnlockRequestCount(alice), 1);

        vm.deal(address(mock), 5 ether); // partly funded is still unfunded
        assertEq(_redeemAll(mock, alice), 0);
        assertEq(mock.getUnlockRequestCount(alice), 1);

        vm.deal(address(mock), 10 ether);
        assertEq(_redeemAll(mock, alice), 10 ether);
        assertEq(mock.getUnlockRequestCount(alice), 0);
    }

    function test_redeemAll_paysMaturedSkipsImmature_andIndexesShift() public {
        _submit(mock, alice, 10 ether);
        uint256 t0 = block.timestamp;
        _unlock(mock, alice, 1 ether); // A, index 0
        vm.warp(t0 + 100);
        _unlock(mock, alice, 2 ether); // B, index 1
        vm.warp(t0 + 200);
        _unlock(mock, alice, 3 ether); // C, index 2

        vm.warp(t0 + MATURITY); // only A is matured
        assertEq(_redeemAll(mock, alice), 1 ether);

        IStakedAvax.WithdrawalRequest[] memory r = _requests(alice);
        assertEq(r.length, 2);
        assertEq(r[0].shareAmount, 3 ether, "C moved into A's slot");
        assertEq(r[1].shareAmount, 2 ether, "B kept its slot");
    }

    // ------------------------------------------------------------ redeem(uint)

    function test_redeemIndex_revertsWhenImmature() public {
        _submit(mock, alice, 1 ether);
        _unlock(mock, alice, 1 ether);
        vm.prank(alice);
        vm.expectRevert(bytes("Unlock request is not redeemable"));
        mock.redeem(0);
    }

    function test_redeemIndex_revertsWhenUnfunded() public {
        _submit(mock, alice, 1 ether);
        _unlock(mock, alice, 1 ether);
        vm.warp(block.timestamp + MATURITY);
        vm.deal(address(mock), 0);
        vm.prank(alice);
        vm.expectRevert(bytes("WITHDRAWAL_NOT_FUNDED"));
        mock.redeem(0);
    }

    function test_redeemIndex_revertsOnBadIndex() public {
        vm.prank(alice);
        vm.expectRevert(bytes("Invalid unlock request index"));
        mock.redeem(0);
    }

    function test_redeem_revertsWhenReceiverRejectsAvax() public {
        RejectingReceiver r = new RejectingReceiver();
        vm.deal(address(r), 1 ether);
        r.exec(address(mock), 1 ether, abi.encodeWithSignature("submit()"));
        r.exec(address(mock), 0, abi.encodeWithSignature("requestUnlock(uint256)", 1 ether));
        vm.warp(block.timestamp + MATURITY);
        vm.expectRevert(bytes("AVAX transfer failed"));
        r.exec(address(mock), 0, abi.encodeWithSignature("redeem()"));
    }

    function test_indexShift_afterSwapAndPop_redeemAllStillCollectsEverything() public {
        _submit(mock, alice, 10 ether);
        uint256 t0 = block.timestamp;
        _unlock(mock, alice, 1 ether); // A
        vm.warp(t0 + 10);
        _unlock(mock, alice, 2 ether); // B
        vm.warp(t0 + 20);
        _unlock(mock, alice, 3 ether); // C
        vm.warp(t0 + 20 + MATURITY);

        uint256 before = alice.balance;
        vm.prank(alice);
        mock.redeem(0); // pays A; C moves to index 0
        assertEq(alice.balance - before, 1 ether);

        IStakedAvax.WithdrawalRequest[] memory r = _requests(alice);
        assertEq(r.length, 2);
        assertEq(r[0].shareAmount, 3 ether, "index 0 is now C");
        assertEq(r[1].shareAmount, 2 ether, "index 1 is still B");

        assertEq(_redeemAll(mock, alice), 5 ether, "redeem() collects B and C");
        assertEq(mock.getUnlockRequestCount(alice), 0);
        assertEq(mock.outstandingWithdrawalAvax(), 0);
    }

    // ------------------------------------------------------------ views

    function test_getWithdrawalRequests_rangeRules() public {
        assertEq(mock.getWithdrawalRequests(alice, 0, 0).length, 0, "empty when none");
        assertEq(mock.getWithdrawalRequests(alice, 0, 10).length, 0, "to clamped to 0");
        vm.expectRevert(bytes("Invalid withdrawal range"));
        mock.getWithdrawalRequests(alice, 1, 10);

        _submit(mock, alice, 10 ether);
        _unlock(mock, alice, 1 ether);
        _unlock(mock, alice, 2 ether);
        _unlock(mock, alice, 3 ether);

        assertEq(mock.getWithdrawalRequests(alice, 0, 3).length, 3);
        IStakedAvax.WithdrawalRequest[] memory r = mock.getWithdrawalRequests(alice, 1, 3);
        assertEq(r.length, 2, "from inclusive, to exclusive");
        assertEq(r[0].shareAmount, 2 ether);
        assertEq(r[1].shareAmount, 3 ether);
        assertEq(mock.getWithdrawalRequests(alice, 0, 100).length, 3, "to clamped to length");
        assertEq(mock.getWithdrawalRequests(alice, 2, 2).length, 0);
        assertEq(mock.getWithdrawalRequests(alice, 3, 100).length, 0);

        vm.expectRevert(bytes("Invalid withdrawal range"));
        mock.getWithdrawalRequests(alice, 2, 1);
        vm.expectRevert(bytes("Invalid withdrawal range"));
        mock.getWithdrawalRequests(alice, 4, 100);
    }

    function test_fundedWithdrawalAvax_formulaAndFifoFunding() public {
        _submit(mock, alice, 10 ether);
        _submit(mock, bob, 4 ether);
        _unlock(mock, alice, 6 ether); // cumulativeEnd 6
        _unlock(mock, bob, 4 ether); // cumulativeEnd 10
        vm.warp(block.timestamp + MATURITY);

        // claimed + min(balance, outstanding) = 0 + min(14, 10)
        assertEq(mock.fundedWithdrawalAvax(), 10 ether);

        vm.deal(address(mock), 3 ether);
        assertEq(mock.fundedWithdrawalAvax(), 3 ether);
        assertEq(_redeemAll(mock, alice), 0, "alice: 6 > 3, unfunded");

        vm.deal(address(mock), 7 ether);
        assertEq(mock.fundedWithdrawalAvax(), 7 ether);
        assertEq(_redeemAll(mock, bob), 0, "bob: 10 > 7, unfunded");
        assertEq(_redeemAll(mock, alice), 6 ether, "alice: 6 <= 7, funded");

        // claimed 6, balance 1, outstanding 4: 6 + min(1, 4) = 7
        assertEq(mock.totalWithdrawalAvaxClaimed(), 6 ether);
        assertEq(mock.fundedWithdrawalAvax(), 7 ether);
        assertEq(_redeemAll(mock, bob), 0, "bob still unfunded");

        vm.deal(address(mock), 4 ether);
        assertEq(mock.fundedWithdrawalAvax(), 10 ether);
        assertEq(_redeemAll(mock, bob), 4 ether);
    }

    function test_cooldownChange_appliesToOpenRequests() public {
        MockStakedAvaxHarness h = new MockStakedAvaxHarness();
        _submit(h, alice, 1 ether);
        _unlock(h, alice, 1 ether);
        uint256 t0 = block.timestamp;

        h.setCooldownPeriod(2 * 172800); // like BENQI's admin setCooldownPeriod
        vm.warp(t0 + MATURITY);
        assertEq(_redeemAll(h, alice), 0, "the new, longer cooldown applies");
        vm.prank(alice);
        vm.expectRevert(bytes("Unlock request is not redeemable"));
        h.redeem(0);

        vm.warp(t0 + 2 * MATURITY);
        assertEq(_redeemAll(h, alice), 1 ether);
    }

    // ------------------------------------------------------------ ERC-20 over shares

    function test_erc20_transfersAndBenqiRevertStrings() public {
        _submit(mock, alice, 5 ether);

        vm.prank(alice);
        assertTrue(mock.transfer(bob, 1 ether));
        assertEq(mock.balanceOf(bob), 1 ether);

        vm.prank(alice);
        mock.approve(bob, 2 ether);
        assertEq(mock.allowance(alice, bob), 2 ether);
        vm.prank(bob);
        assertTrue(mock.transferFrom(alice, bob, 2 ether));
        assertEq(mock.allowance(alice, bob), 0);
        assertEq(mock.balanceOf(bob), 3 ether);

        vm.prank(bob);
        vm.expectRevert(bytes("TRANSFER_AMOUNT_EXCEEDS_ALLOWANCE"));
        mock.transferFrom(alice, bob, 1);

        vm.startPrank(alice);
        vm.expectRevert(bytes("TRANSFER_TO_SELF"));
        mock.transfer(alice, 1);
        vm.expectRevert(bytes("TRANSFER_ZERO_VALUE"));
        mock.transfer(bob, 0);
        vm.expectRevert(bytes("TRANSFER_AMOUNT_EXCEEDS_BALANCE"));
        mock.transfer(bob, 2 ether + 1);
        vm.expectRevert(bytes("TRANSFER_TO_THE_ZERO_ADDRESS"));
        mock.transfer(address(0), 1);
        vm.expectRevert(bytes("APPROVE_TO_ZERO_ADDRESS"));
        mock.approve(address(0), 1);
        vm.stopPrank();
    }
}
