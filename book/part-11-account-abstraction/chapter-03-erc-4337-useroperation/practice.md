# 第 3 章项目实践

## 实践目标

在测试网上用 Bundler 发送一笔真正的 UserOperation：观察它从估算、发送、打包到回执的全过程，分清 userOpHash、tx hash 与事件，并判断 gas 由谁支付。

## 操作步骤

1. 选定一条支持 ERC-4337 的测试网（例如 Sepolia）和一个智能账户 SDK 或 Bundler RPC 端点。
2. 查明你使用的 EntryPoint 版本与地址，记录 Bundler 返回的 `eth_supportedEntryPoints`。
3. 记录智能账户初始状态：地址、是否已部署、nonce、余额。
4. 构造一笔 UserOperation：
   - 可以是单笔调用，也可以是 `executeBatch` 的两笔调用；
   - 如果条件允许，接入一个测试 Paymaster，记录它的存款与赞助策略。
5. 先调用 `eth_estimateUserOperationGas`，保存返回的 gas 估算值。
6. 发送 UserOperation，记录 userOpHash；轮询 `eth_getUserOperationReceipt`，记录：
   - 最终上链的 tx hash、区块号、`actualGasCost`；
   - `UserOperationEvent` 中的 success、sender、paymaster；
   - 如果失败，记录 Bundler 或 EntryPoint 返回的 AA 错误码。
7. 对比交易发送者（Bundler）与智能账户的 nonce 变化，确认账户是否在本次操作中完成部署。
8. 写一段复盘：哪些错误在模拟阶段被拦下，哪些直到上链才暴露。

## 交付物

1. 一份 UserOperation 字段表（至少包含 sender、nonce、callData 摘要、gas 字段、paymaster、签名）。
2. userOpHash、tx hash、区块号与回执摘录。
3. 一张「模拟 → 上链 → 执行 → 结算」时间线。
4. 一页错误排查笔记：至少包含一个 AA 错误码或回滚的定位过程。
