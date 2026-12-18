# 第 2 章练习题参考答案

## 概念题

1. 数据源层负责从 RPC、专用加速源或数据网络取区块与日志；运行时负责跟踪链头、过滤日志、ABI 解码、重试和基础重组处理；schema 与处理函数层由开发者定义实体、关系和业务逻辑；查询接口层把存储结果暴露成 SQL、GraphQL 或自定义 API。引擎主要封装前三层的通用管道，但不替你做业务幂等、聚合正确性和最终运维。
2. 自托管还要看数据库是否需要单独部署、查询 API 谁维护、监控告警和备份怎么做、升级迁移谁负责、数据源是否需要额外账号、进程能否高可用。仅仅有一个容器镜像，只是“能启动”，不等于“能长期负责地运行”。
3. 至少要写清链信息（包含 chain ID 与 RPC/数据源）、合约地址或动态发现方式、起始区块、ABI 或事件签名、事件到处理函数的映射；通常还会配置并发、确认深度、数据库连接和部署目标。

## 分析题

1. 可优先考虑 Ponder 与 Subsquid：两者都能以 TypeScript 配合 SQL/Postgres 提供灵活查询，适合按地址分页和后续 BI 对账。需要验证：首次回填和实时延迟、Postgres 与进程的运维复杂度、自定义聚合/导出是否方便、重组后聚合是否能回滚、部署到目标环境需要哪些服务。若团队强依赖 GraphQL、希望更多托管能力，可把 Envio 作为备选替换 Subsquid，但应保持同一 POC 标准。
2. 至少验证：① 专用数据源返回的区块头、日志与 canonical 链是否一致；② 是否包含内部交易、缺失事件或未 finalized 区块，边界行为是否明确；③ 数据源断连、限流或版本升级时能否回退到 RPC 并补齐缺口；④ 重组发生后数据源和 RPC 的视图是否同步，回滚语义是否可靠；⑤ 数据延迟、来源签名或 SLA 是否满足业务；⑥ 迁移或停用后历史数据能否导出和重建。
3. 配置层：四条链都从同一个 `startBlock` 启动，可能漏掉其他链更早的数据，或误把同名地址套到不同链；主键层：唯一键没有包含 `chainId`，不同链上的同一 `(blockNumber, logIndex)` 或同一事件会冲突/覆盖；查询层：汇总查询没有按链 ID 过滤，或者把每条链的余额直接相加导致重复计数。修复是配置按链独立维护起始块与地址，所有表和唯一约束包含 `chainId`，API 明确查询某条链或做带链标识的合并。

## 代码题

1. `chains` 声明链标识与节点连接；`contracts` 把 ABI、链名、合约地址和起始块绑定到某个合约条目；`startBlock` 告诉引擎从哪个区块开始回填，避免无意义扫描。RPC 地址放进环境变量，是为了避免密钥进入仓库、方便测试网/主网切换和轮换 RPC 提供商。
2. 示例：
   ```yaml
   name: transfer-demo
   networks:
     - id: 1
       start_block: 21000000
       contracts:
         - { name: Token, address: "0x0000000000000000000000000000000000000000", abi_file_path: abis/ERC20.json, handler: src/EventHandlers.ts }
   ```
   实际配置还需声明 `Transfer` 事件，地址与起始块要换成本项目配置，字段以当前 Envio 文档为准。
3. 示例：
   ```ts
   const processor = new EvmBatchProcessor()
     .setGateway(process.env.SUBSQUID_GATEWAY!)
     .setRpcEndpoint({ url: process.env.RPC_URL! })
     .addLog({ address: ["0x0000000000000000000000000000000000000000"],
               topic0: [events.Transfer.topic], range: { from: 21000000 } });
   processor.run(new TypeormDatabase(), async (ctx) => {
     for (const block of ctx.blocks) { /* 按区块顺序处理日志并写库 */ }
   });
   ```
   `setGateway` 指向历史数据/数据网络入口，通常承担批量回填；`setRpcEndpoint` 指向 RPC，用于链头、缺失区块或回退校验，两者可按部署方式组合。
4. 关键结构：
   ```yaml
   specVersion: 1.0.0
   schema: { file: ./schema.graphql }
   dataSources:
     - kind: ethereum
       name: Token
       network: mainnet
       source: { address: "0x0000000000000000000000000000000000000000", abi: ERC20, startBlock: 21000000 }
       mapping:
         kind: ethereum/events
         apiVersion: 0.0.7
         language: wasm/assemblyscript
         file: ./src/mapping.ts
         entities: [Transfer]
         abis: [{ name: ERC20, file: ./abis/ERC20.json }]
         eventHandlers: [{ event: "Transfer(indexed address,indexed address,uint256)", handler: handleTransfer }]
   ```

## 实践验收清单

- [ ] 两个候选方案使用同一合约、同一区块范围和同一输出字段。
- [ ] 记录了首次回填耗时、追平后的实时延迟和至少三个查询的耗时。
- [ ] 能指出每个方案的数据源、数据库、运行进程和查询接口。
- [ ] 完成了一次 RPC 故障或重启演练，未出现漏块和重复计数。
- [ ] 对比表覆盖语言、部署、成本、实时性、多链、重组、自托管七个维度。
- [ ] 选型建议写明了适用条件与不适用条件，没有使用“绝对最好”的结论。
- [ ] 保存了可复查的原始输出或导出数据，能解释两个实现的差异。
