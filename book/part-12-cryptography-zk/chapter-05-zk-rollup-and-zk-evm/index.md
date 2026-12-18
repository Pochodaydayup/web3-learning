# 第 5 章 zkRollup 与 zkEVM

zkRollup 不是「把 ZK 塞进区块链」那么简单，而是一条由排序、执行、证明、验证和数据可用性组成的流水线。本章带你看清每一环。

## 本章要解决什么

本章要解决三个问题：zkRollup 流水线里各角色分别负责什么；状态提交、提款和 DA 如何共同保证用户资金安全；zkEVM 的 Type 1 到 Type 4 与 Optimistic Rollup 的取舍到底在换什么。

## 读完后你应该会什么

- 画出 zkRollup 从用户交易到 L1 验证的完整流水线
- 解释 sequencer、prover、verifier 与 DA 各自的信任假设
- 区分「软确认」「证明被 L1 接受」「L1 最终性」三层状态
- 比较 zkRollup 与 Optimistic Rollup，并判断 zkEVM 兼容级别

## 本章核心概念

- **Sequencer**：接收交易、排序并产出 L2 区块的角色，通常是中心化的，也是主要信任假设之一。
- **Prover 与 Verifier**：Prover 在链下生成有效性证明；Verifier 是 L1 合约，验证证明并接受新状态根。
- **数据可用性（DA）**：保证 L2 数据对所有人可获取，用户才能重建状态并生成提款证明。
- **zkEVM**：以证明 EVM 执行为目标的虚拟机；Type 1 到 Type 4 表示与以太坊兼容程度的不同取舍。
- **有效性证明与欺诈证明**：zkRollup 用「证明正确」结算，Optimistic Rollup 用「先接受、可挑战」结算。

## 本章目录

- 主文：[zkRollup 与 zkEVM](./zk-rollup-and-zk-evm)
- 练习：[练习题](./exercises) · [项目实践](./practice) · [延伸阅读](./reading) · [参考答案](./solutions)

## 练习与实践入口

先画出证明流水线，再挑一个真实的 zkRollup 或 Optimistic Rollup 对照本章清单做尽调，最后写一页选型与风险判断。

## 延伸阅读入口

必读以太坊官方 zkRollup 与 DA 文档、Vitalik 的 ZK-EVM 分类文章，进阶看 L2BEAT 与 EIP-4844，实战对照 zkSync、Starknet 或 Scroll 的架构文档。
