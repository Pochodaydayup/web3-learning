# 第 5 章练习题参考答案

## 概念题

1. 排序权决定交易进入区块的先后顺序。链上状态对顺序敏感，谁排在前面谁就能优先成交、套利、触发清算或避免被插队，因此排序权可以转化为优先费和 MEV 收入，也带来控制和审查能力。
2. Based rollup 把 L2 的排序交给 L1 的 proposer/block builder 体系：L1 构建区块时一并决定 L2 交易的顺序，L2 节点从 L1 数据推导 L2 链。排序职责没有被消灭，而是从 L2 运营方转移到了 L1 的排序体系。
3. 预确认是排序方在交易真正上链前签发的承诺（纳入、顺序或状态），它可以提供亚秒级反馈，但之后仍可能遇到 L1 重组、L2 批次延迟或承诺违背；最终性需要 L1/L2 的结算与确认。所以预确认不是结算，前端不能把它显示成「已最终确定」。
4. 共享排序让多条 Rollup 共用一个排序者网络或排序市场，使跨 Rollup 交易可以原子排序、共享 MEV 与流动性，并降低小 Rollup 的排序成本。
   它引入的新信任包括：共享排序网络的共识与活性、其治理与抵押罚没规则、网络停摆对多条链的连带影响，以及 MEV 价值分配的变化。

## 分析题

1. 至少三种风险与缓解：
   - 停机：sequencer 宕机导致 L2 停止出块，缓解靠备用排序者、去中心化排序路线图与通过 L1 的逃生通道；
   - 审查：sequencer 拒绝或延迟特定交易，缓解靠 L1 强制交易（OP Stack deposit、Arbitrum DelayedInbox 等）与透明的排序规则；
   - MEV 集中 / 插队：排序价值被运营方获取，缓解靠公平排序、预确认约束、拍卖机制或基于 L1 的排序；
   - 升级与治理风险：运营方可升级合约或修改规则，缓解靠多签、时间锁、安全委员会与治理透明度。
2. Based rollup 的节奏绑定 L1 的 12 秒 slot，没有额外承诺机制时，用户要等下一个 slot 才能得到确认，因此交互显得慢。
   预确认可以改善反馈速度：排序方在交易真正进块前给出可验证的签名承诺，让用户立刻得到「会被纳入/排在某个位置」的信号；但它不能缩短 L1 的 slot，也不能把承诺变成最终性，承诺违背时还需要罚没与回退机制。
3. 这种说法把三个问题混在一起：
   - 排序权归属：based rollup 不是「没有排序者」，而是把排序交给 L1 proposer/builder；如果 L1 的 builder/relay 生态本身集中，审查风险仍然存在；
   - 激励机制：L1 proposer 是否愿意纳入 L2 交易、排序收益如何分配，需要明确设计，否则「based」可能依赖自愿合作或回退；
   - 提案状态：截至 2026-12，based rollup 仍是少数项目的路线，并非行业默认；相关标准化与 ePBS 接口也还在演进，需要标注阶段与来源。
4. 截至 2026-12-17，ePBS（EIP-7732）属于 Glamsterdam 升级：已在 Sepolia（2026-10-06）与 Hoodi（2026-12-15）测试网激活，主网目标 2027-01-26，尚未上主网；当前主网仍主要依赖 MEV-Boost 的 builder→relay→proposer 供应链。
   关系上：ePBS 是 L1 的区块构建协议升级，不是 based rollup 或共享排序；它能为 based preconfirmation 等设计提供协议内的承诺窗口，但不会自动把 L2 排序去中心化或让多条 Rollup 共享排序。

## 代码题

1. 可接受的类型示例：

```ts
type SequencingProfile = {
  name: string;
  sequencerType: "centralized" | "based-l1" | "shared" | "committee";
  whoOrders: string;
  preconfirmation: "none" | "sequencer-receipt" | "signed-preconf";
  forcedInclusion: string;
  escapeHatchDelay: string;
  status: "mainnet" | "testnet" | "research";
  source: string;
};
```

   例如某 OP Stack 链可填：sequencerType=`centralized`，whoOrders=运营方 sequencer，forcedInclusion=L1 deposit 推导，status=`mainnet`，source 填官方文档链接。字段值应基于查阅结果。

2. 参考做法：用 `eth_getBlockByNumber` 读取连续三个 L1 区块的 `timestamp`，相邻差值应约等于 12 秒；再读一条 L2 的连续三个区块时间戳，通常明显更短（例如 2 秒量级，随链而定）。记录具体数值并注明 RPC 与时间。

3. 预确认凭证可包含：promiseType（inclusion / ordering）、txHash 或 payload 哈希、targetChainId、blockNumber 或 slot、deadline、preconfirmer 地址、nonce、签名、罚没/回退规则引用。
   验证者校验：签名者是否为授权预确认者、链 ID 与合约地址是否匹配、nonce 是否未使用、承诺是否在有效期内、承诺内容是否与交易一致、违约时按抵押合约执行罚没。

## 实践验收清单

- [ ] 三条链的排序者、出块时间、逃生通道、MEV 归属都有明确记录与官方来源。
- [ ] 方案状态表准确区分了主网、测试网与提案阶段，尤其 ePBS 没有写成已上主网。
- [ ] 排序路径图清楚标出了用户、排序者（或 L1 proposer/共享网络）与 L1 的关系。
- [ ] 需求矩阵覆盖低延迟、抗审查、跨 Rollup 原子性、MEV 保护、成熟度五项。
- [ ] 选型建议明确写出了至少两条代价或信任取舍，而不是只列优点。
- [ ] 能解释 based rollup 中「排序职责仍在，只是换了承担者」的含义。
- [ ] 引用的文档与数据均标注了查阅日期，没有把旧路线图当成当前事实。
