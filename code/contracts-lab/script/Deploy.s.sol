// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {Bank} from "../src/Bank.sol";
import {SimpleERC20} from "../src/SimpleERC20.sol";

/// @notice 最小部署示例：读取私钥，部署 Bank 与一枚初始代币。
/// @dev 运行前设置 PRIVATE_KEY；不要使用持有真实资产的私钥。
contract DeployScript is Script {
    function run() external returns (Bank bank, SimpleERC20 token) {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        vm.startBroadcast(deployerPrivateKey);
        bank = new Bank();
        token = new SimpleERC20(deployer, 1_000_000 ether);
        vm.stopBroadcast();
    }
}
