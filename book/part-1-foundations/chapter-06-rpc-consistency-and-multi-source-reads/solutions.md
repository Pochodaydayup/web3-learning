# 第 6 章 RPC 一致性与多数据源读取 · 练习题参考答案

## 概念题

1. 因为 RPC 只是某个节点或服务商集群的观察视角：同步进度、负载均衡后端、历史状态保留策略和缓存都可能不同，链头又持续移动。只有同一链、同一区块高度（严格时同一区块哈希）上的读取才应一致。
2. 因为 `latest` 是移动靶，每个查询可能落到不同区块或不同后端。同一屏的余额、授权和价格若各自追最新，组合出的“可存上限”等结论可能在任何真实区块上都不成立。
3. 链上状态读取以指定区块快照为准，可用 `latest`、`safe`、`finalized` 或具体块高；日志读取依赖节点对某区块范围的日志及重组状态，服务商还常限制区块跨度；索引器是链下派生管道，另有确认策略、解码写库和缓存延迟，并应暴露同步高度。
4. 因为各层没有跨源事务，时钟也不同，无法承诺瞬时完全一致。正确目标是明确每个字段的主来源、快照、新鲜度和兜底：关键状态直读链上，列表聚合用索引器并标注进度，跨源字段单独说明时间。

## 分析题

1. 这更可能是索引器或前端缓存侧的一致性问题：
   - 余额直接读链上，所以先更新；交易明细列表来自索引器，可能还在确认窗口或写库队列中；
   - 也可能是前端未在交易确认后重新拉取列表，或 API/CDN 仍返回旧缓存；
   - 排查时比较索引器的 `indexedBlockNumber` 与当前确认块高，并触发列表刷新或显示“同步中”。
2. `120 → 121 → 120` 可能是正常的视角切换或短暂重组：
   - 连续请求被负载均衡到不同后端，第三个节点仍停在 120；
   - 或链上 121 所在分叉被替换，节点回退到 120 所在主链；
   - 应用应记录 `blockHash`，在同一区块高度重读核对，关键结算等待确认或使用 `finalized`。
3. 一条事件短暂出现后又消失，可从三处分析：
   - 重组：事件所在区块被替换，旧日志变成 orphaned，订阅可能推送 `removed`；
   - 索引滞后：索引器先写入未确认记录，重组后回滚重算，期间列表出现再消失；
   - 缓存或乐观更新：前端先按日志追加，未确认或未回滚，随后重新拉取覆盖。
   - 处理方式是按 `(blockHash, logIndex)` 标识、达到确认数后稳定、发现链头变化就重拉而不是继续打补丁。

## 代码题

1. 思路：关键状态先钉住同一区块再并发读取；索引数据带同步高度，落后时明确提示。
   ```ts
   const block = await publicClient.getBlock({ blockTag: "finalized" });
   const [balance, allowance] = await Promise.all([
     publicClient.readContract({
       address: token, abi: erc20Abi, functionName: "balanceOf",
       args: [user], blockNumber: block.number,
     }),
     publicClient.readContract({
       address: token, abi: erc20Abi, functionName: "allowance",
       args: [user, spender], blockNumber: block.number,
     }),
   ]);
   const history = await fetch(`/api/history?user=${user}&chainId=1`).then(r => r.json());
   // history 应返回 { items, indexedBlockNumber, source }
   if (history.indexedBlockNumber < Number(block.number)) showSyncing(history.indexedBlockNumber);
   ```
   若业务需要最新读数，可先取一次 `latest` 的区块号再钉住该高度；交易前仍应重读并模拟。
2. 思路：把交易详情页的每个区块标注来源和快照。
   - receipt 区：来自 `eth_getTransactionReceipt` 或 `waitForTransactionReceipt`，展示 status、区块号与 gas，注明可能未达最终性；
   - contract state 区：来自 `readContract`，固定某个 `blockNumber`，展示余额或仓位时同时标注“截至区块 N”；
   - indexer 列表区：来自后端 API，接口返回 `source` 与 `indexedBlockNumber`；落后时显示“同步中”，不要与直读数值假装来自同一快照。
3. 开放题可按以下模板审查：
   - 位置一：把链上 `balanceOf` 与索引器的历史列表相减显示“可用余额”，两者区块不同；改为关键数值直读并固定快照，列表仅作展示。
   - 位置二：多个查询各自使用 `latest`，慢响应可能覆盖新响应；改为先取共同区块号，并按 `blockNumber` 单调校验丢弃旧响应。

## 实践验收清单

- [ ] 页面读取来源清单列出了直读 RPC、receipt/event、索引器或自建 API 与本地缓存。
- [ ] 每个来源都标记了用途：快速反馈、最终确认或聚合展示。
- [ ] 多数据源分层图显示了各层的区块快照与同步进度。
- [ ] 至少一组关键字段已固定到同一个 `blockNumber` 读取，并写入返回元数据。
- [ ] 设计了索引器延迟时的提示文案、加载态与降级路径。
- [ ] 说明了如何防止旧区块响应覆盖新区块响应。
- [ ] 复盘明确指出页面上原有的错误一致性承诺，并写出分层修正方案。
