# 第 4 章延伸阅读

## 必读

- [dYdX 文档](https://docs.dydx.xyz/)：理解链上订单簿永续的订单类型、清算、资金费率与链上架构，是 CLOB 路线的代表样本。
- [GMX 文档](https://docs.gmx.io/)：理解预言机定价、流动性池做对手方的永续与现货模型，以及 LP 风险。
- [dYdX v4-chain 仓库](https://github.com/dydxprotocol/v4-chain)：看订单簿、撮合、清算与协议模块的真实代码结构。
- [GMX Synthetics 仓库](https://github.com/gmx-io/gmx-synthetics)：看池子型永续的仓位、定价、清算与费用实现，适合与卷八的永续模型对照。

## 进阶

- [Hyperliquid 文档](https://docs.hyperliquid.xyz/)：了解自建链订单簿的保证金、资金费、预言机与清算设计，注意其验证者集与跨链桥的信任假设。
- [Chainlink Data Feeds](https://docs.chain.link/data-feeds)：理解指数价常用的预言机聚合、心跳与偏差阈值。
- [Chainlink L2 Sequencer Uptime Feeds](https://docs.chain.link/data-feeds/l2-sequencer-feeds)：理解 L2 排序器宕机期间预言机价格停更的风险与检查方式。
- [EIP-712：Typed Structured Data Hashing and Signing](https://eips.ethereum.org/EIPS/eip-712)：订单签名与链下撮合的基础，重点看 domain 与字段绑定。
- [Deribit Insights](https://insights.deribit.com/)：从传统衍生品视角理解资金费、基差、标记价与保证金机制。

## 实战

- [Flashbots 文档](https://docs.flashbots.net/)：理解公开 mempool 的抢跑与私有通道，评估永续订单和清算的 MEV 风险。
- [dYdX 官网](https://dydx.xyz/)：查官方文档、协议升级与风险公告的入口，注意区分计划与已上线功能。
