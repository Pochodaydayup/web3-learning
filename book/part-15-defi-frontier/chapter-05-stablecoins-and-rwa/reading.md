# 第 5 章延伸阅读

## 必读

- [Circle 开发者文档：Stablecoins](https://developers.circle.com/stablecoins/docs)：理解法币储备型稳定币的发行、赎回、API 与合规接口。
- [Tether Transparency](https://tether.to/en/transparency/)：查看储备构成与鉴证报告的公开披露方式，练习阅读储备与负债匹配。
- [Sky 官网](https://sky.money/)：MakerDAO 演进为 Sky 后的官方入口，看 USDS／DAI 与抵押稳定机制的产品说明。
- [ERC-4626：Tokenized Vault Standard](https://eips.ethereum.org/EIPS/eip-4626)：代币化金库与收益份额的标准接口，RWA 份额和收益型金库常用。

## 进阶

- [ERC-3643：T-REX Security Token Standard](https://eips.ethereum.org/EIPS/eip-3643)：许可型证券代币的白名单、身份与合规转账标准，理解 RWA 的链上限制如何实现。
- [Ethena 文档](https://docs.ethena.fi/)：了解合成美元（USDe）的现货＋永续对冲、资金费来源与风险披露，注意区分宣传与机制边界。
- [Centrifuge 文档](https://docs.centrifuge.io/)：看真实资产池、资产发起方、SPV 与投资者准入的链上结构。
- [Ondo 文档](https://docs.ondo.finance/)：了解代币化国债／货币基金的申购、赎回、NAV 与合格投资者要求。
- [Chainlink Proof of Reserve](https://chain.link/proof-of-reserve)：理解链上储备证明的数据来源与局限，不能把它当作实时审计。
- [MiCA 法规原文（EUR-Lex）](https://eur-lex.europa.eu/eli/reg/2023/1114/oj)：欧盟加密资产市场监管条例的官方文本，查稳定币与 RWA 分类时以原文和监管指引为准。
- [GENIUS Act 国会页面（S.1582）](https://www.congress.gov/bill/119th-congress/senate-bill/1582)：美国支付稳定币联邦框架的立法文本入口，注意生效时间与后续实施细则。

## 实战

- [DefiLlama Stablecoins](https://defillama.com/stablecoins)：核对主要稳定币的流通量、链分布与市值变化，记录查阅日期。
- [MakerDAO DSS 仓库](https://github.com/makerdao/dss)：从 `Vat`、`Jug`、`Spotter`、`Dog`、`Vow` 读多抵押 Dai 的核心账本，是理解超额抵押稳定币的最佳入口。
