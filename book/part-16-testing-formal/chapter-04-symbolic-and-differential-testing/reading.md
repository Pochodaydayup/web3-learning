# 第 4 章延伸阅读

## 必读

- [Halmos 官方仓库](https://github.com/a16z/halmos)：符号测试入门、`check_` 函数写法、循环与外部调用的限制说明，先跑通一个等价性检查示例。
- [Foundry Book：Fuzz Testing](https://book.getfoundry.sh/forge/fuzz-testing)：复习 `bound`、`vm.assume`、反例缩小与失败缓存，差分 fuzz 的写法建立在这些机制之上。
- [OpenZeppelin Upgrades Plugins 文档](https://docs.openzeppelin.com/upgrades-plugins/)：代理升级的存储布局兼容性、初始化与升级校验思路，动手前先读。

## 进阶

- [openzeppelin-foundry-upgrades 仓库](https://github.com/OpenZeppelin/openzeppelin-foundry-upgrades)：Foundry 项目的升级校验工具与示例，具体 API 以仓库文档为准。
- [Foundry Book：Invariant Testing](https://book.getfoundry.sh/forge/invariant-testing)：把等价性写成不变量时的配置、handler 与目标合约用法。
- [hevm 仓库](https://github.com/ethereum/hevm)：EVM 符号执行与等价性检查工具，适合对比不同符号执行实现的思路。
- [Foundry 仓库](https://github.com/foundry-rs/foundry)：查阅 fork、snapshot、storage layout 检查等功能的当前实现与命令行行为。

## 实战

- [Ethereum Execution Specs](https://github.com/ethereum/execution-specs)：执行层规范与各 fork 定义，理解「规范实现 vs 客户端实现」的差分验证背景。
- [ethereum/tests](https://github.com/ethereum/tests)：官方测试用例集合，观察真实项目如何组织跨实现的共识与状态测试。
- [go-ethereum](https://github.com/ethereum/go-ethereum)：主流执行客户端实现，可对照 execution-specs 阅读，理解跨实现差分测试的价值。
- [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts)：挑一个标准合约或库函数，为它写一条新旧实现差分测试，并记录观察范围和允许差异。
