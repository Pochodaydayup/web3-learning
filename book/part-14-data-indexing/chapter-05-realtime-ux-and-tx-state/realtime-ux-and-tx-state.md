# 实时 UX：交易状态机与乐观更新

在多数 dApp 里，发送一笔交易看起来只有三步：点按钮、钱包弹窗、等一个绿色的成功提示。代码也常常被压缩成一行：

```ts
const hash = await wallet.writeContract(request);
const receipt = await waitForTransactionReceipt({ hash });
```

但对用户来说，这条线远远没有那么直。钱包弹窗关掉后，交易可能还没被节点收到；收到了可能一直 pending；用户可能点加速；打包后可能 revert；成功后所在区块还可能在短时间内被重组。**前端展示的不是一个函数返回值，而是一份不断被链上事件修正的临时认知。**

这一章把这份认知拆成可设计的状态机、Watcher 和缓存策略。

## 先理解什么

前端开发者熟悉「乐观更新」：点“喜欢”时先把心形点亮，请求失败再取消；也熟悉用 `AbortController` 防止旧请求覆盖新结果。交易 UX 的难点是，这个“请求”可能持续几秒到几分钟，可能有多个哈希同时竞争，还可能被链重组推翻；而用户会盯着余额和列表，期待页面和自己的操作保持一致。

所以你需要比 `useMutation` 多一层的模型：**用户意图、交易候选、链上回执、确认深度、缓存展示**分别是什么，谁可以改变谁。

### 先把几个词钉牢

**交易哈希（Transaction Hash）**：一笔签名交易的哈希。它标识交易内容，但不证明交易已经被打包，更不证明执行成功。用户替换或取消交易时，会生成新的交易哈希；它们可能共享同一个发送账户和 nonce。

**Pending / 待处理**：这笔交易已经被交给钱包或 RPC，但客户端尚未看到成功的链上回执。它可能在节点间传播、在 mempool 等待，也可能已经被丢弃，或者已经被同一 nonce 的其他交易替换。前端的 `pending` 是一个 UI 状态，不代表全网对这笔交易有统一认识。

**Receipt / Included（已打包）**：通过交易哈希查询 receipt，拿到 `blockNumber`、`blockHash`、`status`、`gasUsed` 等字段，说明这笔交易已经被某个区块包含。`status = 1` 表示执行成功，`status = 0` 表示交易上链但执行 revert；两者都会消耗 gas，也可能推进 nonce。

**Confirmed 与 Finalized**：`confirmed` 通常表示交易所在区块之后又积累了业务规定的确认深度；`finalized` 表示区块达到了协议的最终性检查点。它们不是「成功」的同义词：一笔 revert 的交易也可能被确认；一笔刚 included 的成功交易也可能在确认前因重组而消失。不同链的最终性支持不同，要按链配置。

**Nonce 与替换/取消**：同一账户的交易按 nonce 排序，同一 nonce 最多只有一笔能进入规范链。用户想加速一笔 pending 交易时，钱包会用相同 nonce 发送一笔费用更高的替代交易；想取消时，通常用相同 nonce 发送一笔自己转给自己的 0 值交易。原交易和新交易是竞争关系，不是父子关系。

**事件订阅与轮询**：订阅（例如 WebSocket 上的 `eth_subscribe`）由节点在新区块或新日志出现时推送；轮询是客户端定时调用 `eth_getTransactionReceipt`、`eth_getBlockByNumber` 或 `eth_getLogs`。订阅延迟低，但断线、限流或节点重启期间可能漏消息；轮询实现简单，但费请求、延迟取决于间隔。

**Watcher**：一个独立于页面组件的跟踪器。它接收“这笔交易属于哪个链、哪些哈希属于同一个 nonce 候选集、用户想做什么”，然后持续查询链上状态、处理替换与重组、更新共享缓存，直到达到终止条件。Watcher 的价值在于：页面刷新、组件卸载、多个按钮观察同一笔交易时，不会各自重复请求、互相覆盖。

**乐观更新（Optimistic Update）**：在链上确认前，先在本地缓存里应用操作预期结果，让界面立即反馈。它必须是**可识别、可回滚**的：标记为 provisional、绑定操作 ID 和交易哈希族，并在失败、替换、超时或重组时撤回或修正。

### 先建立一个最小模型

把一笔交易画成状态机。下面是一个适合大多数 EVM dApp 的简化模型：

```text
idle
  │ 用户点击
  ▼
signing ──钱包拒绝/签名失败──▶ rejected（终止）
  │ 签名并广播
  ▼
submitted / pending ──RPC 拒绝──▶ submit_failed（可重试或终止）
  │ 收到 receipt
  ├──status=0──▶ reverted（链上失败，通常终止但保留 receipt）
  ▼
included（已打包，至少 1 个区块）
  │ 确认深度达到业务阈值
  ▼
confirmed（业务确认）
  │ 达到 finalized 或链不支持该标签
  ▼
finalized（最终态）

任何 pending/included 阶段都可能发生：
  · replaced：同 nonce 的另一笔交易先被包含
  · dropped：长时间查不到，可能已被节点丢弃
  · reorged：原 receipt 的区块不再是规范链，需要回查或重新进入 pending
```

有两个设计原则：

1. **每个状态要有证据。** `submitted` 的证据是钱包返回哈希或 RPC 接受响应；`included` 的证据是 receipt 及其 `blockHash`；`confirmed` 的证据是规范链上后续区块的确认深度；`finalized` 的证据是目标链支持的最终性区块标签或协议检查点。不要用「等待了 3 秒」「按钮变绿了」当证据。
2. **状态可能不是单调前进的。** 重组的出现会让 `included` 退回 `pending` 或 `replaced`；`included` 之前也可能从 `pending` 变成 `replaced`。因此 Watcher 要保留候选哈希族和上次观察到的 `blockHash`，而不是存一个 `isSuccess` 布尔值。

状态机之外，还需要一张“展示层投影”：

| 链上状态 | 给用户的主文案 | 可用的操作 | 缓存策略 |
|---|---|---|---|
| signing | 等待钱包确认 | 无 | 不改业务缓存 |
| pending | 已提交，等待打包 | 加速、取消、查看浏览器 | 标记临时变更，禁止再次提交同一意图 |
| included（已打包） | 已打包，等待确认 | 查看交易、刷新 | 可查询 receipt，但关键数据等确认 |
| confirmed | 已确认 | 查看详情、继续操作 | 失效相关查询，合入规范数据 |
| finalized | 已最终确认 | 无 | 可长期缓存/归档 |
| reverted | 执行失败 | 查看原因、重试 | 回滚临时变更，保留失败记录 |
| replaced | 已被新交易替换 | 查看新交易哈希 | 只保留胜出候选的业务效果 |
| dropped/unknown | 尚未找到交易 | 重发、提高费用、联系支持 | 回滚临时变更并保留哈希作排查 |

### 一个具体的例子

假设用户要在一笔兑换中支付 100 USDC，点击「确认兑换」后：

1. 钱包弹出签名窗口。前端状态为 `signing`，此时不改余额缓存。
2. 用户签名，钱包广播并返回哈希 `0xaaa...`，状态进入 `pending`。前端在兑换列表里插入一条 **provisional** 记录，标记 `clientOpId = op_123`、`hashes = [0xaaa]`，但不把它当成已确认成交。
3. 用户觉得太慢，点了钱包的“加速”。钱包用相同账户和 nonce 发了一笔更高费用的交易 `0xbbb...`。Watcher 发现同一 nonce 出现新哈希，把候选集合扩展为 `[0xaaa, 0xbbb]`，继续同时观察。
4. 区块 100 包含了 `0xbbb`，receipt 返回 `status = 1`。Watcher 确认 `0xaaa` 被替换，更新记录：交易哈希改为 `0xbbb`，业务效果只应用一次，列表里的 provisional 记录标记为 `included`。
5. 区块 102 到来时，后续区块达到业务要求的 2 个，记录变为 `confirmed`；前端让余额、成交列表等查询失效并重新拉取规范数据，或者用 receipt 中的最终值替换 provisional 值。
6. 如果区块 100 中 `0xbbb` 的 receipt 是 `status = 0`，列表条目变为 `reverted`，回滚第 2 步的临时成交记录；如果是钱包拒绝，直接回到 idle，不产生任何链上记录；如果区块 100 后来被重组，Watcher 发现 `blockHash` 变了，先撤销 confirmed/included 标记，再用候选哈希重新查询。

这个例子说明：**用户看到的“成功”不是一次响应，而是状态机、候选哈希、确认深度和缓存撤销共同作用的结果。**

## 为什么重要

交易 UX 出错，往往不是视觉问题，而是数据一致性问题：

- 用户点了两次「兑换」，因为按钮在 pending 时没有锁住，导致两笔相同 nonce 或非预期交易竞争，最后只成交一笔，另一笔卡住或被替换。
- 页面收到 `txHash` 就提示「成功」，但交易其实还没上链，或者已经 revert；用户回头发现余额没变，会认为应用在骗人。
- 用户用钱包加速后，前端仍只轮询旧哈希，旧交易永远不会被包含，界面一直显示 pending；或反过来，两笔哈希都显示成功，列表重复成交。
- 轮询旧响应覆盖新响应：第一次查询返回 pending，第二次查询已经 confirmed，但第一次请求因网络慢最后返回，把状态改回 pending。
- 乐观更新没有标记和回滚，交易失败后列表、余额、积分各自残留脏数据，刷新页面才恢复。
- 错误统一显示成 `Internal JSON-RPC error` 或一串十六进制，用户不知道是钱包拒绝、余额不足、滑点过高还是合约业务 revert。

这些问题共同指向一个结论：**实时 UX 的核心不是“多快更新”，而是“更新得对，而且错的时候能退回来”。**

## 核心机制

### 1. 状态机：把“交易进行到哪”变成可验证状态

实现状态机时，建议把**业务状态**与**链上证据**分开存：

```ts
type TxPhase = "idle" | "signing" | "pending" | "included" | "confirmed"
  | "finalized" | "rejected" | "submit_failed" | "reverted" | "replaced" | "dropped";
type TxTracker = {
  chainId: number;
  opId: string;             // 业务操作 ID，用于乐观更新去重
  from: `0x${string}`;
  nonce?: number;
  hashes: `0x${string}`[];  // 同 nonce 候选交易族
  phase: TxPhase;
  receiptBlockNumber?: number;
  receiptBlockHash?: string;
  confirmations?: number;
  error?: AppError;
};
```

几个迁移细节要写清楚：

- **`signing → pending` 不代表广播成功。** 钱包返回哈希只说明交易已被构造并提交给钱包/节点；节点可能拒绝、传播失败或随后丢弃。`pending` 是一个观察态，不是成功态。若发送接口直接报错，进入 `submit_failed`，不要伪造一个哈希。
- **`pending → included` 依据 receipt。** 收到 receipt 后同时保存 `blockNumber` 和 `blockHash`。哪怕 `status = 0`，也先进入 `included` / `reverted` 并记录 gas，因为 nonce 已经消耗、交易已经产生链上结果。
- **`included → confirmed` 依据规范链深度。** 定期检查 `blockHash` 是否仍是规范链上同一高度的区块；不是的话进入重组处理。达到配置的确认数后再标 `confirmed`。
- **`confirmed → finalized` 依据链的最终性语义。** 以太坊主网可以查 `finalized` 区块高度或对应检查点；L2 要查自身文档。不要把 `finalized` 实现成「再多等几个轮询」。
- **`pending → replaced` 依据同 nonce 候选被包含。** 发现同一 `(chainId, from, nonce)` 的另一条交易已有 receipt，且当前哈希没有成为规范链上的那一条，就把原候选标为 replaced；如果两条都短暂出现，以规范链上的区块为准。
- **`included → pending` 可能因重组或节点回退发生。** 如果 `receipt.blockHash` 在链上已不是该高度的规范块，且交易在候选哈希中都查不到，应撤销 included/confirmed 标记，把操作重新放回待处理或重新广播/提示。

为了避免 UI 出现非法跳变，可以在实现里维护一个迁移表，而不是到处写 `if (receipt) setSuccess(true)`。例如：`finalized` 是终态；`rejected` 是用户侧终态；`reverted` 一般也是终态，除非用户重新发起一个新 `opId`；`dropped` 允许用户发起替换交易，但这会创建或扩展候选哈希族。

### 2. Pending 替换与取消：同 nonce 的竞争

同一账户的 nonce 是串行的，这给 pending 交易提供了“覆盖”的可能：**用同一个 nonce 再发一笔交易，谁先被规范链包含，谁就生效，另一笔失去在该位置执行的机会。**

- **加速（Speed up / Replace）**：业务意图不变，目标地址、调用数据基本一致，但提高 gas 费用，希望打包者优先选择新交易。
- **取消（Cancel）**：业务意图改为不做原来的事，通常发送一笔 0 值、无调用数据或发送给自己的交易，nonce 与原交易相同；如果取消交易先上链，原交易就不会执行。

实现时要注意以下规则：

1. **替换不是无条件成功。** 节点和钱包通常要求新交易的 gas 价格满足一定的提高幅度，才允许替换 mempool 中的同 nonce 交易；这个幅度由节点政策、钱包策略和网络状况决定，不是前端可以随意假设的固定数字。尽量调用钱包提供的 speed-up / cancel 能力，让钱包处理费用和替换规则；自定义实现要按目标链和节点政策校验，并以最新文档为准。
2. **原交易一旦上链，取消就来不及了。** 取消只是另一笔同 nonce 候选，不能把已经包含在规范区块中的交易“撤回”。如果原交易已经被打包，Watcher 应当把取消交易标为失败/无效，以已包含的交易为准。
3. **替换产生新的哈希，但业务效果只能算一次。** 乐观更新用 `opId` 标识一次业务意图，而不是用 txHash 标识；多个候选属于同一个 `opId`。当胜出哈希被确认时，只应用一次业务变更。
4. **不要把同一个 nonce 复用给两个不同的用户意图。** 如果队列里已经有一笔 nonce 42 的 pending 交易，下一笔新兑换应该使用 nonce 43（并等 42 解决），而不是又发一笔 42 抢位置。前端的发送队列应按 `(chainId, account)` 串行化，并区分“替换已有操作”与“发起新操作”。
5. **读取 nonce 时要理解语义。** `eth_getTransactionCount` 可以使用 `latest` 或 `pending` 等区块标签：`latest` 通常反映已上链状态，`pending` 会把节点 mempool 中尚未打包的交易也考虑进去，但不同节点的 mempool 视图不一致。钱包通常是 nonce 的最终管理者；dApp 若自行管理，应结合钱包返回值、待处理队列和链上回执确定，避免并行操作撞 nonce。

设计追踪结构时，把候选哈希放在同一个 `opId` 下：

```ts
const candidates = new Map<string, Set<string>>(); // opId -> tx hashes
const byNonce = new Map<string, string>();          // `${chainId}:${from}:${nonce}` -> opId
```

Watcher 每次轮询时同时检查候选哈希和同 nonce 的其他记录；一旦发现规范 receipt，更新整个 `opId` 的胜出哈希、候选状态和临时业务效果。UI 上可以显示「正在加速：已提交替代交易」，同时保留原哈希的查看入口，避免用户误以为原交易被删掉了。

### 3. 事件订阅 vs 轮询：快，但要能补回来

前端有两种常见方式知道链上发生了变化：

**事件订阅。** 通过 WebSocket 使用 `eth_subscribe`，例如订阅 `newHeads` 获取新区块头，或订阅 `logs` 获取满足地址/topic 条件的日志。优点是推送及时、请求少，适合实时价格、成交提示和交易加速确认。缺点也很现实：

- WebSocket 会断线、重连、被节点或代理限流；断开期间的事件不会自动补齐。
- 不是所有 RPC 都稳定支持订阅，浏览器端还受连接数、跨域和负载均衡影响。
- 订阅到的是某个节点看到的链头，节点落后、分叉或重启时，需要校验 `blockHash` 和父子关系。
- 订阅日志可能重复、乱序或在重组后出现另一个分支的日志；不能直接把收到的第一条日志当最终事实。

**轮询。** 客户端按间隔调用 `eth_getTransactionReceipt`、`eth_getBlockByNumber`、`eth_getLogs` 或 `eth_call`。优点是实现简单、兼容性好、更容易在每次响应里带固定的区块号或哈希；缺点是延迟受间隔影响，请求量随用户数和交易数增长。对于单笔交易，轮询 receipt 很简单；对于页面列表，轮询整个索引 API 才更合理。

实践中更推荐**混合模式**：

```text
连接正常时：
  newHeads / logs 订阅只做“唤醒信号”
        │
        ▼
  收到信号后，Watcher 按哈希/区块范围拉一次权威数据
        │
        ▼
  更新共享缓存，并重新检查父哈希与确认深度

断线或不确定时：
  用带退避的轮询兜底（例如先从 1～2 秒开始，逐步放宽）
  重连后按上次确认的区块号/哈希补查缺口，而不是假设没消息就没变化
```

无论订阅还是轮询，都要把「发现变化」与「确认事实」分开。订阅到 `newHeads` 只说明有新区块，不代表你的交易已经包含；必须再查 receipt 并检查 `blockHash`。轮询返回 `null` 也不代表交易永远消失：它可能在传播中、被丢弃，或被打到了节点不知道的 mempool；要结合超时策略、同 nonce 查询和钱包状态提示用户。

### 4. 乐观更新与回滚：先给反馈，但不伪造事实

乐观更新的目标是让用户不必等 10 秒才看到按钮的响应；它的底线是不能把临时状态和已确认状态混为一谈。一个稳妥的模式是：

1. **给操作一个稳定的 `opId`。** 同一业务意图在重试、加速、刷新后仍能识别，避免重复添加列表项或重复扣减积分。
2. **在缓存里写入 provisional 数据。** 例如在兑换列表中插入一条 `pending` 项，记录预期输入输出和候选哈希；不要改全局余额的最终值，或者至少加 `pendingBalance` 与 `confirmedBalance` 两份展示。
3. **保存回滚所需的最小快照。** 若你改了某条查询缓存，就保留旧值或能够按 `opId` 移除 provisional 变更；不要靠「重新请求一下应该会对」来掩盖失败。
4. **在 receipt 成功且达到业务确认后转正。** 用回执或重新查询的规范数据替换 provisional 数据，并让相关查询失效；如果后端索引器有延迟，可以先用 receipt 中的确定字段更新，再等索引结果追平。
5. **在失败、拒绝、替换、超时或重组时回滚。** 钱包拒绝、RPC 拒绝、`status = 0`、被替换、长时间 dropped、确认前重组，都要移除或修正 provisional 效果；保留错误信息供用户查看。

一个与查询缓存（例如 TanStack Query）结合的示意：

```ts
await queryClient.cancelQueries({ queryKey: ["swaps", chainId, account] });
const previous = queryClient.getQueryData(["swaps", chainId, account]);
queryClient.setQueryData(["swaps", chainId, account], (old) => appendProvisional(old, draft));
try {
  const hash = await sendTransaction(draft);
  watchers.track({ opId: draft.opId, chainId, from: account, hashes: [hash] });
} catch (error) {
  queryClient.setQueryData(["swaps", chainId, account], previous);
  throw decodeUserError(error);
}
```

Watcher 结束时，不要只把某条缓存恢复成快照，因为期间可能有其他交易改变了列表。更稳的做法是：按 `opId` 移除或替换 provisional 项，然后**使相关查询失效并重新拉取规范数据**，让服务端或链上真相成为最终依据。若乐观更新改动了余额等聚合值，务必把“临时扣减”展示成待确认，而不是直接和已确认余额相加，否则用户会看到自己可用额度瞬间归零、失败后又跳回来。

乐观更新还有一条边界：**不要用乐观状态触发不可逆或高风险的后续动作。** 一笔充值还没确认，就让用户以新余额发起提现，是把临时假设当成真实状态；按钮可以立刻反馈，但高风险操作必须等待 receipt 或业务确认门槛。

### 5. Watcher 设计：本地缓存、单飞请求与竞态

一个页面里可能有多个组件同时关心同一笔交易，也可能先后发起两笔交易；刷新页面后，用户还需要继续看到 pending 状态。Watcher 应作为一个共享服务存在，而不是散落在每个按钮的 `useEffect` 里。

**本地缓存与持久化。** 把 `TxTracker` 以 `chainId:opId` 或 `chainId:from:nonce` 为键存入内存 store；对用户刷新后仍需恢复的交易，把必要字段（候选哈希、nonce、opId、创建时间）持久化到 `localStorage` 或 IndexedDB。不要持久化私钥、签名原文或敏感支付信息；恢复时先与链上和账号当前状态核对，因为 localStorage 可能过期或被其他标签页修改。

**单飞请求（single-flight）。** 同一笔交易可能被顶部通知、订单卡片和详情弹窗同时观察。为每个 `opId` 或查询 key 复用同一个正在进行的 Promise/订阅，避免同一时刻发出 N 份 `getTransactionReceipt`；请求完成后广播结果给所有订阅者。多标签页下可用 `BroadcastChannel` 或 `storage` 事件同步基础状态，避免各自维护冲突的 nonce 队列。

**竞态与过期响应。** 最典型的 race 是：第一次请求返回 pending，第二次请求返回 confirmed，但第一次请求因网络慢最后才返回，把状态又写回 pending；或者用户在 A 链的交易还没回来就切到 B 链，A 链结果把 B 链 UI 写脏。处理办法：

- 每个 watcher 绑定 `chainId` 和 `opId`，任何回调先核对当前上下文，丢弃不匹配的结果。
- 每次查询带递增的 `requestSeq` 或使用 `AbortController`，只接受最新请求的结果；不要用“最后返回的”当“最新的”。
- 合并访问器而不是直接覆盖：receipt 已有 `blockNumber` 和 `confirmations` 时，不接受更低的 older 状态，除非明确检测到重组或节点回退并进入 reconcile。
- 清理时停止定时器和订阅，组件卸载不等于业务交易被取消；业务 watcher 仍在后台跟踪，直到终态或超时。
- 使用退避而非固定高频轮询：交易刚发出可以更密地查，时间拉长后逐步放宽；页面从后台回到前台时立刻补查一次，防止浏览器节流造成停滞。

还要处理**候选哈希族的竞态**：原哈希 A 和替换哈希 B 同 nonce。若 Watcher 分别看到 A 在某块、B 在另一块，必须通过区块号、`blockHash` 和规范链判断哪一笔是 canonical，不能让两个独立回调各应用一次成功。所有候选共享 `opId`，成功效果以规范链上的胜出者为准，并保留替换关系供 UI 展示。

一个最小 Watcher 循环可以写成：

```ts
async function tick(tracker: TxTracker) {
  if (tracker.phase === "finalized" || tracker.phase === "rejected") return;
  const seq = ++tracker.seq;
  for (const hash of tracker.hashes) {
    const receipt = await getReceipt(tracker.chainId, hash);
    if (seq !== tracker.seq) return; // 过期响应
    if (!receipt) continue;
    if (!(await isCanonical(tracker.chainId, receipt.blockNumber, receipt.blockHash))) {
      await handlePossibleReorg(tracker); continue;
    }
    applyCanonicalOutcome(tracker, hash, receipt); // 只应用一次
  }
  scheduleNext(tracker, backoff(tracker));
}
```

实际实现还应加最大等待时间、错误计数、同 nonce 查询、并发锁和日志，但骨架已经体现了三个关键词：**共享、顺序、可丢弃的旧响应**。

### 6. 错误解码与用户提示：把十六进制变成下一步

交易链路上的错误来自不同层，用户看到的文案应该告诉他「发生了什么、能做什么」，而不是把原始堆栈甩给他。

常见错误可以按来源分类：

| 错误来源 | 典型表现 | 用户提示应包含 | 处理建议 |
|---|---|---|---|
| 钱包/用户 | 用户关闭弹窗、拒绝签名（常见 EIP-1193 错误码 4001） | 你已取消签名，未发送交易 | 回到空闲态，不创建 pending |
| 余额/费用 | 余额不足以支付金额或 gas，估算失败 | 余额不足或 gas 设置过低 | 提示检查余额、费用，允许刷新估算 |
| 预估/模拟 revert | `estimateGas`、`eth_call` 或交易执行失败 | 交易预计失败的原因 | 解码 revert，显示可读原因，不发送或回滚 |
| 执行 revert | receipt `status = 0`，trace 中有 revert | 交易已上链但执行失败，gas 已消耗 | 保留收据，回滚乐观更新，展示错误详情 |
| Nonce/替换 | nonce 已用过、替换费用过低、交易已存在 | 交易状态可能已变化 | 刷新 nonce/交易状态，避免重复发送 |
| RPC/网络 | 超时、限流、节点不同步、内部错误 | 网络暂时不可用，正在重试/请稍后 | 退避重试、切换 RPC、保留哈希继续查 |
| 合约自定义错误 | revert data 以自定义 selector 开头 | 业务原因（例如滑点过高、额度不足） | 用 ABI 解码 custom error，展示字段 |

错误解码的关键是把错误链展开，而不是只看 `error.message`。以 viem 为例，它通常会把底层错误包装成嵌套错误，可以用 `walk` 一类方法逐层检查，寻找用户拒绝、合约 revert、自定义错误等类型；具体类名和字段以当前版本文档为准。Solidity 的 `Error(string)` revert data 通常以 `0x08c379a0` 开头，`Panic(uint256)` 以 `0x4e487b71` 开头，自定义错误则按 ABI 中的 selector 匹配；拿到原因后，再映射到业务文案。

- **钱包拒绝不是链上失败。** 不应把交易放进历史记录，也不应扣减余额；最多记录一次本地取消事件。
- **预估失败和已上链 revert 要分开。** 前者阻断发送，后者必须让用户知道 gas 已经花了，且乐观效果应回滚。
- **不同 RPC 的错误格式可能不同。** 不要把某个 RPC 服务商的错误字符串写死为唯一判断依据；优先依据结构化字段、错误码、revert data 和 receipt，而不是整段文本匹配。
- **不要把敏感信息暴露给用户。** 前端日志可以保留脱敏后的错误上下文和请求 ID，用户界面只展示可理解原因和下一步操作。

文案上，一个通用结构是「结果 + 原因 + 下一步」：例如「交易未发送：你在钱包中取消了签名。可以重新发起。」或「交易已上链但执行失败：滑点超过限制，gas 已消耗。请调整滑点后重试。」这比「Transaction reverted」有用得多，也能减少用户误以为资产出事而反复操作。

## 工程判断

### 交易状态与证据检查表

| 检查问题 | 合格标准 |
|---|---|
| 拿到 txHash 后显示了什么？ | 显示「已提交/等待打包」，不直接显示成功或改变已确认余额 |
| 所谓成功有 receipt 吗？ | 保存 `status`、`blockNumber`、`blockHash`、`gasUsed`，失败交易也记录 |
| confirmed 和 finalized 分开了吗？ | 按业务配置确认深度；最终性按目标链实际支持判断 |
| 加速/取消会跟踪两条哈希吗？ | 同一 `opId` 和 nonce 下维护候选哈希族，只应用一次业务效果 |
| 重组会让 included 回退吗？ | 查询 receipt 对应区块是否 canonical，必要时回到 pending 或 replaced |
| 断线后能补齐吗？ | 订阅只做唤醒，轮询/按哈希查询负责确认事实并补缺口 |

### 竞态与 Watcher 排障表

| 现象 | 常见根因 | 修正方向 |
|---|---|---|
| 状态从 confirmed 跳回 pending | 旧请求晚返回覆盖新状态 | 请求序号/AbortController，状态合并只接受更新证据 |
| 加速后旧交易一直转圈 | 只跟踪原哈希，未扩展候选族 | 同 nonce 关联候选哈希，同时查询；以规范链胜出者为准 |
| 两笔交易都显示成功 | 两个 watcher 各自应用了工作效果 | 共享 `opId`、服务端幂等、按胜出哈希应用一次 |
| 刷新页面后状态丢失 | 只存在组件内存 | 持久化 tx tracker，启动时与链上状态对账 |
| 切链后页面数据串链 | watcher 未绑定 chainId 或未取消旧任务 | key 包含 chainId/account，切链时停止旧订阅并丢弃旧回调 |
| 列表重复插入 pending 项 | 用 txHash 而不是 opId 标识业务意图 | 用一个 opId 去重，替换时更新同一项 |
| 交易失败但列表残留 | 只处理成功路径，没有回滚 provisional 数据 | 所有失败/替换/超时/重组路径统一走 rollback |

### 面向用户的错误提示清单

1. 用户拒绝签名：说明“未发送”，不要报红成系统故障。
2. 余额不足：指出所需资产，建议充值或降低金额。
3. 模拟失败：展示解码后的合约原因（如滑点、额度、暂停），避免让用户白付 gas。
4. 执行 revert：明确“已上链但失败，gas 已消耗”，提供交易链接和错误详情。
5. Nonce 冲突/替换：告知可能的 pending 交易，提供加速、取消或刷新状态。
6. RPC/网络错误：告知正在重试或可切换网络，不要反复自动重发新交易。
7. 超时未找到：标记“状态未知”，给出查看浏览器、重试查询、替换或取消选项，不直接判定失败。

### 快速自检

遇到一个实时 UX 问题时，依次问：

1. 这个状态有链上证据吗？还是只是 UI 的猜测？
2. 这笔业务意图可能对应多个交易哈希吗？它们是否归在同一个 `opId` 下？
3. 如果响应乱序返回，哪个字段能保证旧结果不会覆盖新结果？
4. 如果用户刷新、切链或断网，状态能从本地缓存和链上重新拼回来吗？
5. 交易失败、被替换或重组时，所有临时缓存是否都有一条明确的回滚路径？
6. 用户看到的错误文案，是否告诉他下一步该做什么？

能稳定回答这六个问题，你的交易 UX 就不再是“等一个 receipt 然后 setSuccess”，而是一套能在真实网络抖动中保持可信的状态系统。
