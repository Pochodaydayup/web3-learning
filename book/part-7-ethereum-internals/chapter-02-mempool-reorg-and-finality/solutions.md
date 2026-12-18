# 第 2 章练习题参考答案：Mempool、重组与最终性

## 概念题

1. **mempool 是各节点本地的候选集合，不是全局先进先出队列。** 打包者会按有效小费、bundle 收益、nonce 依赖和自身策略选择交易，不同节点看到的集合也不同。
2. **进块只代表交易在当前链头的一个分支上执行过，仍可能被浅重组替换。** 在达到最终性之前，后续确认只能不断降低回滚概率，不能把它变成绝对事实。
3. **重组是节点把主链链头切换到另一条分支，最近若干区块被替换。** 产品层会出现回执消失、状态闪回、通知重复或漏发，索引器与前端必须支持回退和重放。
4. **最终性用检查点投票与罚没把回滚变成极高经济代价。** 通知、交易所入账、桥释放资产和账务结算一旦触发就难以追回，必须等待足够确认，资金结算则应等待 `finalized`。

## 分析题

1. 首个区块即发奖励会把“概率性上链”误当成结算：
   - 浅重组可让奖励交易回到 mempool 或换块，但奖励已经发出，攻击者可能保留奖励并重新支配原资产；
   - 若前端不校验 `blockHash`，会先显示成功再回退，造成重复发奖或账务错乱；
   - 正确做法是按金额与不可逆程度设置确认门槛，大额奖励等待 `finalized`，并把发放动作做成幂等。
2. 确认数表达的是区块深度带来的稳定度，而非协议开关：
   - 每多一个后续区块，推翻该历史的深度和成本上升，重组概率下降；
   - 在最终化之前它始终是概率判断，遇到网络分区、客户端故障或攻击仍可能深重组；
   - 确认数按区块数计算，遇到 missed slot 时同样确认数对应的等待时间会变长，因此真正结算仍应看 `finalized`。
3. 这说明交易原先所在分支被重组，而不是交易内容本身必然失败：
   - 交易曾出现在区块 A，其 `blockHash` 后来不再是规范主链同高度的区块哈希；
   - 原 receipt 与 logs 可能返回空，或稍后在同一笔哈希下出现新的 `blockNumber` 与 `blockHash`；
   - 系统应保存 `(blockNumber, blockHash, parentHash)`，发现不一致就回退索引游标，按新主链重放并保持业务副作用幂等。

## 代码题

1. 用可回退状态机而不是布尔值表达交易生命周期：
   ```ts
   type TxPhase =
     | { name: "broadcast"; hash: `0x${string}` }
     | { name: "pending"; hash: `0x${string}`; nonce: number }
     | { name: "included"; hash: `0x${string}`; blockNumber: bigint; blockHash: `0x${string}`; status: "success" | "reverted" }
     | { name: "confirmed"; hash: `0x${string}`; blockNumber: bigint; blockHash: `0x${string}`; confirmations: number }
     | { name: "finalized"; hash: `0x${string}`; blockNumber: bigint; blockHash: `0x${string}` }
     | { name: "reorged"; hash: `0x${string}`; lastBlockHash: `0x${string}` }
     | { name: "replaced"; hash: `0x${string}`; replacementHash: `0x${string}` };
   ```
2. 观察一笔真实交易时记录时间线与证据：
   - 广播时刻保存哈希与 RPC 来源，轮询 `eth_getTransactionReceipt` 直到首次非空；
   - 记录首次 receipt 的 `blockNumber`、`blockHash`、`status`，并定期读取当前主链同高度区块哈希做比对；
   - 每秒或每块更新确认数 `head - blockNumber + 1`，同时读取 `finalized` 标签直至其高度覆盖交易区块；
   - 示例记录：`t+0s 广播`、`t+14s 进入 #N`、`t+26s 2 确认`、`t+13min finalized`；若哈希变化则标记 `reorged` 并继续追踪。
3. 面向用户的展示层建议写成三档，并说明取舍：
   - “已提交”：拿到交易哈希，但节点可能尚未传播，允许用户查看或替换；
   - “已上链”：已有 receipt 且区块哈希仍在主链上，仅证明当前分支执行过；
   - “已最终确认”：交易区块不高于 `finalized`，可触发发货、入账等不可逆副作用；
   - 示例文案应避免把“1 个确认”说成永久成功，并在重组时允许 UI 从“已确认”退回“重新打包中”。

## 实践验收清单

- [ ] 选定了一笔本人发出的交易，并记录其从广播、进入区块到累计确认的时间线。
- [ ] 时间线包含交易哈希、区块号、区块哈希与首次 receipt 状态，而非只有“成功”二字。
- [ ] 已检查当前前端或产品 UI，指出它把哪些状态层次混在了一起。
- [ ] 给出了包含“已广播、待打包、已上链、确认中、已最终确认、被替换或重组”的状态机或草图。
- [ ] 状态机允许从已确认回退到重组态，并说明如何跟踪同 nonce 的替换交易。
- [ ] 为不同业务场景写明了确认门槛，例如普通展示、普通交互与资金结算。
- [ ] 一页说明清楚指出产品最需要哪一层确认语义，以及为什么不能只显示 success 或 failed。
