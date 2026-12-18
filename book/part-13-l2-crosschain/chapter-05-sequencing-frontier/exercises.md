# 第 5 章练习题

## 概念题

1. 排序权为什么有价值？它和 MEV 有什么关系？
2. 什么是 based rollup？它把排序权交给了谁？
3. Preconfirmation 和最终性有什么区别？为什么说「预确认不是结算」？
4. 共享排序解决什么问题？它又引入了哪些新的信任假设？

## 分析题

1. 如果一个 L2 只有一个中心化 sequencer，请列出至少三种用户可能遇到的风险，以及每种风险对应的缓解机制。
2. 某 based rollup 把出块时间绑定在 L1 的 12 秒 slot 上，用户抱怨「交互不够快」。请说明它为什么慢，以及 preconfirmation 能改善什么、不能改善什么。
3. 有人宣称「我们已经是 based rollup，所以完全去中心化、没有排序者」。请从排序权归属、激励机制和提案状态三个角度评价这句话。
4. 截至 2026-12，ePBS 的主网状态是什么？它和 based rollup、共享排序分别是什么关系？请避免把测试网内容说成已上线。

## 代码题

1. 写一个 TypeScript 类型 `SequencingProfile`，包含 sequencerType、whoOrders、preconfirmation、forcedInclusion、escapeHatchDelay、status、source，并填写一条你查到的 L2。
2. 用 RPC 读取连续三个 L1 区块的 slot 时间戳，并对比你常用的一条 L2 的区块时间，写出两者数量级差异。
3. 用伪代码写出一个「预确认凭证」应包含的字段（承诺内容、签名者、有效期、目标链、nonce、违约处理），并说明验证者如何校验。
