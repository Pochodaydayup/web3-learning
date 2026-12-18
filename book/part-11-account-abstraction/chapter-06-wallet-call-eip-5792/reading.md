# 第 6 章延伸阅读

## 必读

- [EIP-5792：Wallet Call API](https://eips.ethereum.org/EIPS/eip-5792)：阅读 `wallet_call`（及 `wallet_sendCalls` 等演进方法）、`wallet_getCallsStatus`、`wallet_getCapabilities` 与状态码定义。
- [EIP-1193：Ethereum Provider JavaScript API](https://eips.ethereum.org/EIPS/eip-1193)：理解 `provider.request` 的错误与事件模型，这是所有钱包方法调用的基础。
- [EIP-7702：Set EOA Account Code](https://eips.ethereum.org/EIPS/eip-7702)：对照理解为什么 7702 委托能让原 EOA 支持原子批量。

## 进阶

- [EIP-4337：Account Abstraction Using Alt Mempool](https://eips.ethereum.org/EIPS/eip-4337)：理解智能账户如何成为原子批处理和代付能力的底层支撑。
- [viem 仓库](https://github.com/wevm/viem)：查看钱包客户端中批量调用相关 API 的封装方式与版本说明。
- [wagmi 仓库](https://github.com/wevm/wagmi)：查看 React 项目中接入钱包能力与批量调用的方式。
- [ethereum/execution-apis](https://github.com/ethereum/execution-apis)：对照标准 JSON-RPC 方法，理解钱包方法与节点方法的边界。

## 实战

- [viem 文档](https://viem.sh) 与 [wagmi 文档](https://wagmi.sh)：查阅当前版本的批量调用、状态查询与能力发现 API。
- [MetaMask 开发者文档](https://docs.metamask.io/)：查看钱包对 EIP-5792 能力与方法的实际支持说明。
