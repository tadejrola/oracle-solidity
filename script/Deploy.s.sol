// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {OracleCoordinator} from "../src/OracleCoordinator.sol";

/// @notice Deploys an OracleCoordinator.
///
///   OWNER=0x... REPORTERS=0xabc...,0xdef... \
///   forge script script/Deploy.s.sol --rpc-url $RPC_URL --account deployer --broadcast
///
/// OWNER defaults to the broadcasting account; REPORTERS may be empty and set later with `setReporter`.
contract Deploy is Script {
    function run() external returns (OracleCoordinator coordinator) {
        address owner = vm.envOr("OWNER", msg.sender);
        address[] memory reporters = vm.envOr("REPORTERS", ",", new address[](0));

        vm.startBroadcast();
        coordinator = new OracleCoordinator(owner, reporters);
        vm.stopBroadcast();

        console.log("OracleCoordinator:", address(coordinator));
        console.log("Owner:", owner);
        console.log("Reporters:", reporters.length);
    }
}
