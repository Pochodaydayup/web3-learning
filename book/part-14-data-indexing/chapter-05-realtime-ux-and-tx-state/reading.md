# 第 5 章延伸阅读

## 必读

- [EIP-1559](https://eips.ethereum.org/EIPS/eip-1559)：理解 base fee、priority fee 与费用字段，替换和加速交易的背景都绕不开它。
- [EIP-1193](https://eips.ethereum.org/EIPS/eip-1193)：查看钱包 Provider 请求与错误约定，理解用户拒绝和钱包层错误的来源。
- [Ethereum JSON-RPC API](https://ethereum.org/developers/docs/apis/json-rpc/)：核对交易、回执、区块、`eth_getTransactionCount` 与日志查询的字段含义。

## 进阶

- [ethereum/execution-apis](https://github.com/ethereum/execution-apis)：执行层 JSON-RPC 的规范仓库，查交易回执、区块标签和错误对象细节时优先参考。
- [viem 文档](https://viem.sh/docs/actions/public/waitForTransactionReceipt)：查看交易发送、回执等待、ABI 解码与错误链处理的客户端 API，注意以当前版本为准。
- [wagmi 文档](https://wagmi.sh/)：从 React Hooks 视角看交易发送、等待确认、链切换和缓存集成方式。
- [TanStack Query 文档](https://tanstack.com/query/latest)：理解查询缓存、失效、乐观更新与回滚，设计前端 provisional 数据层时对照使用。

## 实战

- [wevm/viem](https://github.com/wevm/viem)：搜索 `waitForTransactionReceipt`、`getTransactionReceipt` 与错误类型，阅读真实实现和边界处理。
- [TanStack/query](https://github.com/TanStack/query)：参考官方示例中的乐观更新、取消查询和回滚模式，注意不要盲目照搬到高价值交易场景。
