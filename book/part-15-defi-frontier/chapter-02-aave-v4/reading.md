# 第 2 章延伸阅读

## 必读

- [Aave 官方文档](https://aave.com/docs)：查 Aave V4 架构、Hub／Spoke、部署地址与集成接口的一手入口，注意页面版本与日期。
- [Aave V3 Core 仓库](https://github.com/aave/aave-v3-core)：复习 Reserve、aToken、债务、健康因子与清算的实现，是理解 V4 的对照基线。
- [Aave 治理论坛](https://governance.aave.com/)：查 V4 上线、参数调整、新市场与风险服务商建议的真实治理讨论。

## 进阶

- [Aave GitHub 组织](https://github.com/aave)：从官方组织进入 V4 相关仓库与审计资料；具体仓库名以官方文档中的链接为准。
- [EIP-4626：Tokenized Vault Standard](https://eips.ethereum.org/EIPS/eip-4626)：理解收益凭证与金库份额的标准接口，有助于比较不同借贷凭证与 RWA 包装。
- [EIP-1967：Proxy Storage Slots](https://eips.ethereum.org/EIPS/eip-1967)：理解可升级代理的存储槽与管理员权限，读 Aave 部署地址和升级记录时很有用。
- [Chainlink Data Feeds 文档](https://docs.chain.link/data-feeds)：理解预言机价格、心跳、偏差阈值与 L2 排序器检查，是评估新抵押品的前置知识。

## 实战

- [Tenderly](https://tenderly.co/)：对 supply／borrow／liquidation 做模拟与交易追踪，验证 V4 集成调用和健康因子变化。
- [Dune](https://dune.com/)：查看 Aave V4 各链 TVL、Spoke 资产分布与借款利用率，自己做数据核对而不是只引用二手数字。
- [OpenZeppelin 文档](https://docs.openzeppelin.com/)：复习代理、权限与升级模式，帮助判断 Hub 与新 Spoke 的治理边界。
