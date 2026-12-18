# 第 6 章 意图、求解器与 2026 的 MEV 格局

卷十三讲过 intents 与 chain abstraction 的基础，卷七讲过 MEV 与区块构建。这一章把两条线并到一起，看 2026 年的真实格局：用户签的是意图，竞争执行权的是求解器与订单流拍卖，而主网的区块构建正在从 MEV-Boost 向测试网中的 ePBS 演进。

## 本章要解决什么

本章解决三个问题：intent 与 transaction 的本质差别是什么，报价、拍卖、求解与结算如何组成完整链路；OFA、私有 mempool、MEV-Boost 怎样分配订单流价值；Glamsterdam 的 ePBS 目前到哪一步、对钱包、前端和协议设计意味着什么。

## 读完后你应该会什么

- 画出从用户意图到链上结算的完整流程，并列出失败与退款路径
- 区分 solver、relayer、filler、auction 与 settlement 的职责
- 解释 OFA、私有 mempool、MEV-Boost 与 ePBS 各自解决什么问题、保留什么信任假设

## 本章核心概念

- **Intent（意图）**：用户签名声明期望结果与约束（输入输出、最小数量、截止时间等），把具体执行路径交给求解器决定。
- **Solver（求解器）**：为意图寻找路径、报价、承担库存与失败风险并完成成交的角色，通常与 relayer、filler 分工。
- **拍卖（Auction／OFA）**：把订单或订单流交给多个 solver／searcher 竞价，决定谁获得执行权以及收益如何分配的机制。
- **结算层（Settlement）**：验证 solver 履约、完成资产划转、处理过期退款与惩罚的链上合约或协议。
- **MEV-Boost**：PoS 以太坊中验证者通过中继向 builder 购买区块的市场机制；截至 2026-12 仍是主网常见通道，具体份额需查最新数据。
- **ePBS（EIP-7732）**：把提议者与构建者分离写进共识协议，引入 builder 与 Payload Timeliness Committee；Glamsterdam 测试网已激活，主网目标 2027-01-26，截至 2026-12-17 尚未上主网。

## 本章目录

1. [主文：从签名意图到区块构建，订单流去了哪里](./intents-solvers-and-mev) ｜ [练习题](./exercises) ｜ [项目实践](./practice)
2. [延伸阅读](./reading) ｜ [参考答案](./solutions)

## 练习与实践入口

先读主文，再用 [练习题](./exercises) 检查你对 intent 架构、OFA 与 ePBS 现状的理解；[项目实践](./practice) 会带你实现一个带 mock solver 的最小 intent 前端状态机与签名校验。

## 延伸阅读入口

[延伸阅读](./reading) 收录了 ERC-7683、EIP-712、EIP-7732、MEV-Boost 仓库、Flashbots 文档、CoW Protocol 与 UniswapX 等入口；链上规范以 ethereum/EIPs 与 execution-specs 为准。
