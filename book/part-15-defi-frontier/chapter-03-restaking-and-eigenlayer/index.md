# 第 3 章 Restaking 与 EigenLayer 再读

卷九读 EigenLayer 时，我们练的是“复杂系统怎样找主线”；这一章再用批判视角看它的收益来源、罚没传导、LRT 杠杆和 2024–2026 的争议。

## 本章要解决什么

本章解决三个问题：一笔 ETH 被重复用作安全担保时，收益从哪里来、风险怎样叠加；Operator、AVS、Delegation、Slashing 和 LRT 各自把风险放在了哪一层；面对一个“再质押高 APY”产品，前端和协议开发者该问哪些问题。

## 读完后你应该会什么

- 用“Strategy／Shares → Delegation → Operator → Operator Set → AVS”画出 Restaking 的资产流与风险流
- 区分客观罚没与主观罚没，解释罚没如何传导到委托者和 LRT 持有人
- 用一套检查清单评估 Restaking／LRT 产品，而不是只看收益率

## 本章核心概念

- **Restaking（再质押）**：把已质押的 ETH 或流动性质押代币再次用作其他协议的安全性担保，以换取额外收益。
- **Operator**：运行验证软件、代表委托者向 AVS 提供服务的节点运营者，可能因违规被罚没。
- **AVS（主动验证服务）**：需要经济安全性来运行的服务，如预言机、桥、数据可用性层、排序器等，通过租用再质押安全性获得保护。
- **Delegation（委托）**：质押者把 Strategy 份额委托给 Operator，分享其服务收益，同时承担该 Operator 被罚没的风险。
- **Slashing（罚没）**：对违反 AVS 规则的 Operator 及其委托者扣减质押资产的机制；分为链上可验证的客观罚没与需要仲裁的主观罚没。
- **LRT（流动性再质押代币）**：代表再质押头寸的可转让凭证，让用户保持流动性的同时，把同一底层 ETH 的风险带入借贷和交易。

## 本章目录

1. [主文：再读 Restaking——收益、罚没与杠杆](./restaking-and-eigenlayer) ｜ [练习题](./exercises) ｜ [项目实践](./practice)
2. [延伸阅读](./reading) ｜ [参考答案](./solutions)

## 练习与实践入口

先读主文，再用 [练习题](./exercises) 检查你对罚没传导和 LRT 风险的理解；[项目实践](./practice) 会带你拆解一个真实 LRT 的 APY 构成，并实现一个杠杆循环清算计算器。

## 延伸阅读入口

[延伸阅读](./reading) 收录了 EigenLayer 官方文档与合约仓库、Ethereum 质押文档、EIP-7002、Lido 与 LRT 发行方文档，以及 DefiLlama 等公开数据入口。
