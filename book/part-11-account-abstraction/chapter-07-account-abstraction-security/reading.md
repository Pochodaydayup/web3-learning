# 第 7 章延伸阅读

## 必读

- [EIP-7702：Set EOA Account Code](https://eips.ethereum.org/EIPS/eip-7702)：重点阅读 Security Considerations，理解授权元组、委托目标与跨链复用的风险。
- [EIP-4337：Account Abstraction Using Alt Mempool](https://eips.ethereum.org/EIPS/eip-4337)：阅读验证阶段规则、Paymaster 与 EntryPoint 的安全要求。
- [Solidity 文档：Security Considerations](https://docs.soliditylang.org/en/latest/security-considerations.html)：复习重入、访问控制、签名与外部调用等基础安全原则。

## 进阶

- [ERC-7579：Minimal Modular Smart Accounts](https://eips.ethereum.org/EIPS/eip-7579)：理解模块类型、安装卸载与 selector 冲突的审计要点。
- [EIP-1271：Standard Signature Validation Method for Contracts](https://eips.ethereum.org/EIPS/eip-1271)：审查合约签名时的魔数、重放与异常处理。
- [EIP-712：Typed structured data hashing and signing](https://eips.ethereum.org/EIPS/eip-712)：核对签名域与字段绑定是否完整。
- [EIP-7201：Namespaced Storage Layout](https://eips.ethereum.org/EIPS/eip-7201)：升级与模块化账户中的存储布局安全。
- [EIP-6780：SELFDESTRUCT only in same transaction](https://eips.ethereum.org/EIPS/eip-6780)：理解 `SELFDESTRUCT` 在 Cancun 之后的语义，别把它当作安全机制。

## 实战

- [OpenZeppelin Contracts 的 account 目录](https://github.com/OpenZeppelin/openzeppelin-contracts/tree/master/contracts/account)：参考经过审计的账户、签名验证与初始化保护实现。
- [safe-global/safe-smart-account](https://github.com/safe-global/safe-smart-account)：对照成熟多签账户的模块、守卫与升级设计。
- [crytic/slither](https://github.com/crytic/slither)：静态分析工具，可作为 Foundry 测试之外的补充。
- [Foundry](https://github.com/foundry-rs/foundry)：用 fork 测试与 PoC 验证攻击与修复。
