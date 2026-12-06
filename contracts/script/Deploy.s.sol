// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {AegisTreasury} from "../src/AegisTreasury.sol";
import {PremiumCalculator} from "../src/PremiumCalculator.sol";
import {RiskPool} from "../src/RiskPool.sol";
import {OracleManager} from "../src/OracleManager.sol";
import {PolicyManager} from "../src/PolicyManager.sol";
import {ClaimSettlement} from "../src/ClaimSettlement.sol";
import {Roles, IRiskPool, IOracleManager, IPolicyManager, IPremiumCalculator} from "../src/interfaces/IAegis.sol";

/// @notice Local/testnet deploy. The deployer key comes from the CLI (--private-key / --account), never from source.
///   Local demo:   forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --private-key $ANVIL_KEY
///   Env: USE_TIMELOCK=true  -> PARAM_ADMIN and RESOLVER and DEFAULT_ADMIN go to a TimelockController (delay TIMELOCK_DELAY)
contract Deploy is Script {
    function run() external {
        bool useTimelock = vm.envOr("USE_TIMELOCK", false);
        uint256 delay = vm.envOr("TIMELOCK_DELAY", uint256(3600));
        uint64 disputeWindow = uint64(vm.envOr("DISPUTE_WINDOW", uint256(1 hours)));

        vm.startBroadcast();
        (, address deployer,) = vm.readCallers(); // the actual broadcaster

        MockUSDC usdc = new MockUSDC();
        AegisTreasury treasury = new AegisTreasury(IERC20(address(usdc)), deployer);
        PremiumCalculator calc = new PremiumCalculator(address(treasury));
        OracleManager oracle = new OracleManager(address(treasury), disputeWindow, 1 days);
        RiskPool pool = new RiskPool(IERC20(address(usdc)), address(treasury), IOracleManager(address(oracle)), 8_000, 2_000, 1 days);
        PolicyManager pm = new PolicyManager(
            address(treasury), IERC20(address(usdc)), IRiskPool(address(pool)), IOracleManager(address(oracle)), IPremiumCalculator(address(calc))
        );
        ClaimSettlement cs = new ClaimSettlement(
            address(treasury), IOracleManager(address(oracle)), IRiskPool(address(pool)), IPolicyManager(address(pm))
        );

        // contract roles + one-time wiring
        treasury.grantRole(Roles.PARAM_ADMIN, deployer);
        oracle.setSettlement(address(cs));
        treasury.grantRole(Roles.POLICY_MANAGER, address(pm));
        treasury.grantRole(Roles.SETTLEMENT, address(cs));

        // operator roles (demo: deployer; in a real deployment give each to a distinct key)
        treasury.grantRole(Roles.GUARDIAN, deployer);
        treasury.grantRole(Roles.PRODUCT_ADMIN, deployer);
        treasury.grantRole(Roles.EVENT_ADMIN, deployer);
        treasury.grantRole(Roles.REPORTER, deployer);
        treasury.grantRole(Roles.DISPUTER, deployer);
        treasury.grantRole(Roles.TREASURER, deployer);
        treasury.grantRole(Roles.PARAM_ADMIN, deployer);
        treasury.grantRole(Roles.RESOLVER, deployer);

        // initial configuration (illustrative parameters; see docs/economics/accounting.md)
        calc.setParams(
            1,
            PremiumCalculator.RiskParams({
                probBps: 500,            // 5% modelled probability
                multiplierBps: 13_000,   // 1.30x loading
                feeBps: 1_000,           // 10% protocol fee
                durationBpsPerDay: 100,  // +1% per day of exposure
                minCoverage: 10e6,
                maxCoverage: 1_000e6
            })
        );
        pm.registerProduct(1, "Flight delay > 180 min (SIMULATED)", 1 hours, true);

        if (useTimelock) {
            address[] memory proposers = new address[](1);
            proposers[0] = deployer;
            address[] memory executors = new address[](1);
            executors[0] = address(0); // anyone may execute after delay
            TimelockController tl = new TimelockController(delay, proposers, executors, address(0));
            treasury.grantRole(Roles.PARAM_ADMIN, address(tl));
            treasury.grantRole(Roles.RESOLVER, address(tl));
            treasury.grantRole(treasury.DEFAULT_ADMIN_ROLE(), address(tl));
            treasury.revokeRole(Roles.PARAM_ADMIN, deployer);
            treasury.revokeRole(Roles.RESOLVER, deployer);
            treasury.renounceRole(treasury.DEFAULT_ADMIN_ROLE(), deployer);
            console2.log("TimelockController", address(tl));
        }
        vm.stopBroadcast();

        console2.log("MockUSDC        ", address(usdc));
        console2.log("AegisTreasury   ", address(treasury));
        console2.log("PremiumCalculator", address(calc));
        console2.log("RiskPool        ", address(pool));
        console2.log("OracleManager   ", address(oracle));
        console2.log("PolicyManager   ", address(pm));
        console2.log("ClaimSettlement ", address(cs));

        string memory j = string.concat(
            '{"chainId":', vm.toString(block.chainid),
            ',"usdc":"', vm.toString(address(usdc)),
            '","treasury":"', vm.toString(address(treasury)),
            '","calculator":"', vm.toString(address(calc)),
            '","pool":"', vm.toString(address(pool)),
            '","oracle":"', vm.toString(address(oracle)),
            '","policyManager":"', vm.toString(address(pm)),
            '","settlement":"', vm.toString(address(cs)), '"}'
        );
        vm.writeFile(string.concat("../deployments/", vm.toString(block.chainid), ".json"), j);
    }
}
