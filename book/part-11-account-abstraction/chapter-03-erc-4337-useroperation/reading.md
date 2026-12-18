# 第 3 章延伸阅读

## 必读

- [EIP-4337：Account Abstraction Using Alt Mempool](https://eips.ethereum.org/EIPS/eip-4337)：精读 Architecture、UserOperation、EntryPoint、Bundler、Paymaster 几个部分。
- [eth-infinitism/account-abstraction](https://github.com/eth-infinitism/account-abstraction)：ERC-4337 参考实现，先看 README 与 `contracts/core` 目录。
- [eth-infinitism/account-abstraction Releases](https://github.com/eth-infinitism/account-abstraction/releases)：确认 v0.6、v0.7、v0.8 之间到底改了什么，不要凭记忆套字段。

## 进阶

- [eth-infinitism/bundler](https://github.com/eth-infinitism/bundler)：参考 Bundler 实现，理解模拟、mempool 与打包流程。
- [EIP-7702：Set EOA Account Code](https://eips.ethereum.org/EIPS/eip-7702)：对照阅读，理解 EntryPoint 新版本为何要支持 7702 委托账户。
- [ethereum/execution-apis](https://github.com/ethereum/execution-apis)：对照标准 JSON-RPC 方法，区分哪些是标准方法、哪些由 Bundler 扩展。

## 实战

- [viem](https://github.com/wevm/viem)：查看 Bundler Client 与智能账户相关的 API 用法。
- [permissionless.js](https://github.com/pimlicolabs/permissionless.js)：常用的 ERC-4337 智能账户与 Bundler 工具库。
- [Alchemy Account Kit](https://github.com/alchemyplatform/aa-sdk)：从钱包和 SDK 侧了解智能账户的工程接入方式。
