# 第 3 章延伸阅读

## 必读

- [EigenLayer 官方文档](https://docs.eigenlayer.xyz/)：查 Restaking、Operator、AVS、Operator Set 与 Slashing 的当前定义和架构图，先看概念再看仓库。
- [EigenLayer 合约仓库](https://github.com/Layr-Labs/eigenlayer-contracts)：从官方仓库读 Strategy、Delegation、Allocation 与罚没相关合约，注意版本和审计报告。
- [Ethereum 官方质押文档](https://ethereum.org/en/staking/)：复习信标链质押、验证者奖励与罚没，这是理解原生 ETH 再质押的基础。

## 进阶

- [EIP-7002：Execution Layer Triggerable Withdrawals](https://eips.ethereum.org/EIPS/eip-7002)：Pectra 引入的执行层触发提款，理解 EigenPod 与原生 ETH 再质押的提款路径。
- [Lido 文档](https://docs.lido.fi/)：理解流动性质押代币 stETH 的份额、汇率与提款队列，是理解 LST／LRT 双层包装的对照。
- [ether.fi 文档](https://docs.ether.fi/)：看真实 LRT 发行方如何描述再质押、流动性、提款与风险披露，注意区分宣传与合作方信息。
- [Renzo 文档](https://docs.renzo.rest/)：对照另一家 LRT 的机制与风险说明，练习比较不同产品的信任假设。
- [Ethereum Research](https://ethresear.ch/)：搜索 restaking、slashing、validator security 等主题，了解学界与核心开发者对再质押外部性的讨论。

## 实战

- [DefiLlama](https://defillama.com/)：核对 LRT 与再质押协议的 TVL、链分布和变化趋势，不把截图数字当长期事实。
- [EigenLayer 官网](https://www.eigenlayer.xyz/)：查官方生态与 AVS 介绍；具体 AVS 的付费与罚没规则应回到其各自文档核对。
- [EIP-4788：Beacon Block Root](https://eips.ethereum.org/EIPS/eip-4788)：理解 EVM 如何读取信标链区块根，有助于理解 EigenPod 等证明机制依赖的链上上下文。
