# 第 1 章练习题参考答案：交易、区块与状态

## 概念题

1. **nonce 用来防重放并给同一外部账户的交易定序。** 每成功执行一笔交易 nonce 就递增，同一 nonce 不会重复生效，而后序 nonce 必须等前序先上链。
2. **mempool 只是节点本地的候选等待区，不是共识后的结果区。** 交易在其中仍可能因费用、替换、过期或状态变化被丢弃，也可能被重组回退。
3. **receipt 记录单笔交易的执行摘要，主状态记录真正生效的账户与存储结果。** receipt 回答“这笔交易怎样执行、发了哪些日志”，主状态回答“业务结果现在是什么”。
4. **stateRoot 是区块执行后全局账户状态树的 32 字节承诺。** 它让节点用极小的摘要比较状态，并让轻客户端借助证明验证某个账户或存储值。

## 分析题

1. 先查同一发送者的 nonce 连续性：
   - 第一笔若因费用过低、`maxFeePerGas` 低于 `baseFeePerGas`、余额或 gas 估算问题卡住，后序 nonce 即使费用更高也不能越过它执行；
   - 第一笔可能已被同 nonce 的替换交易顶掉、被节点丢弃，或仍在某个节点的 mempool 中等待传播；
   - 第二笔迟迟不上链时，应按 `(发送者, nonce)` 找到当前有效交易，检查前序缺口并决定等待、加速或取消。
2. 交易哈希只证明节点曾接收或转发过这笔已签名交易：
   - 它可能一直停留在 mempool；
   - 可能被同 nonce 交易替换；
   - 上链后也可能 `status = 0` 回滚，或在浅重组后换块、消失；
   - 因此业务成功至少要核对 receipt 的 `status`、确认门槛，并回读合约主状态。
3. 只依赖事件而忽略主状态会出现四类问题：
   - 索引器或前端缓存落后、漏事件，页面显示与真实 storage 不一致；
   - 重组会让旧区块事件消失或换位置，若不按区块哈希回退便可能重复记账；
   - 同签名事件可能来自其他合约，只按 topic 监听而未校验 `address` 会被误导；
   - 事件只表达执行时的通知，不能替代后续交易写入后的最新主状态，关键业务应固定区块回读。

## 代码题

1. 思路：用交易哈希读取交易与 receipt，记录关键字段与日志摘要。
   ```ts
   const tx = await publicClient.getTransaction({ hash });
   const receipt = await publicClient.getTransactionReceipt({ hash });
   console.log({
     from: tx.from, nonce: tx.nonce, to: tx.to, value: tx.value, input: tx.input,
     gasLimit: tx.gas, maxFeePerGas: tx.maxFeePerGas,
     maxPriorityFeePerGas: tx.maxPriorityFeePerGas,
     blockNumber: receipt.blockNumber, status: receipt.status,
     gasUsed: receipt.gasUsed, logs: receipt.logs,
   });
   ```
2. 一页复盘可按七段展开，并附可核对证据：
   - 构造与签名：记录 `from`、`nonce`、`to`、`value`、`input`、`chainId`；
   - 广播与等待：记录 RPC 返回哈希的时间、是否经历替换或重广播；
   - 打包：记录区块号、区块哈希、交易在区块中的位置；
   - 执行：核对 receipt 的 `status`、`gasUsed`、`effectiveGasPrice`；
   - 状态与日志：解码 `logs`，再按相同区块号回读 storage；
   - 确认：记录后续确认数及是否达到 `safe`、`finalized`；
   - 结论：分别标明“已执行成功”和“结果已可依赖”。
3. 用任意 JSON-RPC 客户端读取区块，并把字段映射回执行链路：
   ```ts
   const block = await publicClient.getBlock({ blockNumber: 21_000_000n });
   const fields = {
     parentHash: block.parentHash,       // 链接父块，确定链上位置
     timestamp: block.timestamp,         // 执行上下文时间
     gasLimit: block.gasLimit,           // 区块容量上限
     gasUsed: block.gasUsed,             // 本块实际执行消耗
     baseFeePerGas: block.baseFeePerGas, // 本块基础费
     stateRoot: block.stateRoot,         // 执行后的全局状态承诺
     transactionsRoot: block.transactionsRoot, // 交易列表承诺
     receiptsRoot: block.receiptsRoot,   // 收据列表承诺
   };
   ```

## 实践验收清单

- [ ] 选定了一笔可查证的真实交易，并记录发送账户、nonce、to、value 与 input data。
- [ ] 记录的交易基础字段与区块浏览器或 RPC 返回一致，能定位到具体区块号与区块哈希。
- [ ] 已读取 receipt，并明确标注执行状态、实际 gas 使用与所在区块。
- [ ] 若交易产生事件，已列出日志地址、主题与主要参数，并完成了解码或对应说明。
- [ ] 已重新读取合约主状态，证明交易造成的业务变化确实存在。
- [ ] 复盘文档按“构造、签名、广播、打包执行、receipt、状态确认”串成完整链路。
- [ ] 结论中清楚区分了交易哈希、执行成功与达到业务可依赖状态三件事。
