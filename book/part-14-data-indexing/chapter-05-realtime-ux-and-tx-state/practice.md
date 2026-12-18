# 第 5 章项目实践

## 实践目标

实现一个小型交易状态机与 Watcher，并通过可控的模拟链或测试网，验证 pending、同 nonce 替换、revert、乐观更新回滚与重组这几条关键路径。

## 操作步骤

1. 定义一个本地 store，保存 `TxTracker`：`chainId`、`opId`、`from`、`nonce`、`hashes`、`phase`、receipt 的区块号与哈希、确认数。
2. 构造一个可控的 mock RPC，能按哈希返回 pending、receipt、`status = 0`、未知或“区块哈希不再 canonical”等响应，并模拟响应延迟。
3. 实现 `track(opId, hashes)` 与 `tick()`：同一 `opId` 只保留一个进行中的查询；每个请求带递增序号，过期响应直接丢弃。
4. 模拟第一笔交易 A：从 signing 进入 pending，返回 receipt `status = 1`，确认数未达到阈值时保持 included，达到阈值后转 confirmed。
5. 模拟加速：为同一 nonce 生成哈希 B；让 mock RPC 让 B 先出现 receipt、A 返回未知，验证 Watcher 将 A 标为 replaced、业务效果只应用一次。
6. 模拟 revert：让 receipt 返回 `status = 0`，验证 optimistic 条目被移除、余额回到原值，用户看到解码后的失败原因。
7. 模拟重组：先让 A 在区块 100 成功进入 confirmed 候选，再让区块 100 的 `blockHash` 变化、A 在新链返回未知；验证状态撤销 included/confirmed 并重新进入跟踪。
8. 模拟乱序响应：让第一次请求延迟 2 秒返回 pending、第二次请求先返回 confirmed，确认最终不会被旧结果覆盖。
9. 为每条路径写一条断言，输出状态迁移日志和最终 store 快照。

## 交付物

1. 一份可运行的 Watcher 或可复查的伪代码实现，包含状态迁移函数与请求序号处理。
2. mock RPC 响应表和五条模拟场景的记录（正常、替换、revert、重组、乱序）。
3. 乐观更新的回滚代码或伪代码，说明 provisional 与 confirmed 数据如何分离。
4. 错误分类表：原始错误、用户文案、下一步操作，至少覆盖四类错误。
5. 一份终端输出或测试报告，证明每条场景最后都收敛到正确的 `phase` 与唯一次数的业务效果。
