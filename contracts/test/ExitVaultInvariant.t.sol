// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {ExitVault} from "../src/ExitVault.sol";
import {MockStakedAvax} from "../src/MockStakedAvax.sol";
import {IStakedAvax} from "../src/interfaces/IStakedAvax.sol";
import {IWAVAX} from "../src/interfaces/IWAVAX.sol";
import {WAVAXMock} from "./utils/WAVAXMock.sol";

/// @notice Drives the vault with random sequences of deposits, withdrawals, redemptions, sales, waits and collects.
///         It keeps its own ledger of the AVAX that goes in and out, and counts every step that breaks a rule; the
///         invariants compare the vault with the ledger and expect every count to stay 0.
/// @dev Inputs are bounded so that no step should revert, and `fail_on_revert` (foundry.toml) fails the campaign on
///      any revert; the only expected refusals, oversized sales, are caught and checked in `sell`. The clock is kept
///      in `currentTime` and set at the start of every step, so a jump made in one step holds for the next.
contract VaultHandler is Test {
    ExitVault internal immutable vault;
    MockStakedAvax internal immutable sAvax;
    WAVAXMock internal immutable wavax;
    address internal immutable seller;
    address[3] internal depositors;

    uint256 public currentTime;
    uint256 public lastSharePrice;

    // ledger
    uint256 public deposited; // WAVAX paid in by deposits
    uint256 public withdrawn; // WAVAX paid out by withdrawals and redemptions
    uint256 public fees; // fees kept from sales
    uint256 public sold; // BENQI AVAX value of all sales, which went into BENQI's queue
    uint256 public collected; // AVAX that BENQI paid back through collect()

    // broken rules, all expected to stay 0
    uint256 public sharePriceDrops; // steps after which 1 wEXIT was worth less than before
    uint256 public reserveBreaches; // sales that left more than 80% of the vault in BENQI's queue
    uint256 public payoutMismatches; // sales that paid the seller something other than the quote
    uint256 public refusedValidSales; // refused sales within maxSaleAvaxValue()
    uint256 public unexpectedRefusals; // refused sales whose error is not one of the vault's limits
    uint256 public collectValueChanges; // collects that changed totalAssets()

    constructor(ExitVault vault_, MockStakedAvax sAvax_, WAVAXMock wavax_) {
        vault = vault_;
        sAvax = sAvax_;
        wavax = wavax_;
        seller = makeAddr("seller");
        depositors = [makeAddr("depositor 1"), makeAddr("depositor 2"), makeAddr("depositor 3")];
        currentTime = block.timestamp;
    }

    modifier step() {
        vm.warp(currentTime);
        _;
        uint256 price = vault.convertToAssets(1e24); // 1 wEXIT (24 decimals)
        if (price < lastSharePrice) ++sharePriceDrops;
        lastSharePrice = price;
    }

    function deposit(uint256 who, uint256 assets) external step {
        address d = depositors[who % 3];
        assets = bound(assets, 0.001 ether, 100 ether);
        vm.deal(d, assets);
        vm.startPrank(d);
        wavax.deposit{value: assets}();
        wavax.approve(address(vault), assets);
        vault.deposit(assets, d);
        vm.stopPrank();
        deposited += assets;
    }

    function withdraw(uint256 who, uint256 assets) external step {
        address d = depositors[who % 3];
        uint256 max = vault.maxWithdraw(d);
        if (max == 0) return;
        assets = bound(assets, 1, max);
        vm.prank(d);
        vault.withdraw(assets, d, d);
        withdrawn += assets;
    }

    function redeem(uint256 who, uint256 shares) external step {
        address d = depositors[who % 3];
        uint256 max = vault.maxRedeem(d);
        if (max == 0) return;
        shares = bound(shares, 1, max);
        vm.prank(d);
        withdrawn += vault.redeem(shares, d, d);
    }

    /// @dev Tries a sale of any size, from the minimum to twice the vault's liquid assets. A sale within
    ///      `maxSaleAvaxValue()` must pass; a larger one may pass, or be refused with one of the vault's limit errors
    ///      only. The seller stakes AVAX in the mock (1:1) and offers all of the new sAVAX, with the quote as minimum.
    function sell(uint256 value) external step {
        uint256 maxValue = vault.maxSaleAvaxValue();
        value = bound(value, vault.minSaleAvax(), 2 * vault.liquidAssets() + 1 ether);
        vm.deal(seller, value);
        vm.startPrank(seller);
        uint256 shares = sAvax.submit{value: value}();
        (uint256 avaxValue, uint256 fee, uint256 quoted) = vault.quoteSell(shares);
        sAvax.approve(address(vault), shares);
        try vault.sellSAvax(shares, quoted) returns (uint256 paid) {
            sold += avaxValue;
            fees += fee;
            if (paid != quoted || seller.balance != quoted) ++payoutMismatches;
            if (vault.queuedAssets() * 10_000 > vault.maxUtilizationBps() * vault.totalAssets()) ++reserveBreaches;
        } catch (bytes memory reason) {
            // a refused seller keeps the sAVAX; the mock pays no rewards, so its rate stays 1:1
            if (value <= maxValue) ++refusedValidSales;
            if (!_isLimitError(bytes4(reason))) ++unexpectedRefusals;
        }
        vm.stopPrank();
    }

    /// @dev Up to 400 seconds: the mock's requests mature after 180.
    function warp(uint256 secondsAhead) external step {
        currentTime += bound(secondsAhead, 0, 400);
        vm.warp(currentTime);
    }

    function collect() external step {
        uint256 before = vault.totalAssets();
        collected += vault.collect();
        if (vault.totalAssets() != before) ++collectValueChanges;
    }

    function _isLimitError(bytes4 selector) private pure returns (bool) {
        return selector == ExitVault.TooManyOpenRequests.selector
            || selector == ExitVault.InsufficientLiquidity.selector || selector == ExitVault.SaleTooLarge.selector
            || selector == ExitVault.UtilizationCapExceeded.selector;
    }
}

/// @notice Rules that hold after any sequence of steps, checked on the declared mock (no RPC needed). Runs, depth and
///         fail_on_revert are set in foundry.toml under [invariant].
contract ExitVaultInvariantTest is Test {
    WAVAXMock internal wavax;
    MockStakedAvax internal sAvax;
    ExitVault internal vault;
    VaultHandler internal handler;

    function setUp() public {
        wavax = new WAVAXMock();
        sAvax = new MockStakedAvax();
        // The Fuji deployment's parameters, except the open-request cap: 5 instead of 30, so that random sequences
        // reach it.
        vault = new ExitVault(IWAVAX(address(wavax)), IStakedAvax(address(sAvax)), 1200, 20, 5000, 8000, 5, 0.001 ether);
        handler = new VaultHandler(vault, sAvax, wavax);

        bytes4[] memory selectors = new bytes4[](6);
        selectors[0] = VaultHandler.deposit.selector;
        selectors[1] = VaultHandler.withdraw.selector;
        selectors[2] = VaultHandler.redeem.selector;
        selectors[3] = VaultHandler.sell.selector;
        selectors[4] = VaultHandler.warp.selector;
        selectors[5] = VaultHandler.collect.selector;
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
        targetContract(address(handler));
    }

    /// @notice No deposit, withdrawal, sale, collect or wait lowers what 1 wEXIT is worth.
    function invariant_sharePriceNeverFalls() public view {
        assertEq(handler.sharePriceDrops(), 0);
    }

    /// @notice After every sale, at least 20% of the vault's assets are liquid.
    function invariant_everySaleLeaves20PercentLiquid() public view {
        assertEq(handler.reserveBreaches(), 0);
    }

    /// @notice Every sale pays the seller exactly the quoted payout, in native AVAX, in the same transaction.
    function invariant_everySalePaysTheQuote() public view {
        assertEq(handler.payoutMismatches(), 0);
    }

    /// @notice A sale within the maximum the vault shows (maxSaleAvaxValue) always passes; any other sale is refused
    ///         only by one of the vault's limits (open requests, liquidity, 50% sale cap, 80% utilization cap).
    function invariant_salesFailOnlyOnALimit() public view {
        assertEq(handler.refusedValidSales(), 0);
        assertEq(handler.unexpectedRefusals(), 0);
    }

    /// @notice collect() only moves AVAX from BENQI's queue into the vault; totalAssets() stays the same.
    function invariant_collectKeepsTotalAssets() public view {
        assertEq(handler.collectValueChanges(), 0);
    }

    /// @notice Every wei is accounted for: totalAssets() is what depositors paid in, plus the fees, minus what they took
    ///         out; BENQI's queue holds exactly what was sold and not yet collected; the vault keeps no sAVAX and never
    ///         has more open requests than its cap.
    function invariant_everyWeiIsAccountedFor() public view {
        assertEq(vault.totalAssets(), handler.deposited() + handler.fees() - handler.withdrawn());
        assertEq(vault.queuedAssets(), handler.sold() - handler.collected());
        assertEq(sAvax.balanceOf(address(vault)), 0);
        assertLe(sAvax.getUnlockRequestCount(address(vault)), vault.maxOpenRequests());
    }
}
