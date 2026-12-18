# 第 4 章延伸阅读

## 必读

- [Ethereum 开发者文档：Finality](https://ethereum.org/en/developers/docs/consensus-mechanisms/pos/finality/)：理解检查点、justified 与 finalized 的概念，不要只把确认数当成口号。
- [Ethereum Consensus Specs](https://github.com/ethereum/consensus-specs)：共识层规范仓库，查证 finality 与分叉选择相关定义时的权威入口。
- [ethereum/execution-apis](https://github.com/ethereum/execution-apis)：核对 `latest`、`safe`、`finalized` 等区块标签和区块、日志字段在 JSON-RPC 中的定义。

## 进阶

- [ethereum/beacon-APIs](https://github.com/ethereum/beacon-APIs)：查看共识层节点 API 如何暴露区块头、检查点与最终性信息。
- [ethereum/execution-specs](https://github.com/ethereum/execution-specs)：从执行层规范理解区块头哈希与父哈希如何组成链式结构。
- [Ethereum 开发者文档：Blocks](https://ethereum.org/en/developers/docs/blocks/)：复习区块头、交易和父区块关系，为检测分叉打基础。

## 实战

- [Ponder 官方文档](https://ponder.sh/docs/)：查看索引器如何配置起始区块、连接链和观察链头，对照实践中的游标设计。
- [graphprotocol/graph-node](https://github.com/graphprotocol/graph-node)：从 subgraph 节点源码与文档观察区块指针、重组处理和索引失败恢复。
- [Envio 官方文档](https://docs.envio.dev/)：了解 HyperIndex 的链同步、事件处理和部署配置，做多实现一致性对比时参考。
