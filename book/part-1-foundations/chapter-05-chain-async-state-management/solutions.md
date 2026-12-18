# 第 5 章 前端状态管理里的链上异步模型 · 练习题参考答案

## 概念题

1. 因为一笔链上动作跨钱包、RPC、交易池、打包、执行、确认和数据同步，需区分等待签名、pending、included、confirmed、failed、replaced 等阶段；三段式会混淆“已广播”“已打包”“执行失败”和“数据未同步”。
2. 链上确认只说明交易在区块中达到确认深度；页面数据还要等节点、索引器或缓存更新并完成状态回读。两者有独立时钟，所以交易确认后页面仍可能暂时显示旧值。
3. 因为重试可能是重播同一笔、同 nonce 替换（加速或取消），也可能是用新 nonce 新发一笔并导致业务重复执行；而且超时可能只是 pending 而非失败。重试前必须核对 nonce、receipt 和交易池，关键业务还要在合约中加幂等标记。
4. 因为多个系统的延迟和重组无法消除，链上确认、索引器、缓存不会在同一时刻一致。前端应允许展示层暂时滞后或乐观更新，但必须通过状态回读和历史补拉最终收敛到真实状态。

## 分析题

1. 签名后立刻显示“成功”的风险：
   - 签名返回只代表钱包同意并准备广播，交易仍可能广播失败、pending、被替换或执行回滚；
   - 用户若据此再次操作，会用新 nonce 发第二笔，造成重复质押或重复领取；
   - 应只在拿到哈希后显示“已提交”，在达到确认数并回读状态后才显示“已确认”，同时持久化哈希、nonce 和业务动作 ID。
2. 索引器落后几个区块时的过渡设计：
   - 余额、可提现金额等关键值直接回读链上状态，不等待索引器；
   - 列表或聚合数据标注“索引同步中（已到区块 N）”，保留旧快照或骨架屏，避免显示空列表或零余额；
   - 交易确认后主动触发索引刷新或轮询，落后超过阈值时提示延迟，并提供直读兜底。
3. speed up 替换后最常见的问题：
   - 前端只盯旧哈希会永远 pending，因为旧 nonce 已被新交易占用，旧哈希不会再有 receipt；
   - 若把替换误判为失败并引导重试，可能用新 nonce 重复执行业务；
   - 应监听 `onReplaced` 或同 nonce 变化，更新当前哈希、标记旧交易为 replaced，继续追踪新哈希；业务动作 ID 保持不变，最终以生效交易为准。

## 代码题

1. 思路：用带数据的联合类型描述每个阶段，替换和丢弃也显式建模。
   ```ts
   type TxState =
     | { phase: "idle" }
     | { phase: "awaiting_signature" }
     | { phase: "pending"; hash: `0x${string}`; nonce: number }
     | { phase: "included"; hash: `0x${string}`; blockHash: `0x${string}`; confirmations: number }
     | { phase: "confirmed"; hash: `0x${string}`; blockNumber: bigint }
     | { phase: "failed"; hash: `0x${string}`; reason?: string }
     | { phase: "replaced"; oldHash: `0x${string}`; newHash: `0x${string}` }
     | { phase: "dropped"; hash: `0x${string}` };
   ```
2. 思路：按“谁提供证据”拆开 Staking 页的状态流。
   ```text
   钱包：idle → awaiting_signature → pending(hash, nonce)
   替换：pending → replaced(newHash) → pending(newHash)
   链上：pending → included(receipt, confirmations) → confirmed
   失败：included(status=0) → failed；reorg 则回到 pending/重新拉取
   数据：confirmed → 回读 balance/staked；索引器到块后刷新历史列表
   ```
3. 开放题可按以下方式审查并提交答案：
   - 找出两处误导提示，例如“签名后立刻显示成功”“只显示转圈不显示 pending 哈希”；
   - 分别改为阶段化文案，并补充区块浏览器链接、确认数状态和失败原因；
   - 在说明中写清：事件只触发刷新，`confirmed` 或重新聚焦时回读状态，替换时更新哈希且不重复发起业务。

## 实践验收清单

- [ ] 旧状态流与新状态流对比图明确区分 awaiting_signature、pending、included、confirmed、failed 与 replaced。
- [ ] 每个状态都有用户可见文案，不再用单一“加载中”覆盖所有阶段。
- [ ] 设计说明写明事件在哪个阶段触发刷新，以及何时用状态回读收敛。
- [ ] 明确了替换交易如何更新哈希、如何停止追踪旧哈希，以及如何避免重复业务。
- [ ] 说明了超时、刷新页面、切换账户或链之后的恢复方式。
- [ ] 检查了至少一处“把确认当成数据已同步”的风险，并给出过渡展示方案。
- [ ] 能解释为何同一业务动作不应因为等待超时就被当成失败并重新发起。
