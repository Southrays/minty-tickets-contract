// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Script, console2} from "forge-std/Script.sol";
import {MintyTickets} from "../src/MintyTickets.sol";

contract DeployMintyTickets is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address aiSigner = vm.envAddress("AI_SIGNER_ADDRESS");

        vm.startBroadcast(deployerPrivateKey);
        MintyTickets mintyTickets = new MintyTickets(aiSigner);
        vm.stopBroadcast();

        console2.log("Contract:", address(mintyTickets));
        console2.log("AI Signer:", aiSigner);
    }
}
