# 第 1 章练习题参考答案

## 概念题

1. `address` 是发出日志的合约地址；`topics` 是用于过滤的索引槽，通常以事件签名哈希开头；`data` 是未索引参数的 ABI 编码。日志只记录某次执行发出的事件，不表达之后发生的状态变化，也不包含没有声明事件的变更，因此不能当成当前状态快照。
2. `topic0` 通常是规范事件签名的 Keccak-256 哈希，例如 `keccak256("Transfer(address,address,uint256)")`。没有 `indexed` 的参数被编码在 `data` 中，不能通过 `topics` 直接过滤；只能在拿到日志后解码筛选，或者修改合约事件设计。
3. ① 浏览器每次打开都重复扫描，延迟和流量不可控；② RPC 往往限制区块范围、结果数量或请求频率，公共 RPC 还会限流；③ 区块范围太大可能超时或被截断；④ 前端暴露 RPC 凭据、无法后台持续补数据，也难以保证多次请求处于同一链上快照。
4. 因为同一区块号在不同分叉上可能有不同内容。只记区块号，发生重组后无法判断已写入的数据属于哪条链、应该从哪里回滚；记录 `blockHash` 后可以比较父哈希与新链，找到共同祖先，并把不一致的区块标记为待回滚或重放。

## 分析题

1. 建议排查：① 原始日志表是否缺少该笔 `Transfer`，检查游标、扫描窗口和 `topic0`；② 该笔日志是否因唯一键和幂等逻辑写入了错误实体，检查事务和聚合更新；③ 是否在重组后未回滚旧日志，检查 `blockHash` 是否仍是规范链；④ 解码是否把金额、地址或小数位处理错；⑤ 是否把内部转账、特殊代币机制或非标准事件漏掉。若链上 `balanceOf` 与索引结果在固定区块高度不一致，应回读主状态并以此为准，同时定位索引偏差。
2. 把固定窗口改成自适应窗口：先请求当前 `[cursor+1, min(cursor+window, head)]`；若遇到范围或结果超限错误，按二分或减半缩小窗口；若成功且返回量正常，再逐步放大窗口。每次成功只把游标推进到实际处理完的区块，并记录该区块的 `blockHash`；对空日志区块也要推进游标，避免卡住或重复扫描。
3. 跳过会让日志失去可追溯性，而且聚合与业务状态会产生永久缺口，表面上却没有任何告警。应先把原始日志写入 `raw_logs`，把解码错误写入错误表并上报指标；对可识别的新版 ABI 更新解码器后重放这些日志，必要时暂停推进该合约的派生游标，避免静默漏数。

## 代码题

1. 规范签名是 `Transfer(address,address,uint256)`，对 UTF-8 字节做 Keccak-256 得到 `topic0`。若 `topics[0]` 匹配，`from` 取 `topics[1]` 的后 20 字节，`to` 取 `topics[2]` 的后 20 字节，`value` 用 ABI 解码 `data` 的第一个 `uint256`；写代码时优先使用 ABI 解码器并在解码后校验地址与数值类型。
2. 伪代码：
   ```ts
   let window = 2_000;
   while (cursor < head) {
     const to = Math.min(cursor + window, head);
     try {
       const logs = await getLogs({ fromBlock: cursor + 1, toBlock: to });
       const blockHash = await getBlockHash(to);
       await applyAndCheckpoint(logs, to, blockHash); // 同一数据库事务
       cursor = to;
       window = Math.min(window * 2, 10_000);
     } catch (err) {
       if (isRangeOrLimitError(err) && window > 1) window = Math.max(1, Math.floor(window / 2));
       else throw err;
     }
   }
   ```
   真实实现还要加退避、最大重试、固定数据源与区块哈希校验。
3. 唯一键可用 `(chain_id, block_number, log_index)`，或者 `(chain_id, block_hash, log_index)`；如果同时保留 `tx_hash` 做追踪，也仍以区块内日志位置作为幂等主键。插入时使用唯一约束配合 `ON CONFLICT DO NOTHING`，聚合表则依靠「事件已应用」标记或事务内的去重检查，保证同一日志最多计数一次。

## 实践验收清单

- [ ] 能展示一次真实 `eth_getLogs` 请求参数和原始日志 JSON。
- [ ] 至少成功解码 5 条 `Transfer` 日志，并列出 `from`、`to`、`value`。
- [ ] 建表主键包含链 ID、区块号和日志序号，重复写入不增加行数。
- [ ] 能按地址查询转账列表，并按区块号与日志序号稳定排序。
- [ ] 演示了至少一次扫描窗口缩小或重试，并说明为什么需要可配置窗口。
- [ ] 文档中区分了原始日志、解码实体和主状态回读的职责。
- [ ] 没有出现乱码、静默跳过解码失败或把日志当余额真相的做法。
