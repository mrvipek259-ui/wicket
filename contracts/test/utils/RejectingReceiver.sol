// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @notice Test helper: a contract that refuses native AVAX and can forward arbitrary calls.
contract RejectingReceiver {
    function exec(address target, uint256 value, bytes calldata data) external payable returns (bytes memory) {
        (bool ok, bytes memory ret) = target.call{value: value}(data);
        if (!ok) {
            assembly {
                revert(add(ret, 32), mload(ret))
            }
        }
        return ret;
    }
}
