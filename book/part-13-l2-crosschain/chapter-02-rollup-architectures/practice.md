# 第 2 章项目实践

## 实践目标

解剖一条真实 Rollup 的架构：找到它的 L1 合约、链下组件与 L2 系统合约，把官方架构图上的名字对应到区块链浏览器里能查到的地址和交易。

## 操作步骤

1. 选择一条 OP Stack 链（例如 Base 或 OP Mainnet）和一条 Arbitrum Nitro 链（Arbitrum One），再选一条 zk 系链（zkSync Era、Starknet 或 Scroll）。
2. 从官方文档或 L2Beat 找到每条链的 L1 合约地址表，至少记录：
   - 官方桥 / Portal 或 Inbox、Outbox 合约；
   - 状态承诺 / 争议 / 验证相关合约（如 DisputeGameFactory、Rollup、Verifier、ScrollChain）；
   - 系统配置或升级治理合约。
3. 在 L1 区块浏览器上逐个打开合约，确认它有真实交易和余额，记下部署者或代理实现（若可读）。
4. 在 L1 上找一笔该 Rollup 的「数据发布」交易（batch、blob 或状态更新），记录交易哈希、时间、data 大小或 blob 数量。
5. 在 L2 区块浏览器上找一笔同时间段的普通用户交易，比较它的 L2 时间戳与对应 L1 batch 的时间戳。
6. 画一张架构图，至少包含：用户、RPC、Sequencer、Batcher/Batch poster、Proposer/Validator、Challenger/Prover、L1 合约、L2 系统合约。
7. 用一段话总结：这条链的排序、数据发布、状态承诺、验证/挑战分别落在哪个组件上。

## 交付物

1. 一张三链架构对照表（角色 × 链）。
2. 至少六条 L1 合约地址记录，含合约名、地址、所属链、作用。
3. 一张手绘或 Mermaid 架构图，标注数据流与结果流。
4. 一段 150 字以内的架构总结，明确说出「哪些是链下组件、哪些是 L1 合约、哪些是 L2 合约」。
