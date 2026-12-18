# 第 4 章练习题参考答案

## 概念题

1. 确认深度衡量目标区块后累积了多少区块，用来按业务风险设置展示与结算门槛；`safe` 对应共识层较安全的检查点，`finalized` 表示已经达到协议最终性的区块。它们不是固定数字，因为以太坊主网、L2、侧链的共识机制和 RPC 实现不同，标签含义、更新频率与支持情况都要逐链核对。
2. 因为 `blockNumber` 不是区块的唯一身份，同一高度在重组前后可能对应完全不同、却仍合法的区块；日志内容也可能碰巧相同或高度范围来自不同负载均衡后端。只有对比 `blockHash` 与 `parentHash` 的连续性，才能确认日志属于当前规范链，发现边缘缺块和静默分叉。
3. 共同祖先是旧链和新链都承认的最后一个区块。它之后的数据在旧链上必须撤销、在新链上需要重新应用；从共同祖先重放，既能最小化回滚范围，也能保证所有派生状态按确定的区块顺序收敛到同一结果。
4. 回填处理历史区间，实时任务处理链头，两者如果没有切换点，可能在边界重叠造成重复，或因并行处理导致旧块覆盖新块；如果期间发生重组，历史任务拿到的分叉数据可能被当成规范数据写入。切换点必须比较同一高度的区块哈希，并用缓冲区按顺序衔接。

## 分析题

1. ① 收到 `X(12)` 后发现 `X.parentHash != C.hash`，暂停写入；② 从 RPC 拉取 `X` 的父块 `B'(11)`，再拉取父块，发现 `B'.parentHash == A.hash`；③ 比较本地区块日志，确认共同祖先是 `A(10)`；④ 把本地 `B(11)`、`C(12)` 标为 orphaned，回滚对应事件与余额，游标记回 `A(10)`；⑤ 按顺序重放 `B'(11)`、`X(12)`，校验每步父哈希并提交区块事务；⑥ 对新窗口做事件重算和主状态抽样对账。
2. 先验证来源与网络：检查两端 `eth_chainId`、区块高度、父哈希，并尽量对指定区块高度重复查询。若高度 99 相同、两个来源都持续给出不同高度 100 且高度 101 分别接在各自分支后，说明发生了重组或节点视图不同；选择信任来源或等权威检查点，按新链共同祖先重放。若其中一个来源的 `latest` 仍停在较低高度，可能是节点落后，应暂停使用该来源并补同步。若 `chainId` 不一致，说明是网络配置错误，应拒绝对应数据并修正路由。
3. ① 重组后旧分支事件未标记失效，列表仍有重复或幽灵记录；② RPC 超时导致某个区块被跳过，永久少了事件；③ 重试或回填重叠导致重复计数，余额与聚合持续偏大；④ 节点落后或负载均衡切换导致边界漏日志，但进程不报错；⑤ 事件解码升级失败被跳过，页面缺少部分数据；⑥ 缓存 key 没带 blockHash/版本，新数据写入后页面仍读旧值。

## 代码题

1. 示例：
   ```ts
   function isContinuous(prev: BlockHead | null, next: BlockHead) {
     if (!prev) return next.blockNumber === startBlock;
     if (next.chainId !== prev.chainId) return false;
     return next.blockNumber === prev.blockNumber + 1 && next.parentHash === prev.hash;
   }
   ```
   返回 `false` 时不要写入新区块；先把新块放入缓冲区，从两端区块头向上寻找共同祖先，确认是分叉还是 RPC 返回异常后再回滚重放。
2. 伪代码：
   ```ts
   async function findAncestor(storedHead: number, rpcHead: RpcBlock) {
     let h = storedHead;
     let cursor = rpcHead;
     while (h > 0) {
       const local = await getStoredCanonicalBlock(cursor.number, cursor.hash);
       if (local) return { ancestor: local, orphanFrom: local.number + 1, newBranch: rpcHead };
       cursor = await rpc.getBlockByHash(cursor.parentHash);
       h = cursor.number;
     }
     return { ancestor: null, orphanFrom: 0, newBranch: rpcHead }; // 需人工核对或全量重建
   }
   ```
   真实实现要循环拉取到共同高度、比较双端哈希，并限制最大回滚深度以防无限追父块。
3. 三条检查：
   ```sql
   -- 连续性：最近 N 个 canonical 块的 parent_hash 应对应前一块 block_hash
   SELECT b.block_number FROM blocks b LEFT JOIN blocks p
     ON p.chain_id = b.chain_id AND p.block_number = b.block_number - 1
    WHERE b.is_canonical AND (p.block_hash IS NULL OR b.parent_hash <> p.block_hash);

   -- 事件重算余额
   SELECT holder, token, SUM(delta) FROM (
     SELECT to_addr AS holder, token, value AS delta FROM token_transfers WHERE is_canonical
     UNION ALL
     SELECT from_addr AS holder, token, -value AS delta FROM token_transfers WHERE is_canonical
   ) s GROUP BY holder, token;
   ```
   第三条在固定区块高度 `H` 调用 `balanceOf(address)`，与索引余额比较并把差异写入对账报告；样本应包含大户、零余额和新出现地址。

## 实践验收清单

- [ ] 模拟链包含明确的原链和分叉链，且共同祖先可被计算出来。
- [ ] 分叉到来时程序先暂停写入，没有直接覆盖原链数据。
- [ ] 旧分支区块被标记为 orphaned，canonical 查询不再返回旧事件。
- [ ] 游标退回共同祖先并核对了对应 `blockHash`。
- [ ] 新分支按区块号与父哈希顺序重放，区块内事件只应用一次。
- [ ] 漏块测试能在缺口处停止并报警，而不是继续写入后续区块。
- [ ] 对账报告包含区块连续性、余额重算差异和重复事件数量三项。
- [ ] 复盘记录了受影响交易、回滚范围、恢复步骤和失败过的尝试。
