// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {stdJson} from "forge-std/StdJson.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {RiskPool} from "../src/RiskPool.sol";
import {OracleManager} from "../src/OracleManager.sol";

/// @notice Mints TEST USDC to the broadcaster, seeds the pool with 100,000 and registers a demo event
///         (flight delay, starts in 2 days). Reads addresses from deployments/<chainid>.json.
contract Seed is Script {
    using stdJson for string;

    function run() external {
        string memory j = vm.readFile(string.concat("../deployments/", vm.toString(block.chainid), ".json"));
        MockUSDC usdc = MockUSDC(j.readAddress(".usdc"));
        RiskPool pool = RiskPool(j.readAddress(".pool"));
        OracleManager oracle = OracleManager(j.readAddress(".oracle"));

        vm.startBroadcast();
        (, address me,) = vm.readCallers();
        usdc.mint(me, 1_000_000e6);
        usdc.approve(address(pool), type(uint256).max);
        pool.deposit(100_000e6, me);
        bytes32 ev = keccak256("FLIGHT-KE123-2026-12-24");
        oracle.registerEvent(ev, uint64(block.timestamp + 2 days), uint64(block.timestamp + 3 days));
        vm.stopBroadcast();
        console2.log("Seeded pool with 100,000 TEST USDC; demo event id:");
        console2.logBytes32(ev);
    }
}
