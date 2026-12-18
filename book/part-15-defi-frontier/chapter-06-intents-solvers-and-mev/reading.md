# 第 6 章延伸阅读

## 必读

- [ERC-7683 规范页面](https://eips.ethereum.org/EIPS/eip-7683)：跨链意图标准草案入口，先读动机与接口，注意它仍在演进，不是单一成品协议。
- [ERC-7683 原文（GitHub）](https://github.com/ethereum/ERCs/blob/master/ERCS/erc-7683.md)：查看 `CrossChainOrder` 与源链／目标链结算接口的最新文本。
- [EIP-712：Typed Structured Data Hashing and Signing](https://eips.ethereum.org/EIPS/eip-712)：intent 签名与钱包展示的基础，理解 domain 与字段绑定。
- [EIP-7732：Enshrined Proposer-Builder Separation](https://eips.ethereum.org/EIPS/eip-7732)：ePBS 的规范入口，重点看 builder、payload 与 PTC 的角色。
- [Flashbots 文档](https://docs.flashbots.net/)：理解 MEV、MEV-Boost、私有交易通道与区块构建生态。

## 进阶

- [MEV-Boost 仓库](https://github.com/flashbots/mev-boost)：看 relay、builder、validator 之间的实际协议与接口。
- [CoW Protocol 文档](https://docs.cow.fi/)：理解批量拍卖、solver 竞争与订单流拍卖的真实产品实现。
- [UniswapX 仓库](https://github.com/Uniswap/UniswapX)：荷兰拍 intent 与 filler 机制的开源实现，适合与 ERC-7683 对照。
- [Across 文档](https://docs.across.to/)：理解跨链 intent 的流动性中继、目标链垫付与源链结算模型。
- [Permit2 仓库](https://github.com/Uniswap/permit2)：理解基于签名的授权与限额控制，intent 产品常与它配合。
- [Ethereum 执行层规范](https://github.com/ethereum/execution-specs)：核对 Glamsterdam 与现行主网 fork 的真实规则，不把测试网当作主网。
- [Ethereum 共识层规范](https://github.com/ethereum/consensus-specs)：核对 ePBS、PTC 与共识层变更的权威文本。

## 实战

- [Ethereum 路线图：PBS](https://ethereum.org/en/roadmap/pbs/)：从官方路线图视角理解提议者—构建者分离与 ePBS 的位置。
- [EIP-7702：Set EOA Account Code](https://eips.ethereum.org/EIPS/eip-7702)：理解委托账户与 intent 签名叠加时的授权边界与钓鱼风险。
