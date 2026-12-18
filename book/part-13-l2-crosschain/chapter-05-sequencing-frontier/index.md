# 第 5 章 排序权前沿：Based Rollup、Preconfirmation 与共享排序

排序权决定了「谁先谁后」，也决定了 MEV、抗审查和用户体验。本章看当前 L2 排序的中心化问题，以及 based rollup、preconfirmation、共享排序和 ePBS 这几条正在演进的方向。

## 本章要解决什么

本章解决「排序权为什么值钱、现在谁握着它、未来可能怎么变」这个问题，并帮你分清哪些方案已经在主网运行、哪些还在测试网或研究阶段。

## 读完后你应该会什么

- 解释排序权的价值和中心化 sequencer 的风险
- 说出 based rollup 如何把排序交回 L1，以及它的收益与代价，并区分 preconfirmation 的「承诺」与最终性
- 说清共享排序与 ePBS 各自解决什么，并准确描述当前状态

## 本章核心概念

- **排序权（Sequencing）**：决定交易进入区块的先后顺序的权力，直接影响 MEV 与抗审查。
- **Based Rollup**：把 L2 排序交给 L1 的 proposer 或区块构建流程的 Rollup 设计。
- **Preconfirmation（预确认）**：排序方在交易真正上链前签发的纳入或顺序承诺，不是最终性。
- **共享排序（Shared Sequencing）**：多条 Rollup 共用一套排序者或排序市场，以支持跨 Rollup 的原子排序。
- **ePBS**：EIP-7732 提出的协议内 proposer-builder 分离，改变 L1 的区块构建流程。
- **逃生通道（Escape Hatch）**：排序者停机或审查时，用户绕过它把交易送上链的机制。

## 本章目录

1. [排序权前沿：从 based rollup 到 ePBS](./sequencing-frontier) ｜ [练习题](./exercises)
2. [项目实践](./practice) ｜ [延伸阅读](./reading) ｜ [参考答案](./solutions)

## 练习与实践入口

读主文时打开你常用的 L2 文档，确认它当前的排序者是谁、有没有逃生通道、是否有去中心化排序计划。实践会要求你比较三条链的排序模型并写一份需求矩阵。

## 延伸阅读入口

延伸阅读包含 EIP-7732、以太坊共识规范、ethresear.ch、Taiko、Espresso、Astria、EigenLayer 与 Flashbots 的文档和仓库入口。
