# 第 1 章延伸阅读

## 必读

- [EIP-4337：Account Abstraction Using Alt Mempool](https://eips.ethereum.org/EIPS/eip-4337)：先读 Motivation 和 Architecture，理解 UserOperation、EntryPoint、Bundler、Paymaster 的分工。
- [EIP-7702：Set EOA Account Code](https://eips.ethereum.org/EIPS/eip-7702)：先读 Motivation 与 Specification，理解委托指示符和授权元组。
- [Ethereum 官方文档：Accounts](https://ethereum.org/en/developers/docs/accounts/)：复习 EOA 与合约账户的经典定义，对照本章看哪些假设被账户抽象改变了。

## 进阶

- [Ethereum 官方路线图：Account Abstraction](https://ethereum.org/en/roadmap/account-abstraction/)：从生态视角看账户抽象要解决的问题和常见路线。
- [EIP-1271：Standard Signature Validation Method for Contracts](https://eips.ethereum.org/EIPS/eip-1271)：理解为什么合约账户的签名不能只用 `ecrecover` 验证。
- [eth-infinitism/account-abstraction](https://github.com/eth-infinitism/account-abstraction)：ERC-4337 参考实现，后续第 3 章会用到。

## 实战

- [viem 仓库](https://github.com/wevm/viem)：查看钱包客户端与智能账户相关 API 的实际调用方式。
- [ethereum/EIPs 仓库](https://github.com/ethereum/EIPs)：遇到编号不确定的 EIP 时，以这里和 eips.ethereum.org 的最新正文为准。
