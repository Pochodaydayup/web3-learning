# 第 1 章延伸阅读

## 必读

- [Ethereum 开发者文档：Layer 2 与扩容](https://ethereum.org/en/developers/docs/scaling/)：把 Rollup、Validium、Sidechain 放在同一张概念地图里。
- [L2Beat：Scaling Summary](https://l2beat.com/scaling/summary)：用统一的指标对比各条 L2 的类别、TVL 与风险阶段。
- [EIP-4844：Proto-Danksharding](https://eips.ethereum.org/EIPS/eip-4844)：blob 交易与 blob 费用市场的原始规范，理解 L2 数据费变化的起点。
- [EIP-7594：PeerDAS](https://eips.ethereum.org/EIPS/eip-7594)：Fusaka 上线的数据可用性抽样机制，解释「节点不必下载全部 blob」。
- [EIP-7892：Blob Parameter Only 分叉](https://eips.ethereum.org/EIPS/eip-7892)：只调整 blob 参数、不必做完整硬分叉的机制。
- [EIP-7918：Blob 基础费下限](https://eips.ethereum.org/EIPS/eip-7918)：把 blob base fee 与执行成本挂钩，避免价格无限跌到 1 wei。

## 进阶

- [Ethereum Roadmap](https://ethereum.org/en/roadmap/)：从 Surge 等阶段理解「以 Rollup 为中心」在路线图里的位置。
- [L2Beat：Risk Analysis](https://l2beat.com/scaling/risk)：学习如何按证明系统、升级权限、逃生通道等维度评估一条 L2。
- [Optimism Specs](https://specs.optimism.io/)：以 OP Stack 为例，看官方规范怎样描述数据发布与结算。
- [Arbitrum Nitro 文档](https://docs.arbitrum.io/)：对照理解 Optimistic Rollup 的批处理、验证与欺诈证明设计。

## 实战

- [Ethereum 开发者文档：数据可用性](https://ethereum.org/en/developers/docs/data-availability/)：理解 blob 与数据可用性在 Rollup 成本和安全中的位置。
- [Ethereum 开发者文档：Optimistic Rollups](https://ethereum.org/en/developers/docs/scaling/optimistic-rollups/)：对照主文，写一页自己的「挑战窗口」说明。
- [Ethereum 开发者文档：ZK Rollups](https://ethereum.org/en/developers/docs/scaling/zk-rollups/)：对照主文，整理有效性证明的收益与代价。
