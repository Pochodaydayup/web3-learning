# 第 6 章延伸阅读

## 必读

- [ERC-7683 规范页面](https://eips.ethereum.org/EIPS/eip-7683)：跨链意图标准草案的入口，先读摘要与动机，注意其演进状态。
- [ERC-7683 原文（GitHub）](https://github.com/ethereum/ERCs/blob/master/ERCS/erc-7683.md)：查看 `CrossChainOrder`、源链/目标链结算接口的最新定义。
- [EIP-712：Typed Structured Data Hashing and Signing](https://eips.ethereum.org/EIPS/eip-712)：intent 签名的结构化数据标准，理解钱包如何展示你要签的内容。
- [EIP-4337：Account Abstraction Using Alt Mempool](https://eips.ethereum.org/EIPS/eip-4337)：userOperation、bundler 与 paymaster 的规范入口。
- [EIP-7702：Set EOA Account Code](https://eips.ethereum.org/EIPS/eip-7702)：Pectra 上线后的 EOA 委托代码机制，是钱包批处理与 chain abstraction 的重要积木。

## 进阶

- [Permit2 仓库](https://github.com/Uniswap/permit2)：理解基于签名的代币授权模型，以及 intent 为何常与它配合使用。
- [UniswapX 仓库](https://github.com/Uniswap/UniswapX)：荷兰拍 intent 与 filler 机制的开源实现。
- [CoW Protocol 文档](https://docs.cow.fi/)：理解批次拍卖与 solver 竞争如何组织订单流。
- [Across 文档](https://docs.across.to/)：理解流动性中继、目标链垫付与源链结算的桥接 intent 模型。
- [1inch 文档](https://docs.1inch.io/)：了解聚合器与 Fusion 等 intent 产品的设计说明。
- [Ethereum Roadmap：Account Abstraction](https://ethereum.org/en/roadmap/account-abstraction/)：从以太坊路线图视角理解智能账户与 gas 抽象。

## 实战

- [Uniswap 文档](https://docs.uniswap.org/)：查交易、路由与 UniswapX 的开发者入口。
- [Across GitHub 仓库](https://github.com/across-protocol/contracts)：查看结算合约与中继流程的代码结构。
- [EIP-1271：Contract Signature Validation](https://eips.ethereum.org/EIPS/eip-1271)：智能账户与合约钱包如何验证签名，是 intent 接入智能账户时的基础。
