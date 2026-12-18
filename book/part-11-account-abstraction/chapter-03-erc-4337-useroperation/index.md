# 第 3 章 ERC-4337：UserOperation 与 EntryPoint

## 本章要解决什么

本章解释 ERC-4337 的角色分工：UserOperation 描述什么、EntryPoint 校验和执行什么、Bundler 怎样模拟与打包、Paymaster 怎样代付，以及 Factory 和 Aggregator 在什么位置。

## 读完后你应该会什么

- 说出 UserOperation 的关键字段与签名绑定关系
- 画出从钱包到 EntryPoint 的完整调用顺序
- 区分 Bundler 模拟、验证、执行与结算各阶段
- 解释 Paymaster、Factory、Aggregator 的职责

## 本章核心概念

- **UserOperation**：描述一次智能账户操作的伪交易，包含发送者、nonce、调用数据、gas、代付与签名。
- **EntryPoint**：链上单例入口合约，负责校验 UserOperation、执行调用并结算 gas。
- **Bundler**：链下收集者，模拟并打包 UserOperation，向 EntryPoint 提交普通交易。
- **Paymaster**：在 EntryPoint 有存款、按策略替用户支付或代收 gas 的合约。

## 本章目录

1. [ERC-4337：UserOperation 与 EntryPoint](./erc-4337-useroperation)
2. [练习题](./exercises)
3. [项目实践](./practice)
4. [延伸阅读](./reading)
5. [参考答案](./solutions)

## 练习与实践入口

读完主文后完成 [练习题](./exercises)，再按 [项目实践](./practice) 用 Bundler RPC 走一遍「估算 → 发送 → 查回执」。最后到 [参考答案](./solutions) 核对。

## 延伸阅读入口

[延伸阅读](./reading) 收录 EIP-4337、EntryPoint 参考实现与 Bundler 相关仓库。
