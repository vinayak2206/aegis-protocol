// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MockUSDC} from "./MockUSDC.sol";

interface ITokenHook {
    function onTokenReceived(uint256 amount) external;
}

/// @notice TEST-ONLY token that calls back into recipient contracts (ERC-777 style).
///         Used by the reentrancy attack test. Never deploy outside tests.
contract MockHookUSDC is MockUSDC {
    function _update(address from, address to, uint256 value) internal override {
        super._update(from, to, value);
        if (to.code.length > 0 && from != address(0)) {
            try ITokenHook(to).onTokenReceived(value) {} catch {}
        }
    }
}
