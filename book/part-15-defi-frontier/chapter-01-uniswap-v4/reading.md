# 第 1 章延伸阅读

## 必读

- [Uniswap V4 官方文档总览](https://docs.uniswap.org/contracts/v4/overview)：先读概念与架构，再进入具体合约接口。
- [Uniswap v4-core 仓库](https://github.com/Uniswap/v4-core)：PoolManager、Pool、Hooks、Flash Accounting 的核心实现，读源码从这里开始。
- [Uniswap v4-periphery 仓库](https://github.com/Uniswap/v4-periphery)：Router、Quoter、PositionManager 等外围合约，理解 integrator 如何调用核心。
- [Uniswap 官方博客](https://blog.uniswap.org/)：查 V4 上线、Hooks 与 2026 年生态演进的一手说明，注意文章日期。

## 进阶

- [EIP-1153：Transient Storage](https://eips.ethereum.org/EIPS/eip-1153)：理解 Flash Accounting 为什么能在同一笔交易里低成本维护 delta 账本。
- [ERC-6909：Multi-Token Standard](https://eips.ethereum.org/EIPS/eip-6909)：PoolManager 内部 claim 余额所依赖的标准，重点看多币种余额与授权模型。
- [Uniswap V4 Hooks 概念文档](https://docs.uniswap.org/contracts/v4/concepts/hooks)：回调时机、权限位与 Hook 生命周期的官方说明。
- [Uniswap v4-sdk 仓库](https://github.com/Uniswap/v4-sdk)：从前端和路由视角看 PoolKey、报价与交易构造。

## 实战

- [Universal Router 仓库](https://github.com/Uniswap/universal-router)：看真实 Router 如何编码 V4 swap、结算与多跳路径。
- [Uniswap v4-core 合约目录](https://github.com/Uniswap/v4-core/tree/main/src)：对照 `PoolManager.sol`、`libraries/Hooks.sol`、`libraries/Pool.sol` 读代码，不要从测试开始。
- [Ethereum 开发者文档：EIP-1153 升级说明](https://ethereum.org/en/developers/docs/evm/opcodes/)：查 `TLOAD`／`TSTORE` 的上下文，帮助理解瞬态存储与永久存储的边界。
