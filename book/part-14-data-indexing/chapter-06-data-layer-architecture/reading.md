# 第 6 章延伸阅读

## 必读

- [Multicall3 仓库](https://github.com/mds1/multicall)：查看 Multicall3 合约源码、部署地址和各链部署方式，使用前务必核对目标链地址与可用性。
- [viem 文档](https://viem.sh/docs/contract/multicall)：查看 `multicall`、公共客户端、区块读取与错误处理 API，把本章伪代码落到具体实现。
- [Ethereum JSON-RPC API](https://ethereum.org/developers/docs/apis/json-rpc/)：核对 `eth_call`、`eth_getLogs`、区块标签和批量读取相关的协议字段。

## 进阶

- [ethereum/execution-apis](https://github.com/ethereum/execution-apis)：执行层 API 规范，设计 RPC 网关和响应校验时用于确认接口语义。
- [OpenTelemetry 文档](https://opentelemetry.io/docs/)：了解 Trace、Metrics、Logs 的统一采集方式，为跨 RPC、索引器和 API 的可观测性打底。
- [Prometheus 文档](https://prometheus.io/docs/)：查看指标类型、抓取与告警规则，结合 SLO 设计数据层告警。
- [PostgreSQL 文档](https://www.postgresql.org/docs/current/)：查索引、分区、物化视图、复制和事务细节，支撑数据库层设计。

## 实战

- [Redis 文档](https://redis.io/docs/latest/)：了解缓存过期、淘汰、一致性策略和服务端缓存设计，注意不要把缓存当唯一数据源。
- [Ponder 官方文档](https://ponder.sh/docs/)：回看索引器与 API/数据库的集成方式，对照本章的分层和部署边界。
- [wevm/viem](https://github.com/wevm/viem)：在源码和示例中查看 Multicall、区块固定与错误处理实现细节。
