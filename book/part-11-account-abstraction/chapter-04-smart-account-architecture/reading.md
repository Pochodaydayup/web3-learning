# 第 4 章延伸阅读

## 必读

- [EIP-1271：Standard Signature Validation Method for Contracts](https://eips.ethereum.org/EIPS/eip-1271)：理解 `isValidSignature` 接口、`0x1626ba7e` 魔数与合约签名验证的边界。
- [ERC-7579：Minimal Modular Smart Accounts](https://eips.ethereum.org/EIPS/eip-7579)：阅读模块类型（Validator、Executor、Fallback、Hook）与安装卸载接口。
- [ERC-6900：Modular Smart Contract Accounts and Plugins](https://eips.ethereum.org/EIPS/eip-6900)：对照另一种模块化账户与插件模型。

## 进阶

- [EIP-712：Typed structured data hashing and signing](https://eips.ethereum.org/EIPS/eip-712)：签名必须绑定域、合约、链和用途，先从这里把结构化签名看懂。
- [ERC-6492：Signature Validation for Predeploy Contracts](https://eips.ethereum.org/EIPS/eip-6492)：理解反事实（尚未部署）智能账户的签名验证方案。
- [EIP-7201：Namespaced Storage Layout](https://eips.ethereum.org/EIPS/eip-7201)：可升级账户和模块常用的命名空间存储约定。
- [safe-global/safe-smart-account](https://github.com/safe-global/safe-smart-account)：从成熟多签账户的实现中学习模块、守卫与签名验证。

## 实战

- [OpenZeppelin Contracts 的 account 目录](https://github.com/OpenZeppelin/openzeppelin-contracts/tree/master/contracts/account)：参考账户抽象、签名验证与 ERC-4337 相关工具合约。
- [Foundry](https://github.com/foundry-rs/foundry)：用 Foundry 测试覆盖 Session Key 的成功与异常路径。
