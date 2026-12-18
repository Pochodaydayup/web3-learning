# 第 1 章延伸阅读

## 必读

- [Foundry Book：Invariant Testing](https://book.getfoundry.sh/forge/invariant-testing)：官方 invariant 测试指南，重点读 handler、targetContract／targetSelector 与配置项说明，具体字段以当前版本文档为准。
- [Foundry Book：Fuzz Testing](https://book.getfoundry.sh/forge/fuzz-testing)：先补齐 fuzz、bound 和 assume 的基础，再读不变量测试会更顺。
- [forge-std 仓库](https://github.com/foundry-rs/forge-std)：`Test`、`StdInvariant`、`StdUtils` 的真实实现，遇到函数签名疑问时直接查源码。

## 进阶

- [Foundry 仓库](https://github.com/foundry-rs/foundry)：查看 invariant fuzzer 的配置、序列缩小与失败缓存实现，理解工具行为边界。
- [Trail of Bits：Building Secure Contracts](https://secure-contracts.com/)：合约安全与属性测试的系统资料入口，可配合不变量设计一起读。
- [Solidity 官方文档：Control Structures](https://docs.soliditylang.org/en/latest/control-structures.html)：重新核对 `require`、`assert` 与 revert 的语义差异，避免写错断言。

## 实战

- [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts)：挑 ERC20 或 ERC4626 相关合约，尝试为总供应量、份额换算写不变量。
- [Damn Vulnerable DeFi](https://www.damnvulnerabledefi.xyz/)：选一题复现攻击路径后，把攻击条件改写成一条不变量或 handler 动作。
- [Building Secure Contracts 仓库](https://github.com/crytic/building-secure-contracts)：Trail of Bits 的安全指南源码仓库，用来对照属性测试、handler 设计与审计检查清单。
