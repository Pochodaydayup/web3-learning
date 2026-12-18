# 第 3 章延伸阅读

## 必读

- [EIP-1559：Fee Market Change](https://eips.ethereum.org/EIPS/eip-1559)：理解 base fee 与 priority fee 的原始设计，再对照 L2 的变体。
- [EIP-4844：Proto-Danksharding](https://eips.ethereum.org/EIPS/eip-4844)：blob 交易、blob gas 与费用市场的规范来源。
- [EIP-7691：Blob Throughput Increase](https://eips.ethereum.org/EIPS/eip-7691)：Pectra 把 blob 目标与上限提高的设计说明。
- [EIP-7594：PeerDAS](https://eips.ethereum.org/EIPS/eip-7594)：Fusaka 上线 PeerDAS 后，blob 数据可用性验证方式的变化。
- [EIP-7892：Blob Parameter Only Forks](https://eips.ethereum.org/EIPS/eip-7892)：BPO 分叉机制，解释为什么 blob 参数可以更频繁地调整。
- [EIP-7918：Blob Base Fee Bounded by Execution Cost](https://eips.ethereum.org/EIPS/eip-7918)：blob base fee 下限的作用与设计动机。

## 进阶

- [OP Stack 规范](https://specs.optimism.io/)：查 batcher、derivation、L1 fee 与 GasPriceOracle 的最新说明。
- [Optimism 文档](https://docs.optimism.io/)：关于交易费用、L1 数据费与手续费估算的开发者指南。
- [Arbitrum 文档](https://docs.arbitrum.io/)：理解 L1/L2 费用拆分与估计接口。
- [zkSync Era 文档](https://docs.zksync.io/)：了解 pubdata 成本、`zks_estimateFee` 与 paymaster 对费用的影响。
- [Ethereum 开发者文档：Blob 与数据可用性](https://ethereum.org/en/developers/docs/data-availability/)：把 blob、DA 与 L2 费用放在同一张图上理解。

## 实战

- [L2Fees](https://l2fees.info/)：对比多条 L2 的转账与 swap 费用，观察不同链的收费结构差异。
- [L2Beat：Scaling Summary](https://l2beat.com/scaling/summary)：结合各链 TVL 与数据费观察 L2 成本变化。
- [OP Stack GitHub 仓库](https://github.com/ethereum-optimism/optimism)：查看 `op-batcher` 与 `GasPriceOracle` 相关代码和升级记录。
