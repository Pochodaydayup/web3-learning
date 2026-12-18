# 第 5 章练习题参考答案

## 概念题

1. ① 钱包返回哈希只表示交易已构造并提交给钱包/节点，不代表节点一定接受或传播到网络；② 没有 receipt 就不能证明交易已被区块包含；③ 即使 included，也可能执行 revert、被确认前重组，或被同 nonce 交易替换。成功必须由 receipt `status`、规范链和确认策略共同证明。
2. `included` 表示 receipt 已出现，证据是包含 `blockHash`、`blockNumber` 和 `status` 的 receipt；`confirmed` 表示业务规定的确认深度已达到，需要检查该 `blockHash` 仍在规范链上并累计后续区块；`finalized` 表示达到目标链的最终性检查点或语义，需按主网或 L2 的实际支持查询，不能用固定等待时间模拟。
3. 它们是同一账户、同一 nonce 的竞争候选，规范链最多包含其中一笔；原交易上链后取消交易无法撤回它。加速和取消只是让另一笔候选先被包含。业务效果用 `opId` 标识一次用户意图，无论最终胜出的是哪个哈希，都只应用、展示或记账一次。
4. 订阅可能断线、重连、被限流或漏消息，订阅到新区块也不代表交易已包含；节点重启或负载均衡还会让订阅源变化。断线后应根据上次确认的区块号/哈希补查缺失区块与日志，再按候选哈希查 receipt，并按同 nonce 查是否有替代交易，不能假设“没收到消息就没变化”。

## 分析题

1. 问题在于 Watcher 把 txHash 当成唯一标识，未维护同 nonce 候选哈希族，也没有识别 replaced。改造：为业务意图创建 `opId`，记录 `(chainId, from, nonce)` 与 `hashes = [A, B]`；同时查询两个哈希及同 nonce 的规范交易，遇到 A 被替换、B 成功时更新胜出哈希，只应用一次业务效果，并通过通知/缓存让列表和旧哈希页面同步。
2. 原因是异步响应乱序，旧状态晚返回覆盖新状态。修复：① 为每次查询递增 `requestSeq` 或使用 `AbortController`，只接受最新请求结果；② 状态合并时按证据优先级/区块高度与确认数单调更新，除非明确进入重组处理；③ 将查询结果与 `chainId`、`opId`、`blockHash` 绑定，避免切链或切换交易后串写。
3. 提交前创建 `opId` 与 provisional 项并保存缓存快照，标记为 pending；不要直接改动已确认余额，可用 pendingBalance 单独展示。收到 `status = 0` 后按 `opId` 移除 provisional 记录并失效相关查询，回滚临时扣减，保留失败收据；错误解码后显示“已上链但失败，gas 已消耗”的原因和下一步。还要保证失败路径和成功路径共享同一套回滚/收敛逻辑，避免只处理成功。
4. 不应立刻判定最终失败。若 receipt 的 `blockHash` 已不再是规范块，先将 confirmed/included 撤销，回到 pending/unknown，并同时检查所有候选哈希和规范链；若在合理等待窗口内新链出现相同交易，按新的区块号和哈希恢复 included；若一直查不到，可标记 dropped 并提示“状态未知”，允许用户重试查询、替换或取消，不要自动重发新交易。

## 代码题

1. 示例：
   ```ts
   type TxPhase = "idle" | "signing" | "pending" | "included" | "confirmed"
     | "finalized" | "rejected" | "reverted" | "replaced" | "dropped";
   type TxTracker = {
     chainId: number; opId: string; from: `0x${string}`; nonce?: number;
     hashes: `0x${string}`[]; phase: TxPhase;
     receiptBlockNumber?: number; receiptBlockHash?: string; confirmations?: number;
   };
   ```
2. 伪代码：
   ```ts
   async function isCanonicalReceipt(chainId: number, receipt: Receipt) {
     if (!receipt) return { ok: false, reason: "pending" as const };
     const canonical = await getBlockByNumber(chainId, receipt.blockNumber, false);
     if (!canonical) return { ok: false, reason: "node_lag" as const };
     if (canonical.hash !== receipt.blockHash) return { ok: false, reason: "reorg" as const };
     return { ok: true, reason: "canonical" as const, blockNumber: receipt.blockNumber };
   }
   ```
   返回 `reorg` 时不应用该 receipt，先进入重组处理并重新检查候选哈希与共同祖先。
3. 可返回 `{ kind, userMessage, nextAction }`：用户拒绝（4001）→「你已取消签名，未发送交易」→ 回 idle；余额不足 →「余额不足以覆盖金额和 gas」→ 建议充值或调整；模拟/执行 revert → 解码 `Error(string)`、`Panic(uint256)` 或 custom error → 展示原因，分别阻断发送或回滚 pending；RPC 超时/限流 →「网络暂时不可用，正在重试」→ 退避、切备源、继续按哈希查询。不要直接展示原始十六进制错误或把钱包拒绝记成链上失败。

## 实践验收清单

- [ ] `TxTracker` 包含 `chainId`、`opId`、`nonce`、候选哈希和明确的状态字段。
- [ ] 同一 `opId` 的 Watcher 单飞，过期请求不会覆盖新状态。
- [ ] 正常交易按 pending → included → confirmed 迁移，并记录 receipt 的区块哈希。
- [ ] 加速交易生成新哈希后，只应用一次业务效果，并正确标记 replaced。
- [ ] revert 路径会回滚 provisional 缓存，同时保留失败收据和可读提示。
- [ ] 重组场景能撤销 included/confirmed 并重新跟踪，乱序响应不会造成状态倒退。
- [ ] 至少覆盖用户拒绝、余额不足、revert 和 RPC 错误四类提示。
- [ ] 测试输出证明刷新或切链后 tracker 仍能与链上状态重新对账。
