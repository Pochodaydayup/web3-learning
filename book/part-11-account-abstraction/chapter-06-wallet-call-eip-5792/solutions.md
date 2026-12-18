# 第 6 章练习题参考答案

## 概念题

1. `wallet_call` 返回的是批次 ID（用于 `wallet_getCallsStatus` 查询），不是链上交易哈希。`waitForTransactionReceipt` 只接受交易哈希，所以不能直接传入；应先用批次 ID 轮询状态，拿到 `receipts` 里的 `transactionHash` 后再按需查交易回执。
2. 它解决「dApp 事先不知道钱包支持哪些能力」的问题，例如是否支持原子批处理、代付服务。能力取决于钱包实现与底层账户，同一条链上也可能不同，必须按链（并通常按账户）查询。
3. 原子批处理是所有调用在同一交易内一起成功或一起回滚，通常由智能账户的批量执行或 7702 委托后的批量代码支撑；非原子批处理是多笔交易依次发送，由普通 EOA 钱包逐笔执行，可能部分成功部分失败。
4. 100 表示待处理（钱包已接收、尚未上链或确认）；200 表示已确认成功；400 表示失败或被拒绝；500 表示已上链但回滚。部分规范版本还可能定义 600 表示部分回滚，具体以最新状态码表为准。

## 分析题

1. 钱包会按多笔交易依次发送：可能 `approve` 成功而 `swap` 失败，用户停在「已授权但未兑换」的半成品状态。前端应先检查 `atomicBatch` 能力；如果业务必须原子且钱包不支持，就明确提示用户而不是静默降级；如果接受非原子，则要逐笔展示结果并提供只重试失败步骤的入口。
2. 用户切到另一条链后，旧能力可能不适用（例如那条链不支持原子批量或代付），前端会错误地提交请求或错误展示功能。修正：缓存键至少包含 `chainId + account`，监听链/账户变化事件，变化时清空缓存并重新调用 `wallet_getCapabilities`。
3. 提交前把批次 ID 与业务上下文（账户、链、调用摘要、时间）持久化；重新打开后先读取记录，再调用 `wallet_getCallsStatus` 恢复状态，而不是重新提交。若查询返回未知 ID 或超时，展示「状态未知/继续查询」并提供人工入口；只有确认状态为失败且未执行时才允许重新发起。

## 代码题

1. 伪代码（参数以钱包文档为准，并区分方法不支持、用户拒绝与能力不足）：
   ```ts
   async function runBatch(provider, account, calls) {
     const { id } = await provider.request({
       method: "wallet_call",
       params: [{ from: account, chainId: "0x1", calls }],
     })
     let delay = 1000
     for (let i = 0; i < 20; i++) {
       const s = await provider.request({ method: "wallet_getCallsStatus", params: [id] })
       if (s.status !== 100) return { id, status: s }
       await sleep(delay); delay = Math.min(delay * 2, 10000)
     }
     return { id, status: { status: "unknown" } }
   }
   ```
2. 参考（600 是否定义以规范为准；重试要结合每笔调用是否已成功）：
   ```ts
   const MAP = {
     100: { ui: "pending", terminal: false, canRetry: false },
     200: { ui: "success", terminal: true, canRetry: false },
     400: { ui: "failed", terminal: true, canRetry: true },
     500: { ui: "reverted", terminal: true, canRetry: false },
   }
   const mapCallsStatus = (code: number) =>
     MAP[code] ?? { ui: "unknown", terminal: false, canRetry: false }
   ```
3. 伪代码（调用方按 `partial` 展示「授权成功、兑换失败」并只重试失败步骤）：
   ```ts
   async function sequentialFallback(sender, calls) {
     const results = []
     for (const call of calls) {
       try {
         const hash = await sender.sendTransaction(call)
         const receipt = await sender.waitForTransactionReceipt({ hash })
         results.push({ hash, ok: receipt.status === "success" })
         if (receipt.status !== "success") break
       } catch (e) { results.push({ ok: false, error: e }); break }
     }
     return { results, partial: results.some(r => r.ok) && results.some(r => !r.ok) }
   }
   ```

## 实践验收清单

- [ ] 页面能调用 `wallet_getCapabilities` 并按当前链展示能力。
- [ ] 支持 EIP-5792 时能提交批次并拿到批次 ID，且没有把它当 txHash 使用。
- [ ] 刷新页面后能从持久化记录恢复并继续查询状态。
- [ ] 模拟 provider 覆盖了 `100 → 200`、`100 → 500` 与能力不足三条路径。
- [ ] 不支持 EIP-5792 时能走逐笔降级，并正确展示部分成功。
- [ ] 需要原子性的业务流程不会静默降级为非原子。
- [ ] 状态机图中每个状态都有对应的 UI 提示与可执行操作。
- [ ] 至少对比测了两个钱包或 mock 环境，并记录支持差异。
