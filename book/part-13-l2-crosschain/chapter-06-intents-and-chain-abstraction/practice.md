# 第 6 章项目实践

## 实践目标

从零设计并实现一个最小可验证的 intent 前端流程：定义订单结构、签名数据、状态机和失败路径，并用本地测试或 mock solver 验证「过期、退款、部分成交」等场景。

## 操作步骤

1. 定义订单：写一个 TypeScript 类型 `IntentOrder`，至少包含输入资产与数量、输出资产与最小数量、源链、目标链、收款人、截止时间、nonce、允许部分成交的标志。
2. 设计签名数据：用 EIP-712 的 `domain`（name、version、chainId、verifyingContract）和 `types` 描述订单，说明每个字段为什么要被签名覆盖。
3. 写一个状态机：列出 `idle → quoted → signed → submitted → open → filling → filled`，以及 `expired`、`cancelled`、`refunded`、`partially_filled` 等分支；每个状态写明进入条件和 UI 展示。
4. 用 mock solver 模拟三种结果：
   - 正常成交：返回目标链成交交易哈希；
   - 超时未成交：订单过期后触发取消/退款路径；
   - 部分成交：显示已成交比例与剩余数量。
5. 写一个校验函数：检查签名者、chainId、deadline、nonce 是否已使用、最小输出是否满足，并给出单元测试或手测用例。
6. 可选进阶：用 Anvil 启动两条本地链的 fork，部署一个最小结算合约并在两条链上模拟「目标链先垫付、源链后结算」的流程。
7. 写一段前端文案，向用户解释「你签的是什么」「资金什么时候动」「失败怎么办」。

## 交付物

1. `IntentOrder` 类型定义与 EIP-712 签名结构说明。
2. 一个可运行的 reducer 或状态机代码（含至少 6 个状态与 3 条失败路径）。
3. mock solver 的三种场景测试结果（正常、过期、部分成交）。
4. 一段面向用户的签名说明与风险提示文案。
