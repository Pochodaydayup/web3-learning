# 第 6 章项目实践

## 实践目标

实现一个最小可验证的 intent 前端原型：定义订单结构、EIP-712 签名数据、订单状态机和 mock solver 流程，覆盖正常成交、部分成交、过期退款与失败分支；同时产出一份签名展示与 MEV 风险披露说明。

## 操作步骤

1. 用 TypeScript 定义 `IntentOrder`，至少包含输入资产与数量、输出资产与最小数量、源链、目标链、收款人、截止时间、nonce、允许部分成交。
2. 定义 EIP-712 的 `domain`（name、version、chainId、verifyingContract）、`types` 和 `message`，说明每个字段为什么必须被签名覆盖。
3. 用 viem（或 ethers）在本地生成一个测试钱包，完成 `signTypedData`，并写一个校验函数验证签名者、chainId、deadline、nonce 与最小输出。
4. 实现订单状态机 reducer：覆盖 `quoted → signed → submitted → open → partially_filled → filled`，以及 `expired`、`cancelled`、`refunded`、`failed`；每个转换绑定明确的触发事件。
5. 写一个 mock solver，支持四种场景：
   - 立即全额成交；
   - 部分成交后剩余成交；
   - 到期未成交进入退款；
   - 提交失败或 solver 拒绝，订单进入 failed 并回到可重试状态。
6. 做一个最小页面或 CLI，把签名前的订单字段翻译成用户能看懂的内容：输入、最小输出、目标链、收款人、截止时间、授权额度、是否允许部分成交。
7. 写一段 OFA／MEV 披露文案：说明订单流会发给谁、是否进入公开 mempool、应用是否获得返点、订单失败如何处理。
8. 核对 EIP-7732 与 Glamsterdam 的当前状态（测试网激活、主网目标 2027-01-26、尚未上主网），把结论和来源写进项目 README，避免把测试网内容写成主网现状。

## 交付物

1. `IntentOrder` 类型、EIP-712 签名结构与校验函数。
2. 可运行的订单状态机与四类 mock solver 场景测试结果。
3. 一页面向用户的签名说明与失败／退款流程。
4. 一份 OFA／MEV 披露文案与 ePBS 状态核对记录（含来源与日期）。
