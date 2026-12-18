# 第 2 章 主流 Rollup 架构：OP Stack、Arbitrum Nitro 与 zk 系

上一章建立了四层地图；这一章走进地图内部，看看 OP Stack、Arbitrum Nitro 和 zk 系到底由哪些角色组成。目标不是背名词，而是让你能对照官方架构图，把每个方框认出来。

## 本章要解决什么

本章解决「区块链浏览器里只看到区块和交易，那些排序、批处理、状态提交、挑战和证明的角色都在哪里」这个问题，并用同一套问题去读 OP Stack、Arbitrum Nitro、Base 与 zkSync、Starknet、Scroll 的架构。

## 读完后你应该会什么

- 说清 Sequencer、Batcher、Proposer、Validator、Challenger、Prover 各自负责什么
- 对照 OP Stack 与 Arbitrum Nitro 架构图，指出 L1 合约、L2 系统合约和链下组件的分工
- 说出 zk 系三条路线在 EVM 兼容、证明与排序上的主要差异

## 本章核心概念

- **Sequencer（排序者）**：接收用户交易、决定顺序并产出 L2 区块的角色，通常也是单点。
- **Batcher / Batch poster**：把 L2 交易压缩、批量发布到 L1 的角色，决定数据如何被 L1 记录。
- **Proposer / Validator**：向 L1 提交 L2 状态承诺的角色；在 OP Stack 与 Arbitrum 中名称和流程不同。
- **Challenger**：监控状态承诺、在发现错误时发起挑战并参与欺诈证明的角色。
- **Prover（证明者）**：zk 系中生成有效性证明的角色，证明经由 L1 验证合约确认。
- **推导（Derivation）**：从 L1 上发布的数据重建 L2 状态的过程，是 Rollup 不依赖运营方善意的基础。

## 本章目录

1. [主流 Rollup 架构：从角色到合约](./rollup-architectures) ｜ [练习题](./exercises)
2. [项目实践](./practice) ｜ [延伸阅读](./reading) ｜ [参考答案](./solutions)

## 练习与实践入口

边读主文边打开 OP Stack 规范、Arbitrum Nitro 文档与一条 zk 链的架构页，把同一组角色逐一填进表格。实践会要求你查真实 L1 合约地址并画出架构图。

## 延伸阅读入口

延伸阅读列出 OP Stack 规范、Optimism 与 Nitro 的 GitHub 仓库、Base、zkSync、Starknet、Scroll 的官方文档与代码入口，便于你对照阅读。
