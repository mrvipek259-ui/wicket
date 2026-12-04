// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test, console} from "forge-std/Test.sol";
import {ExitVault} from "../src/ExitVault.sol";
import {MockStakedAvax} from "../src/MockStakedAvax.sol";
import {IStakedAvax} from "../src/interfaces/IStakedAvax.sol";
import {IWAVAX} from "../src/interfaces/IWAVAX.sol";
import {WAVAXMock} from "./utils/WAVAXMock.sol";

/// @notice Worst-case gas with the vault's open-request slots full, on the Fuji mock.
///         Storage is marked cold (vm.cool) before each measurement, as in a fresh transaction.
contract ExitVaultGasTest is Test {
    /// @dev The value Deploy.s.sol uses. Limits: collect() < 3,000,000 gas and totalAssets() < 1,000,000 gas.
    uint256 internal constant MAX_OPEN_REQUESTS = 30;
    uint256 internal constant COLLECT_LIMIT = 3_000_000;
    uint256 internal constant TOTAL_ASSETS_LIMIT = 1_000_000;

    WAVAXMock internal wavax;
    MockStakedAvax internal sAvax;
    address internal lp = makeAddr("lp");
    address internal seller = makeAddr("seller");

    struct Gas {
        uint256 totalAssets;
        uint256 sellAtLastSlot;
        uint256 deposit;
        uint256 withdraw;
        uint256 collectNothingMatured;
        uint256 collectAllPaid;
    }

    function _vaultWith(uint256 maxOpen, uint256 openRequests) internal returns (ExitVault vault) {
        wavax = new WAVAXMock();
        sAvax = new MockStakedAvax();
        vault = new ExitVault(
            IWAVAX(address(wavax)), IStakedAvax(address(sAvax)), 1200, 20, 5000, 8000, maxOpen, 0.001 ether
        );
        vm.deal(lp, 20_000 ether);
        vm.startPrank(lp);
        wavax.deposit{value: 20_000 ether}();
        wavax.approve(address(vault), type(uint256).max);
        vault.deposit(10_000 ether, lp);
        vm.stopPrank();

        vm.deal(seller, maxOpen * 1 ether);
        vm.startPrank(seller);
        sAvax.submit{value: maxOpen * 1 ether}();
        sAvax.approve(address(vault), type(uint256).max);
        for (uint256 i; i < openRequests; ++i) {
            vault.sellSAvax(1 ether, 0);
        }
        vm.stopPrank();
    }

    function _cool(ExitVault vault) internal {
        vm.cool(address(vault));
        vm.cool(address(sAvax));
        vm.cool(address(wavax));
    }

    function _measure(uint256 n) internal returns (Gas memory g) {
        ExitVault vault = _vaultWith(n, n - 1);
        uint256 start;

        _cool(vault);
        vm.prank(seller);
        start = gasleft();
        vault.sellSAvax(1 ether, 0); // the last free slot: the most expensive sale
        g.sellAtLastSlot = start - gasleft();
        assertEq(vault.openRequests().length, n);

        _cool(vault);
        start = gasleft();
        vault.totalAssets();
        g.totalAssets = start - gasleft();

        _cool(vault);
        vm.prank(lp);
        start = gasleft();
        vault.deposit(1 ether, lp);
        g.deposit = start - gasleft();

        _cool(vault);
        vm.prank(lp);
        start = gasleft();
        vault.withdraw(1 ether, lp, lp);
        g.withdraw = start - gasleft();

        _cool(vault);
        start = gasleft();
        assertEq(vault.collect(), 0);
        g.collectNothingMatured = start - gasleft();

        vm.warp(block.timestamp + 180);
        _cool(vault);
        start = gasleft();
        uint256 received = vault.collect();
        g.collectAllPaid = start - gasleft();
        assertEq(received, n * 1 ether, "every request paid in one collect");
    }

    function _log(uint256 n, Gas memory g) internal pure {
        console.log("open requests", n);
        console.log("  totalAssets()        ", g.totalAssets);
        console.log("  sellSAvax (last slot)", g.sellAtLastSlot);
        console.log("  deposit              ", g.deposit);
        console.log("  withdraw             ", g.withdraw);
        console.log("  collect (none due)   ", g.collectNothingMatured);
        console.log("  collect (all paid)   ", g.collectAllPaid);
    }

    function test_gas_worstCase_atMaxOpenRequests() public {
        Gas memory g = _measure(MAX_OPEN_REQUESTS);
        _log(MAX_OPEN_REQUESTS, g);
        assertLt(g.collectAllPaid, COLLECT_LIMIT, "collect() worst case");
        assertLt(g.totalAssets, TOTAL_ASSETS_LIMIT, "totalAssets() worst case");
    }

    /// @dev Run with -vv to see how gas grows with the number of open requests.
    function test_gas_scaling() public {
        uint256[4] memory ns = [uint256(10), 30, 50, 70];
        for (uint256 i; i < ns.length; ++i) {
            uint256 snap = vm.snapshotState();
            _log(ns[i], _measure(ns[i]));
            vm.revertToState(snap);
        }
    }
}
