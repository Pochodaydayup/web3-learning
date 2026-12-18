# 第 2 章延伸阅读

## 必读

- [Ponder 官方文档](https://ponder.sh/docs/)：了解 TypeScript 索引器、配置、schema 与部署方式，重点看架构和事件处理章节。
- [Envio 官方文档](https://docs.envio.dev/)：查看 HyperIndex 的配置格式、数据源选择、事件处理与部署路径。
- [Subsquid 官方文档](https://docs.subsquid.io/)：理解 Squid SDK、批处理处理器、数据源和数据库集成方式。
- [The Graph 官方文档](https://thegraph.com/docs/en/)：查看 subgraph 清单、schema、mapping 以及查询与发布流程。

## 进阶

- [ponder-sh/ponder](https://github.com/ponder-sh/ponder)：从源码和示例中观察 TypeScript 索引器的运行循环、重组处理与插件边界。
- [enviodev/hyperindex](https://github.com/enviodev/hyperindex)：对照官方仓库理解配置到运行时的映射，以及数据源适配器如何工作。
- [subsquid/squid-sdk](https://github.com/subsquid/squid-sdk)：阅读批处理器与处理器包，理解批处理式索引的抽象边界。
- [graphprotocol/graph-node](https://github.com/graphprotocol/graph-node)：了解 subgraph 运行时、存储和自托管节点涉及的组件。

## 实战

- [ethereum/execution-apis](https://github.com/ethereum/execution-apis)：在做数据源对比时核对 JSON-RPC 接口语义，避免把引擎行为误认为协议行为。
- [viem 文档](https://viem.sh/docs/introduction)：如果你选 TypeScript 路线，先用熟悉的 ABI 与客户端库打通日志读取和解码。
