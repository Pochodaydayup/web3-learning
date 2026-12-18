# 第 6 章练习题参考答案

## 概念题

1. 直接暴露数据库会把查询复杂度、慢查询、迁移和权限风险交给不可信客户端，也无法保护 RPC 密钥和内部字段。API/BFF 应承担鉴权与权限、输入参数校验、稳定 DTO、分页与返回量限制、限流、缓存策略、聚合查询、统一错误格式，以及返回 `chainId`、`indexedBlock`、`isFinalized`、`servedAt` 等新鲜度元数据。
2. Multicall 适合在同一区块状态上批量读取多个**已知地址/函数**的只读结果，例如同时读几十个余额和池子储备；它不能枚举历史、发现未知地址、替代日志扫描和持续聚合。关键要求是所有子调用使用同一个 `blockNumber` 或 `blockHash`，并且目标链 Multicall 合约地址已验证可用、单项失败可被识别。
3. 写路径走钱包签名、广播、receipt 与 Watcher；读路径走 Query Cache、API、缓存、读库和固定区块直接读。两条路径通过交易回执、确认深度、区块号和 `opId` 衔接：included 后可更新确定字段，confirmed 后失效相关查询并合入规范数据；关键值可以在固定区块用 Multicall 回读主状态，不能由写路径直接改服务端数据库。
4. 缺少 `chainId` 会让不同链上的同名地址/合约数据互相覆盖或串读；缺少区块/版本会让旧缓存污染新状态。例如用户在链 A 查了 `portfolio:0xabc`，切到链 B 仍命中同一 key，就会看到 A 链资产；或者索引器已回滚而缓存仍返回旧分支聚合。缓存键至少应为 `chainId + 资源 + 参数 + blockScope/version`。

## 分析题

1. 原因是两次 `latest` 调用发生在不同区块高度，两个 RPC 可能还有同步差。修复：① 先取一个固定 `blockNumber`，再用该高度读取总资产和池子；② 用同一次 Multicall 在固定区块读取所有值；③ 从索引器按 `indexedBlock` 提供同一快照；④ 如需要固定来源，让两个请求走同一 RPC 网关并校验区块哈希。页面可展示数据所对应区块，避免把不同快照当成同一时刻。
2. Watcher 在 receipt/confirmed 后先让 `portfolio`、`transactions` 等查询失效，同时用 receipt 的确定字段或固定区块 Multicall 更新关键余额；API 返回的 `indexedBlock` 如果低于交易所在区块，前端显示“已确认，数据同步中”并在短暂等待后重试，或继续展示固定区块回读值。不要直接用索引器旧值覆盖已确认值，也不要无限刷新整页；索引器追平后与规范数据对齐。
3. 数据库层：在 `(chain_id, block_number)`、`(chain_id, token)` 等常用过滤上建索引，按时间/区块分区，只扫描 canonical 行；缓存层：对常用统计加短 TTL 缓存并按索引器 checkpoint 失效，热点请求做 single-flight；预聚合层：用定时物化视图或增量聚合表维护 24h 统计，保留从事件重算对账的能力；容量层：按事件增长、查询 QPS、缓存命中率和保留期估算存储/IO，必要时拆读副本或归档冷数据。
4. 监控项至少包括：每条链的索引滞后、区块父哈希连续性/重组次数、RPC 每来源成功率与 p95 延迟、RPC 返回高度差与哈希不一致数、数据库复制延迟、缓存命中率、API p95 与错误率、对账差异。容量输入至少包括：每条链每日区块数、每日事件数与每行存储大小、RPC 请求与重试系数、保留天数、API QPS/平均响应大小和缓存命中率，以及回填历史区块数。

## 代码题

1. 示例：
   ```ts
   interface DataEnvelope<T> {
     data: T;
     chainId: number;
     indexedBlock: number;
     indexedBlockHash: `0x${string}`;
     isFinalized: boolean;
     servedAt: string; // ISO 时间
   }
   ```
   `chainId` 防止跨链串数据；`indexedBlock/hash` 表明数据对应的规范区块（API 传输可序列化为数字或十进制字符串）；`isFinalized` 表示是否落在最终性范围；`servedAt` 用于展示数据新鲜度与排查缓存。
2. 伪代码：
   ```ts
   const blockNumber = await gateway.getBlockNumber("finalized"); // 或业务确认高度
   const calls = holders.map((holder) => ({
     target: token, allowFailure: true,
     callData: encodeFunctionData({ abi: erc20Abi, functionName: "balanceOf", args: [holder] }),
   }));
   const results = await gateway.multicall({ chainId, blockNumber, calls });
   const rows = results.map((r, i) => r.success
     ? { holder: holders[i], balance: decodeFunctionResult({ abi: erc20Abi, functionName: "balanceOf", data: r.returnData }) }
     : { holder: holders[i], error: "call_failed" });
   ```
   对失败项可单独重试、缩小批次或降级读取；不要把整个批次失败当成所有用户余额为 0。
3. 示例：`indexer_lag_blocks`（gauge，按链和任务维度；连续 N 分钟超过 SLO 告警）；`rpc_request_errors_total` / 错误率（counter，按来源和错误类型；错误率超过阈值或连续失败告警）；`api_request_duration_seconds`（histogram，按路由统计；p95 超过 SLO 持续 N 分钟告警）。另加 `reconciliation_diff_total` 对账差异告警，避免只监控“活着”不监控“正确”。

## 实践验收清单

- [ ] 架构图完整标出前端、API、缓存、数据库、索引器、RPC 网关与写路径。
- [ ] 五个核心查询都写明了来源、新鲜度要求、缓存键和失效策略。
- [ ] 读写路径通过 receipt、Watcher 和固定区块回读正确衔接，未混用 `latest` 快照。
- [ ] 至少一个 Multicall 使用点明确了区块固定、合约地址验证和失败项处理。
- [ ] 容量估算列出全部假设、公式和 2～3 倍峰值余量。
- [ ] 告警表覆盖索引滞后、RPC、API 延迟和数据对账差异，并给出值班动作。
- [ ] 故障演练说明 RPC 故障、索引器停摆和读副本延迟时的用户可见降级行为。
- [ ] 阶段化落地计划明确每一步新增组件、解决的问题与升级触发条件。
