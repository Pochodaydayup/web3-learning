# 第 1 章 Uniswap V4：Singleton、Hooks 与 Flash Accounting

Uniswap V4 不是“换一套 AMM 公式”，而是把池子的组织方式、结算方式和扩展方式重做了一遍。这一章带你看清这三处变化各自解决了什么问题。

## 本章要解决什么

本章解决三个问题：V4 为什么要把所有池子收进一个 `PoolManager`；Hooks 把哪些生命周期节点变成了可编程扩展点；Flash Accounting 和 Native ETH／ERC-6909 怎样改变一笔 swap 的结算过程。

## 读完后你应该会什么

- 用 `PoolKey` 与 `PoolId` 描述一个池子，并解释它和 V3 独立池合约的差异
- 说出 Hooks 的回调时机、权限绑定方式和主要风险
- 解释 unlock／回调／delta／settle／take 的 Flash Accounting 闭环

## 本章核心概念

- **Singleton PoolManager**：用一个合约统一管理所有 V4 池子的状态与资产结算，池子由 `PoolKey` 标识。
- **Hook**：在初始化、加减流动性、swap 等生命周期节点被回调的合约，用来扩展费率、曲线和订单逻辑。
- **Flash Accounting**：在同一次 `unlock` 内先累计应收应付 delta，最后统一结算并要求净额归零的记账方式。
- **ERC-6909 Claims**：PoolManager 内部表示多币种认领余额的标准，可先持有 claim、之后再提取或结算。
- **Dynamic Fee**：由 Hook 在 swap 时动态决定 LP 费率的机制，具体权限与返回值以 v4-core 接口为准。

## 本章目录

1. [主文：Singleton、Hooks 与 Flash Accounting](./uniswap-v4-hooks-and-singleton) ｜ [练习题](./exercises) ｜ [项目实践](./practice)
2. [延伸阅读](./reading) ｜ [参考答案](./solutions)

## 练习与实践入口

先读主文建立 V4 的最小模型，再完成 [练习题](./exercises)；[项目实践](./practice) 会带你在本地用 v4-core 走一遍初始化池子、挂 Hook、swap 与结算。

## 延伸阅读入口

[延伸阅读](./reading) 收录了 Uniswap V4 官方文档、v4-core／v4-periphery 仓库、EIP-1153 与 ERC-6909 等原文入口。
