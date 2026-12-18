# 第 2 章延伸阅读

## 必读

- [EIP-7702：Set EOA Account Code](https://eips.ethereum.org/EIPS/eip-7702)：逐段阅读 Motivation、Specification 与 Security Considerations，重点看授权元组、委托指示符和执行流程。
- [EIP-3541：Reject new contract code starting with the 0xEF byte](https://eips.ethereum.org/EIPS/eip-3541)：理解为什么 `0xef0100` 前缀不会与正常部署的合约冲突。
- [EIP-2718：Typed Transaction Envelope](https://eips.ethereum.org/EIPS/eip-2718)：理解 0x04 作为类型化交易的基本结构。

## 进阶

- [ethereum/execution-specs](https://github.com/ethereum/execution-specs)：在对应 fork 的执行层规范中查看授权列表处理与委托解析的实现顺序。
- [ethereum/execution-apis](https://github.com/ethereum/execution-apis)：核对与交易、代码读取相关的 JSON-RPC 方法。
- [Ethereum 路线图：Pectra](https://ethereum.org/en/roadmap/pectra/)：了解 Pectra 升级中 EIP-7702 的位置与背景。

## 实战

- [eth-infinitism/account-abstraction](https://github.com/eth-infinitism/account-abstraction)：查看 EntryPoint 较新版本对 7702 委托账户的支持与发布说明。
- [OpenZeppelin Contracts 的 account 目录](https://github.com/OpenZeppelin/openzeppelin-contracts/tree/master/contracts/account)：参考可复用的账户与委托实现写法。
