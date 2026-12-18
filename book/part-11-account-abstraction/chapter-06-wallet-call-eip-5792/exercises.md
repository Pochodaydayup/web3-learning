# 第 6 章练习题

## 概念题

1. EIP-5792 的 `wallet_call` 返回什么？为什么不能把它传给 `waitForTransactionReceipt`？
2. `wallet_getCapabilities` 解决什么问题？为什么必须按链查询？
3. 原子批处理与非原子批处理的区别是什么？各自由什么底层能力支撑？
4. `wallet_getCallsStatus` 的状态码 100、200、400 或 500 大致代表什么？

## 分析题

1. 某 dApp 用 `wallet_call` 提交「授权 + 兑换」，但钱包只支持非原子批次。会发生什么？前端应如何避免用户停在半成品状态？
2. 某前端把 `wallet_getCapabilities` 的结果缓存在全局对象里，用户切换链后继续使用旧结果。会出现什么问题？如何修正？
3. 用户提交批次后关闭页面，重新打开时状态未知。前端应如何恢复状态，并避免重复执行同一批次？

## 代码题

1. 用 EIP-1193 provider 写一段伪代码：调用 `wallet_getCapabilities`、`wallet_call`，并用退避轮询 `wallet_getCallsStatus`，包含错误处理。
2. 写一个 `mapCallsStatus` 函数，把状态码映射为 UI 状态、是否终态与是否可重试。
3. 写一个降级适配器：钱包不支持 EIP-5792 时，按顺序调用 `eth_sendTransaction`，并记录每一步的 tx hash 与部分成功状态。
