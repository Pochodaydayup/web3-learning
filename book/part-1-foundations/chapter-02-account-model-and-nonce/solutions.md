# 第 2 章 账户模型与 Nonce · 练习题参考答案

## 概念题

1. 最核心的差异是控制权与发起权：EOA 由私钥控制，能主动签名发起交易并支付 gas；合约账户没有主动发起能力，只能被其他账户调用后按代码执行。EIP-7702 之后 EOA 也能把执行委托给代码，因此判断账户类型不能只看 `code.length`。
2. 对 EOA，交易 nonce 必须等于账户当前 nonce，每被区块收录执行一笔就加一（即使执行回滚也会递增），因此同一账户的交易严格有序。同一份已签名交易再次广播时 nonce 已过旧，无法在同链同账户重复执行；跨链重放还要靠 `chainId`（EIP-155）约束。
3. 因为同一账户的交易是连续编号队列。前一笔 nonce 未上链会形成空洞，后续更高 nonce 的交易只能停留在 queued 或 pending 状态，节点不会让它们绕过前序交易执行。
4. 二者本质上都是“用同一个 nonce 再发一笔手续费更高的交易参与竞争”。加速保留 `to`、`data`、`value` 并提高费用；取消通常发送一笔 0 ETH 自转账。替换交易先被区块收录，原交易才永久失效。

## 分析题

1. 后一笔 gas 更高也不能跳过 nonce 队列：
   - 若前一笔 nonce 更低，但手续费不足、未被传播、被丢弃或仍在等待，高 nonce 的后一笔就只能排队；
   - 排查时同时查看 `latest` 与 `pending` nonce、两笔交易的 nonce 和所在区块，确认前序是否已上链或被替换；
   - 解决方式是对前序交易重播、加速或替换，而不是只给后一笔加价。
2. 钱包的“取消”不是删除交易，而是同 nonce 竞争：
   - 钱包会构造一笔同 nonce 的 0 ETH 自转账，即 `to` 为自己、`value` 为 0、无业务 data，并提高费用；
   - 它若先被区块收录，原交易就失去执行机会，所以链上会看到一条 0 金额自转账；
   - 如果原交易已经上链，取消交易反而会因 `nonce too low` 失败。
3. 因为 nonce 直接决定交易能否被接受、按什么顺序生效、能否替换或取消，以及并发发送会不会互相覆盖：
   - 钱包自动填 nonce 往往依赖节点对 `latest` 或 `pending` 的视角，连续快速点击可能拿到同一个 nonce；
   - 同一 EOA 的写操作应串行、使用本地 nonce 管理或持久化队列，不能当作无状态 HTTP 请求并发发送；
   - 排查卡单、批量写操作、重试和业务签名防重放时，都必须把 nonce 当作协议层状态来理解。

## 代码题

1. 思路：读取已上链与节点 pending 视图下的 nonce，再与浏览器中最近一笔交易的 nonce 对照。
   ```ts
   const address = "0xYourAddress" as const;
   const latest = await publicClient.getTransactionCount({
     address,
     blockTag: "latest",
   });
   const pending = await publicClient.getTransactionCount({
     address,
     blockTag: "pending",
   });
   console.log({ latest, pending });
   // 最近一笔已上链交易的 nonce 应为 latest - 1；若 pending > latest，说明池中还有待打包交易。
   ```
2. 思路：同 nonce 的两笔交易共享顺序位置，只有费用和发送目标等字段不同。
   ```ts
   const nonce = await publicClient.getTransactionCount({
     address,
     blockTag: "pending",
   });
   const original = {
     to: recipient,
     data: "0x",
     value: 0n,
     nonce,
     maxFeePerGas: 30_000_000_000n,
     maxPriorityFeePerGas: 1_000_000_000n,
   };
   const replacement = {
     ...original,
     maxFeePerGas: 45_000_000_000n,
     maxPriorityFeePerGas: 2_000_000_000n,
   };
   console.log({ original, replacement, sameNonce: original.nonce === replacement.nonce });
   ```
3. 开放题可按以下步骤验收：
   - 选同一个 `from`、nonce 分别为 `n` 与 `n + 1` 的两笔已上链交易，记录区块号与区块内交易顺序；
   - 示例结论：两笔可以落在同一区块，但区块内仍按 nonce 递增执行；若分属不同区块，`n + 1` 所在区块不会早于 `n`；
   - 若 `n` 执行回滚，nonce 仍会加一，所以后一笔仍可继续执行。

## 实践验收清单

- [ ] 交易序列表包含两笔交易的 nonce、max fee、priority fee 与最终区块号。
- [ ] 能解释两笔交易为何按 nonce 顺序处理，而不是按发送时间或 gas 高低。
- [ ] 区分了 `latest` nonce 与 `pending` nonce，并记录了两者差异。
- [ ] 若执行了加速或取消，能说明它使用了同一个 nonce，并记录新旧哈希。
- [ ] 记录并解释了至少一种常见错误，如 `nonce too low`、`replacement transaction underpriced`。
- [ ] 复盘写明了前端对同账户写操作应串行或使用本地 nonce 管理，不能直接并发。
- [ ] 复盘说明刷新页面后应恢复未完成交易记录，而不是盲目重发一笔新 nonce 交易。
