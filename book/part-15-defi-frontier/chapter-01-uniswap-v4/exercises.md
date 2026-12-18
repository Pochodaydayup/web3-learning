# 第 1 章练习题

## 概念题

1. V4 的 singleton `PoolManager` 与 V3“一个池子一个合约”相比，部署成本、查询方式和信任边界各发生了什么变化？
2. 什么是 `PoolKey` 和 `PoolId`？为什么只凭“token0、token1、fee”不足以确定一个 V4 池子？
3. Hooks 的权限位解决什么问题？它能不能保证 Hook 合约本身安全？为什么？
4. Flash Accounting 中的 delta 是什么？为什么 `unlock` 结束前所有 delta 必须归零？

## 分析题

1. 某前端沿用 V3 逻辑，用 Factory 的 `getPool(tokenA, tokenB, fee)` 去查 V4 池子，结果查不到或查错。请列出至少三个可能原因和修复步骤。
2. 一个 ETH／USDC 池挂了 `beforeSwap` Hook，前端报价时直接用 V3 公式计算，成交时却出现明显偏差。请分析可能原因，并说明报价器应如何调整。
3. 集成方在 `unlockCallback` 里执行 swap 后收到 `CurrencyNotSettled` 回滚。请按 Flash Accounting 的步骤定位问题，并给出两种常见修复方式。
4. 用户在 V4 上 swap 后，钱包里的 USDC 没有增加，但界面显示交易成功。请解释可能发生了什么，以及前端应如何展示这种余额。

## 代码题

1. 用 TypeScript 定义 `PoolKey` 类型（包含 `currency0`、`currency1`、`fee`、`tickSpacing`、`hooks`），并写出用 viem 计算 `PoolId` 的伪代码。
2. 写一段 `unlockCallback` 伪代码：完成一次 ETH→USDC swap，调用 `settle` 与 `take`，并在回调结束时说明如何确认 delta 归零。
3. 写一个 Hook 风险检查函数或检查清单：输入 Hook 地址、权限位、是否可升级、是否审计、是否收费，输出风险等级和至少三条理由。
