// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {stdJson} from "forge-std/StdJson.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {RiskPool} from "../src/RiskPool.sol";
import {OracleManager} from "../src/OracleManager.sol";

/// @notice Demo seed (TEST ONLY): mints test USDC to the deployer, seeds the pool with 100,000, pre-funds the demo
///         policyholder wallet (Anvil account #1) with 10,000 so the first purchase works without clicking "Mint",
///         and registers the demo flight event (starts in 2 days). Reads addresses from deployments/<chainid>.json.
contract Seed is Script {
    using stdJson for string;

    address constant DEMO_WALLET = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8; // Anvil account #1 (public test key)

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
        usdc.mint(DEMO_WALLET, 10_000e6);
        bytes32 ev = keccak256("FLIGHT-KE123-2026-12-24");
        oracle.registerEvent(ev, uint64(block.timestamp + 2 days), uint64(block.timestamp + 3 days));
        vm.stopBroadcast();
        console2.log("Seeded pool with 100,000 TEST USDC; funded demo wallet with 10,000; demo event id:");
        console2.logBytes32(ev);
    }
}
