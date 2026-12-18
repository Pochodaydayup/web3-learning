# 第 3 章练习题参考答案

## 概念题

1. 原始日志表保存链上证据，便于修复 ABI 和解码器后重放；事件表保存结构化事实与事件身份；实体表提供当前/历史业务对象查询；聚合表提供高频统计。若只能保留两层，应保留原始日志与事件表，因为它们是可重建其他层的基础；实体和聚合都能从事件重算，反之则不行。
2. 一笔交易可以发出多条日志，尤其当同一交易调用多个合约或循环触发相同事件时；仅用 `txHash` 会把多条独立事件当成同一条，也会在批量写入时发生主键冲突。事件身份至少应加上区块内 `logIndex`（并通常带 `blockHash` 和 `chainId`）。
3. 「先查再插」是应用层判断，并发重试或两个消费者同时执行时，两个请求都可能查到「不存在」然后各插一次；唯一约束由数据库在提交时原子判定，冲突即拒绝。幂等应让唯一约束兜底，并把判重与业务更新放在同一个事务里。
4. 以区块为提交单位是因为区块内的日志可能共同影响同一个实体，必须整块应用完才能对外宣称进度；`block_number` 表示高度，`block_hash` 判断是否属于同一条分叉，`last_log_index` 定位块内最后处理的日志。只记区块号无法做重组恢复，只记日志位置又可能把「块内半成品」误当可靠进度。

## 分析题

1. 先查事件表是否出现重复事件（同一 `block_hash`、`log_index` 或同一自然键有两行）；再检查处理事务是否把「事件插入」和「余额更新」分开提交；最后检查聚合更新是否是累加且没有去重保护。修复：补唯一约束、清理重复事件与错误余额、把事件去重和余额更新放进同一事务、从事件重算余额并增加对账检查。
2. 重启后如果游标已经停在块内第 5 条之后，可能只应用了部分事件，却把块内其余事件跳过；或者第 5 条日志的实体更新已写入、事务却失败了，导致事件与实体不一致。更稳的做法是以完整区块为事务边界：处理该块所有日志、写区块日志并推进 `(block_number, block_hash)`，任何一步失败都整块回滚重放。
3. `token_transfers`、`balances`、`raw_logs`、`blocks`、`checkpoints` 都要加 `chain_id`；余额表主键改为 `(chain_id, token, holder)`，事件唯一键改为 `(chain_id, block_hash, log_index)`；区块日志唯一键调整为 `(chain_id, block_hash)`，游标按 `(chain_id, source)` 拆分。所有查询、聚合和 API 都要求传入 `chainId`，跨链汇总必须显式按资产映射后再计算。
4. 逆运算在出现 `from == to`、销毁/铸造、重试重复应用、大整数精度截断、聚合使用不同舍入规则或中间版本混用时会失真；如果反向操作本身是事件，还可能因为缺少事件身份无法幂等。更稳方案是保留区块日志和快照，找到共同祖先后从快照重放受影响窗口，或者直接从 canonical 事件重算聚合，并把旧分支标记为 orphaned。

## 代码题

1. 核心键与索引：
   ```sql
   PRIMARY KEY (chain_id, block_hash, log_index);
   CREATE INDEX transfer_by_from ON token_transfers (chain_id, from_addr, block_number DESC, log_index DESC);
   CREATE INDEX transfer_by_to ON token_transfers (chain_id, to_addr, block_number DESC, log_index DESC);
   CREATE INDEX transfer_by_block ON token_transfers (chain_id, block_number);
   ```
   如果页面只查 canonical 数据，可让 `is_canonical` 参与部分索引或在查询中固定过滤。
2. 伪代码：
   ```ts
   await db.tx(async (tx) => {
     const inserted = await tx.insertEventIgnoreConflict(ev); // 唯一键冲突返回 false
     if (!inserted) return;
     if (ev.from !== ev.to) {
       await tx.addBalance(ev.chainId, ev.token, ev.from, -ev.value);
       await tx.addBalance(ev.chainId, ev.token, ev.to, ev.value);
     }
     await tx.upsertBlockAndCheckpoint(ev.blockNumber, ev.blockHash, ev.logIndex);
   });
   ```
   实际实现必须在整块结束时提交 checkpoint，本段示意的是块内事务；多事件批处理时使用块级事务。
3. 示例思路：
   ```sql
   SELECT date_trunc('day', to_timestamp(b.timestamp)) AS day,
          sum(t.value) AS volume
   FROM token_transfers t
   JOIN blocks b ON b.chain_id = t.chain_id AND b.block_hash = t.block_hash
   WHERE t.is_canonical AND b.is_canonical
   GROUP BY 1;
   ```
   物化视图应只读取 canonical 事件与区块，刷新后与明细重算对账；区块时间戳需来自区块表，不能依赖入库时间。

## 实践验收清单

- [ ] 五张表已建立，主键和唯一约束包含 `chain_id` 与区块内日志位置。
- [ ] 重复导入同一批事件后，事件行数、余额和聚合结果保持不变。
- [ ] 处理函数在同一个事务里完成事件写入、实体更新和 checkpoint 推进。
- [ ] 已完成一次模拟重组，并验证旧块事件不再参与查询与聚合。
- [ ] 三条自检 SQL 均能运行，能显示余额总和及事件重算差异。
- [ ] 物化视图/聚合与明细 SQL 的结果逐日一致。
- [ ] 文档明确区分证据层与可重建派生层，并记录一次失败与修复过程。
