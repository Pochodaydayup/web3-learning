# 第 6 章 钱包调用 API 与批量调用（EIP-5792）

## 本章要解决什么

本章从前端调用出发，讲清 EIP-5792 的三个核心方法：`wallet_call`、`wallet_getCallsStatus`、`wallet_getCapabilities`，以及原子批处理、状态码、能力发现和降级策略。

## 读完后你应该会什么

- 说清 EIP-5792 与 `eth_sendTransaction` 的区别
- 用三个方法串起「发现能力 → 提交批次 → 轮询状态」的流程
- 区分原子批处理与非原子批处理，并正确处理部分失败
- 在前端正确映射批次 ID、状态码与交易回执

## 本章核心概念

- **`wallet_call`**：请求钱包执行单个或一批调用的方法，返回批次 ID 而不是 tx hash。
- **`wallet_getCallsStatus`**：按批次 ID 查询状态与回执的方法，状态使用数字分段表示。
- **`wallet_getCapabilities`**：按链查询钱包能力的方法，用于发现原子批量、代付等支持情况。
- **原子批处理**：批次内所有调用在同一交易中一起成功或一起回滚。

## 本章目录

1. [钱包调用 API 与批量调用（EIP-5792）](./wallet-call-and-batch)
2. [练习题](./exercises)
3. [项目实践](./practice)
4. [延伸阅读](./reading)
5. [参考答案](./solutions)

## 练习与实践入口

读完主文后完成 [练习题](./exercises)，再按 [项目实践](./practice) 接入一个支持与不支持 EIP-5792 的钱包做对照测试。最后到 [参考答案](./solutions) 核对。

## 延伸阅读入口

[延伸阅读](./reading) 收录 EIP-5792 原文、EIP-1193 与 viem / wagmi 仓库。
