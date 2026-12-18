# 第 2 章练习题

## 概念题

1. Sequencer、Batcher、Proposer、Challenger 在 OP Stack 里分别由哪些组件承担？
2. Arbitrum Nitro 的 Batch poster 和 Validator 分别向 L1 提交什么？两者可以混淆吗？
3. zk 系里的 Prover 与 L1 验证合约各自负责什么？为什么说证明者也构成信任面？
4. 什么是「推导（Derivation）」？为什么 L2 节点需要从 L1 数据重建 L2 链？

## 分析题

1. 用户在 OP Stack 链上看到交易已成功，但官方桥提现迟迟不能 finalize。请按架构列出可能卡住的环节。
2. 某 L2 的排序者停机两小时。请分别说明：L2 区块会不会继续产生？用户能否绕过排序者？这取决于架构里的哪些组件？
3. Base 复用 OP Stack 带来了哪些好处和哪些共同风险？请各写两条。
4. zkSync、Starknet、Scroll 在「EVM 兼容程度」上做了不同取舍。请说明这种取舍会怎样影响合约迁移和证明成本。

## 代码题

1. 写一个 TypeScript 类型 `RollupRoles`，包含 sequencer、batcher、proposer、challenger、l1Bridge、l1Portal、proofSystem 七个字段，并填入 OP Stack 与 Arbitrum Nitro 的对应实现。
2. 用 RPC 或区块浏览器读取一条 OP Stack 链最近的 L2 区块，再找到同期发布到 L1 的 batch 交易，记录两者的时间差。
3. 写一段伪代码，说明如何从 L1 上一笔 batch 交易的数据推导出一批 L2 交易（只需描述输入、解压/解码、校验三个步骤）。
