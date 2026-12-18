# 第 1 章延伸阅读

## 必读

- [Solidity 文档：Events](https://docs.soliditylang.org/en/latest/contracts.html#events)：官方说明事件的声明、`indexed` 参数、匿名事件与日志编码边界。
- [Ethereum 开发者文档：JSON-RPC API](https://ethereum.org/developers/docs/apis/json-rpc/)：查看 `eth_getLogs` 以及区块、回执相关接口的字段含义。
- [ethereum/execution-apis](https://github.com/ethereum/execution-apis)：执行层 JSON-RPC 的规范与 schema 仓库，适合核对接口参数与返回结构。

## 进阶

- [ethereum/go-ethereum](https://github.com/ethereum/go-ethereum)：阅读节点实现与 RPC 文档，理解日志过滤、区块范围和节点行为为什么会不同。
- [viem：getLogs](https://viem.sh/docs/actions/public/getLogs)：从 TypeScript 客户端视角看过滤参数、ABI 事件和返回值如何组织。
- [Ethereum 开发者文档：Transactions](https://ethereum.org/developers/docs/transactions/)：复习回执、日志与状态变化之间的关系，避免把事件当主状态。

## 实战

- [blockchain-etl/ethereum-etl](https://github.com/blockchain-etl/ethereum-etl)：参考开源 ETL 工具如何按区块和日志批量抽取、落库与重跑。
- [ethereum/execution-specs](https://github.com/ethereum/execution-specs)：对照执行层规范理解日志产生与回滚的协议背景，查细节时使用。
- [wevm/viem](https://github.com/wevm/viem)：在示例和源码中搜索 `getLogs`、`decodeEventLog`，把课堂代码落到真实库 API。
