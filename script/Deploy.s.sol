// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {ArisanFactory} from "../src/ArisanFactory.sol";
import {MockUSD8} from "../src/MockUSD8.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @title Deploy ArisanFactory
/// @notice Deploys the factory for a given token address.
/// Usage (Aevum testnet — NEVER commit a private key):
///   export PRIVATE_KEY=<deployer key>            # local env only
///   export TUSD8_ADDRESS=0x456569838f1d43009A91ebA4263147Afd7233483
///   forge script script/Deploy.s.sol:Deploy \
///     --rpc-url https://rpc-test.qday.info --broadcast --legacy
/// Local anvil (deploys MockUSD8 first):
///   export USE_MOCK=true
///   forge script script/Deploy.s.sol:Deploy \
///     --rpc-url http://127.0.0.1:8545 --broadcast
contract Deploy is Script {
    /// @notice Live tUSD8 on the Aevum testnet (6 decimals).
    address public constant LIVE_TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;

    function run() external {
        address token = vm.envOr("TUSD8_ADDRESS", LIVE_TUSD8);
        bool useMock = vm.envOr("USE_MOCK", false);

        vm.startBroadcast();
        if (useMock) {
            // Local only: deploy a mintable mock and use it as the token.
            MockUSD8 mock = new MockUSD8();
            token = address(mock);
            console.log("MockUSD8 deployed at:", token);
        }
        ArisanFactory factory = new ArisanFactory(IERC20(token));
        vm.stopBroadcast();

        console.log("Token used:", token);
        console.log("ArisanFactory deployed at:", address(factory));
        console.log("Set this address in web/config.js as FACTORY_ADDRESS.");
    }
}
