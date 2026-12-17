# 交易包含的费用经济学

> **时效注记（2026-12）**：下文用「30M gas limit」举例只是为了方便计算；截至 2026-12，主网默认区块 gas limit 已随 Fusaka（Osaka，EIP-7935）提高到 **60M**。同一轮升级还引入了 blob 的独立费用市场与 BPO 机制（BPO1 2025-12-09、BPO2 2026-01-07），并通过 EIP-7918 给 blob base fee 设了执行成本下限；Glamsterdam 计划对执行 gas 做一轮重定价（EIP-2780、EIP-7778、EIP-7976、EIP-7981、EIP-8037、EIP-8038），目前仍在测试网，主网目标 2027-01-26。数字会变，但「有效小费 + base fee 自动调节」的模型不变。详见 [2026 版时效注记](/appendix/version-notes)。


## 先理解什么

前端工程师第一次接触 gas 时，很容易把它当成“手续费数字”：就像点外卖时选一个配送费档位，点“加急”就多付一点、快一点。钱包里也确实只有 Slow / Medium / Fast 三档，看起来像是在买一个优先级套餐。

但这个直觉在链上会失真，原因有三点：

1. **交易不是按“一口价”成交的**，而是由几个字段共同决定：你能消耗多少计算资源（gas limit）、协议规定的基础价格（base fee）、你愿意给打包者的上限和加急费（max fee、priority fee）。这些字段在区块打包时会重新组合成一个实际成交价。
2. **同一个区块里的空间是有限且竞争的**。区块 gas limit 固定了整块容量，打包者要在有限容量里挑交易、排顺序。你愿意付的总价高，不等于打包者能拿到的收益高；真正影响优先级的是扣掉基础费后剩下的**有效小费**。
3. **基础费不是拍脑袋定的**，而是协议根据上一个区块的拥堵程度自动调价：堵了就涨，空了就降，而且这部分钱会被销毁，不给打包者。于是“我出了价但一直没上链”可能不是网络坏了，而是你的最高价已经低于当前 base fee，或者你的小费没有竞争力。

所以本章的最小研究对象是：**一笔交易的费用字段如何与区块容量、动态 base fee 和打包者收益结合，决定它能不能被包含（inclusion）、以什么价格被包含、以及为什么会被替换或卡住。** Mempool 的排队方式已在第 2 章讲过，本章专门看“价格与容量”这一层；MEV 对排序的额外影响会在第 8 章展开。

### 先把几个词钉牢

**Gas 上限（Gas Limit）**：它有两个层面。单笔交易的 gas limit 是这笔交易最多允许消耗多少 gas；区块的 gas limit 是整个区块最多能装多少 gas。它存在的意义是给计算和状态操作设一个可计量的资源上限，防止一笔交易无限执行，也控制区块大小和传播成本。工程后果是：交易 gas limit 太低会在执行中途耗尽 gas 并 revert（但已消耗的 gas 照扣）；估得太高虽然最终按实际 `gasUsed` 收费，但节点校验余额时会按 `gasLimit × maxFeePerGas` 预估最大扣款，可能因为“可用余额看起来不够”被拒。

**基础费（Base Fee）**：每个区块由协议根据父区块的 gas 使用情况计算出的、每单位 gas 的最低价格，所有交易都要先覆盖它，而且这部分费用会被销毁。它存在的原因是替代早期纯出价拍卖带来的剧烈波动，让拥堵价格随区块空间供需自动、渐进地调整，同时减少对打包者的直接费用激励。工程后果是：如果交易的 `maxFeePerGas` 低于当前区块的 base fee，这笔交易在 base fee 降下来之前根本无法被包含；监控 base fee 走势比单纯看“网络堵不堵”更能解释 pending。

**优先费（Priority Fee，小费）**：在 base fee 之上额外支付给区块提议者的每单位 gas 费用。它存在的原因是打包者需要在众多可打包交易中选择顺序，小费提供了排序和优先包含的经济激励。工程后果是：你实际支付的小费是 `min(maxPriorityFeePerGas, maxFeePerGas - baseFeePerGas)`；只提高 max fee 不提高 priority fee，通常不会让你在拥堵时更靠前，反而可能让 base fee 吃掉空间后小费变成 0。

**最高费用（Max Fee）**：你愿意为每单位 gas 支付的总价上限（base fee + 小费），即 EIP-1559 交易里的 `maxFeePerGas`。它存在的原因是让用户在 base fee 波动时不必手动改价，同时给自己设一个不会被天价基础费击穿的保护上限。工程后果是：max fee 是“天花板”，不是“实际成交价”；只要 `baseFee + priorityFee` 低于它，你只按实际有效价格付费。它的主要作用是给 base fee 留出波动空间，而不是直接决定排序。

**包含（Inclusion，被打包）**：交易被某个打包者选中、放进区块并被执行的过程。它存在的原因是区块容量有限，而不同交易愿意支付的费用、执行的复杂度和依赖关系不同，需要一套选择机制。工程后果是：inclusion 取决于“交易有效 + 费用可覆盖 base fee + 对小费有竞争力 + 不违反 nonce 和执行约束”的组合；被包含只说明交易执行了，不等于最终确认（第 2 章）。

### 先建立一个最小模型

```text
用户签名交易
  │ 指定 gasLimit、maxFeePerGas、maxPriorityFeePerGas
  ▼
节点校验
  ├─ 签名 / nonce / 余额 / intrinsic gas
  └─ maxFee < 当前 baseFee？──▶ 暂不可打包，等 baseFee 下降或替换交易
  │
  ▼
mempool（按发送者 nonce 排队，等待被挑选）
  │
  ▼
打包者构造区块（区块最大 gas = block gas limit，目标 = 一半）
  ├─ 在容量内挑选交易，按「有效小费 + 其他收益」排序
  ├─ 同一发送者的 nonce 必须按顺序执行
  └─ 产出区块，gasUsed 可能与目标有偏差
  │
  ▼
下一个区块的 baseFee 自动调整
  ├─ gasUsed > 目标（50%）→ 上调，单块最多约 +12.5%
  └─ gasUsed < 目标（50%）→ 下调，单块最多约 -12.5%
```

这张模型图要抓住的一个反馈环是：**你这一块的拥挤程度决定下一块的基础费。** 同时要记住，打包者自己并不保留 base fee（它被销毁），所以它偏好的是你给出的有效小费，而不是你写的 max fee 总额。

### 一个具体的例子

假设当前区块 `baseFeePerGas = 30 gwei`。你发起一笔 swap，钱包给出的参数是：

```text
gasLimit            = 200,000
maxFeePerGas        = 40 gwei
maxPriorityFeePerGas = 1 gwei

本块有效价格 = min(40, 30 + 1) = 31 gwei
其中：base fee 30 gwei（销毁），小费 1 gwei（给提议者）
```

如果接下来几个区块都很满，base fee 连续上涨，你的交易会发生什么？

| 区块 | baseFee | 你的有效小费 | 结果 |
|---|---|---|---|
| N | 30 gwei | min(1, 40−30) = 1 gwei | 可打包，小费正常 |
| N+1 | 34 gwei | min(1, 40−34) = 1 gwei | 仍可打包，小费正常 |
| N+2 | 38 gwei | min(1, 40−38) = 1 gwei | 仍可打包，但空间已经很紧 |
| N+3 | 41 gwei | `maxFee < baseFee` | 暂时不可打包，只能等 base fee 回落 |
| N+4 | 36 gwei | min(1, 40−36) = 1 gwei | 重新可打包 |

而如果 base fee 涨到 39.5 gwei，你的有效小费会变成 `min(1, 0.5) = 0.5 gwei`，虽然还能进块，但对打包者几乎没有吸引力。钱包里的“加速”如果只把 max fee 从 40 提到 60、小费仍是 1 gwei，那么在 base fee 30 gwei 时你的有效小费还是 1 gwei，优先级并不会提高。真正提高排序竞争力的是提高 priority fee，并同时给 max fee 留足覆盖 base fee 的空间。

## 为什么重要

### 它决定你怎样排查「为什么还没上链」

一笔交易 pending，最没用的反应是“网络堵了，再等等”。有费用模型之后，你会按固定顺序检查：

1. 当前 base fee 是否已经高过交易 `maxFeePerGas`？
2. 扣除 base fee 后，有效小费还剩多少？和其他待打包交易相比有没有竞争力？
3. 同一发送者的前一个 nonce 是否卡住了？
4. 交易 gas limit 是否足够？估算是否成功？执行时会不会 revert？
5. 有没有被同 nonce 的替换交易顶掉，或者节点已经丢弃？

这五步能解释绝大多数“为什么还没上去”，也能把“该等”“该加价”“该取消重发”“该先修合约逻辑”区分开。

### 它决定你能不能在界面里把成本说清楚

EIP-1559 之后，用户可能同时看到 `maxFeePerGas`、`maxPriorityFeePerGas`、`baseFeePerGas`、`effectiveGasPrice`。如果前端把 max fee 直接当成“手续费”展示，就会高估成本，让用户不敢操作；如果只看 priority fee，又会低估真实扣款。正确展示至少要区分：

- **典型成本**：`(baseFee + 预期小费) × 预计 gasUsed`；
- **最坏情况需要预留的余额**：`gasLimit × maxFeePerGas + value`；
- **实际成交价**：从 receipt 里读 `effectiveGasPrice`，再乘 `gasUsed`。

### 它直接决定替换交易、加速和取消的可靠性

用户点“加速”或“取消”时，钱包并不是重新发一笔独立交易，而是用**同一个 nonce** 发一笔新交易去竞争同一个账户位置。新交易必须在费用上比旧交易更有竞争力，节点才会接受替换。理解这一点，你才能正确处理 `replacement transaction underpriced`、`nonce too low`、`already known` 这些常见报错，也才能向用户解释为什么加速后可能突然出现两笔交易哈希、为什么取消交易本身也要花 gas。

### 它为读协议源码和后续章节提供坐标

区块头里的 `baseFeePerGas`、`gasUsed`、`gasLimit` 不是展示用字段，而是共识规则的一部分；客户端代码里计算下一个区块 base fee 的逻辑、txpool 里判断替换是否足够加价的逻辑、打包者模拟交易和计算收益的逻辑，都围绕本章的模型展开。再往后，第 7 章的 Rollup 数据费、第 8 章的 MEV 排序，本质上都是“区块容量 + 激励”的延伸，只是收费口和收益来源更多了。

## 核心机制

### 1. Gas 是执行资源计数，gas limit 是边界不是账单

EVM 每执行一条指令、读写一次存储、复制一段 calldata 都会消耗 gas。交易还有一笔固定的 intrinsic gas（例如普通转账约 21,000，带 calldata 或合约调用会更高）。gas limit 是你给这笔交易设的最大消耗量，不是实际扣款额。

真正扣款的是 `gasUsed`：执行结束后，未用完的 gas 会退回，只对实际使用的部分收费。如果执行中途 gas 耗尽（out of gas），交易会以 `status=0` 失败，状态修改全部回滚，但已经消耗的 gas 不会退——实际上通常会把这笔交易提供的 gas 消耗到接近上限。

```text
例：钱包估算 swap 需要 180,321 gas

设置 gasLimit = 200,000：
  实际消耗 180,321，按 180,321 收费，剩下约 19,679 退回

设置 gasLimit = 100,000：
  执行到一半耗尽 gas → out of gas → status=0，状态回滚
  仍然扣除约 100,000 gas 的费用
```

另外，节点在接受交易时会检查余额能否覆盖“最大可能扣款”，即 `gasLimit × maxFeePerGas + value`。所以 gasLimit 设得离谱地高，即使最后不花那么多，也可能让余额检查失败，或者让钱包显示一个吓人的预留额。

**工程含义**：不要手写一个拍脑袋的 gas limit，也不要直接把 `eth_estimateGas` 的返回值填进去。估算依赖当前状态和调用参数，复杂路径、冷存储槽、首次写入都可能让实际消耗更高；工程上要加合理缓冲（例如 10%～20%，视操作而定），并在估算本身失败时先排查交易会不会 revert，而不是盲目加大 gas。

### 2. EIP-1559 拆价：三个字段如何算出一个实际价格

EIP-1559（伦敦升级引入）把费用拆成了三部分：

- `baseFeePerGas`：协议按区块算出的基础费，必须支付，销毁；
- `maxPriorityFeePerGas`：你愿意给打包者的每 gas 小费上限；
- `maxFeePerGas`：你愿意支付的每 gas 总价上限。

最终成交价由下面两个公式决定：

```text
effectiveGasPrice = min(maxFeePerGas, baseFeePerGas + maxPriorityFeePerGas)
priorityFeePaid   = effectiveGasPrice - baseFeePerGas
```

注意第二个公式：当 `maxFeePerGas - baseFeePerGas` 小于你写的 `maxPriorityFeePerGas` 时，小费会被 max fee 截断；当 base fee 超过 max fee 时，交易连有效价格都算不出来，只能等待。

举个例子：

```text
baseFee = 30，maxPriorityFee = 2，maxFee = 100
  → effectiveGasPrice = min(100, 30 + 2) = 32
  → 你支付 32 gwei/gas，其中 30 销毁，2 给提议者

baseFee = 99，maxPriorityFee = 2，maxFee = 100
  → effectiveGasPrice = min(100, 99 + 2) = 100
  → 实际小费只有 1 gwei（被 maxFee 截断）

baseFee = 101，maxPriorityFee = 2，maxFee = 100
  → maxFee < baseFee，交易当前不可打包
```

**工程含义**：前端展示“当前 Gas 价格”时，应该让用户理解 max fee 是保护上限、priority fee 是实际加急意愿；在构造交易时，优先费要按网络情况设置，max fee 要留出足够的 base fee 波动余量。解析 receipt 时，用 `effectiveGasPrice` 计算真实花费，而不是用交易里填的 `maxFeePerGas`。

### 3. Base fee 的自动反馈：为什么拥堵会涨、空块会降

EIP-1559 把区块 gas limit 的一半设为 **gas target**。协议比较父区块的 `gasUsed` 与 target：

- 如果 `gasUsed == target`：下一个区块 base fee 不变；
- 如果 `gasUsed > target`：base fee 上调，上调幅度与超出比例相关，单区块最多约 12.5%；
- 如果 `gasUsed < target`：base fee 下调，单区块最多约 12.5%。

这意味着 base fee 的变化是连续、可预测的。比如区块 limit 是 30M，target 是 15M：

```text
父区块装满 30M（2 倍 target）→ 下一块 baseFee × 1.125
父区块用 15M（正好 target） → 下一块 baseFee 不变
父区块空块 0M                → 下一块 baseFee × 0.875
连续两个满块：100 → 112.5 → 126.56 gwei（约 26.6% 涨幅）
连续两个空块：100 → 87.5  → 76.56 gwei
```

base fee 被销毁，而不是给打包者，这一点非常关键。它让打包者的直接收入主要来自 priority fee 和其他排序收益（第 8 章），也让“为了进块而支付的基础成本”不会变成对出块者的补贴。

**工程含义**：当交易因 `maxFee < baseFee` 卡住时，不要断言“永远不会上链”：如果网络转入低峰、出现空块，base fee 会逐步回落，交易可能自动变得可打包。反过来，在持续拥堵时，等 base fee 下降可能遥遥无期，此时应使用同 nonce 替换提高 max fee，而不是傻等。产品上可以根据 base fee 趋势给用户“建议等待”或“建议替换”的提示。

### 4. 打包者如何选交易：有限容量下的收益最大化

从打包者（builder 或验证者）视角，区块构造是一个受约束的优化问题：在不超过 block gas limit 的前提下，选出一组有效交易和顺序，使总收益最大，其中收益主要来自有效小费（以及第 8 章会讲的 bundle/MEV 支付）。

因此会出现几个与“先到先得”不同的现象：

1. **高小费/高 gas 的交易优先**：在容量紧张时，打包者会倾向于单位 gas 收益更高的交易。
2. **同一发送者的 nonce 是打包依赖**：如果 nonce 10 的小费很低，nonce 11 的小费很高，打包者可能把两笔一起打包——因为包含 10 才能执行 11，组合起来仍然划算。但如果你只发了一笔 future nonce 而前序 nonce 不在池子里，它就无法执行。
3. **会 revert 的交易也可能被包含**：只要交易支付了足够的小费，即使执行结果是 `status=0`，打包者仍然能收到 gas 费用。所以“这笔交易会失败，所以不会上链”是错误直觉；正确说法是“会失败且小费不够高，才可能没人愿意打包”。
4. **打包者能看到的状态和节点 mempool 不完全一样**：MEV 体系下，builder 会合并公开 mempool 和私有 bundle，最终顺序由区块构造过程决定（第 8 章）。

**工程含义**：用户看到“我的小费不算低，怎么还没进块”，可能是因为区块容量已被更高收益的交易填满，或者被同账户更早的 nonce 卡住，或者交易在打包者模拟时不可执行。应用层要管理每个账户的 nonce 队列，避免制造 nonce 缺口；在设计批量操作时，要意识到前序交易失败会导致后续交易无法执行。

### 5. 同 nonce 替换：加速和取消到底是什么

同一个外部账户的每笔交易都必须占用一个递增 nonce。因此，两笔同 nonce 的交易不可能同时上链，它们是在竞争同一个“账户位置”：

```text
原交易：nonce = 42，to = Router，maxFee = 40，priority = 1
加速：  nonce = 42，to = Router，maxFee = 60，priority = 3
取消：  nonce = 42，to = 自己，value = 0，maxFee = 60，priority = 3
```

当新交易提交到节点时，节点会把同发送者、同 nonce 的已有交易视为替换候选。多数客户端要求新交易的两个费用字段都比旧交易高一定比例（例如 Geth 默认约 10% 的 bump，具体规则因客户端和版本而异），否则返回 `replacement transaction underpriced`。一旦其中一笔被某个区块包含，另一笔的 nonce 就变成“已使用”，再提交会得到 `nonce too low`；如果两笔都在池子里，最终只会有赢家上链。

“取消”并不是撤销已经广播的交易，而是用一个同 nonce、更高费用的空交易抢先把 nonce 占掉；原交易随之失效。这个操作本身也要付 gas，而且只有在原交易还没上链前有效。

**工程含义**：前端做交易管理时，要以 `(发送者, nonce)` 作为逻辑交易的主键，而不是以 tx hash 为主键。用户加速或取消后，旧哈希可能永远查不到 receipt，界面必须能关联到替换后的新哈希。提示语也应该准确：取消是“用一笔同 nonce 交易覆盖”，不是“撤回”。

### 6. 费用市场不止一个：blob、L2 与 MEV 的边界

本章讲的是以太坊执行层的交易 gas 市场。现代以太坊里还要区分另外几层收费口：

- **Blob gas 市场（EIP-4844 之后）**：Rollup 可以用 blob 发布数据，blob 有独立的计价市场和 base fee，和普通执行 gas 分开。你在区块浏览器看到的高额执行费，和 Rollup 的数据发布成本不是同一笔账。
- **L2 自身费用**：许多 L2 有自己的执行费（可能用 ETH 或原生代币计价），再加上把数据提交到 L1 的 DA 费。L2 上的“gas 很便宜”主要指执行层，数据费会随 L1 blob 市场波动。
- **MEV 排序收益**：打包者除了 priority fee，还可能从 bundle 中拿到额外支付，因此最终排序不完全由每 gas 小费决定（第 8 章）。

**工程含义**：排查“为什么这笔交易贵/慢”时先确认自己在哪一层：L1 执行 gas、L1 blob 费、L2 执行费、L2 的 L1 数据费，还是 MEV 导致的最优排序差异。不要把 L1 的 base fee 模型直接套到 L2 上，也不要把 blob 价格当成普通交易的 gas 价格。

## 工程判断

### 判断一：交易 pending 时的五步检查法

| 顺序 | 检查项 | 怎么判断 | 对应动作 |
|---|---|---|---|
| 1 | `maxFeePerGas` 是否低于当前 base fee？ | 对比最新块 `baseFeePerGas` | 等回落，或用同 nonce 替换提高 max fee |
| 2 | 有效小费是否太低？ | 算 `min(priority, maxFee − baseFee)`，对比网络常见小费 | 提高 priority fee，并确保 max fee 有空间 |
| 3 | 前序 nonce 是否卡住？ | 查该账户当前 pending 队列和链上 nonce | 先处理缺口或替换卡住的交易 |
| 4 | gas limit 是否合理？ | 看估算、模拟、历史相似交易消耗 | 加缓冲；估算失败先查 revert |
| 5 | 是否被替换/丢弃？ | 同 nonce 是否有其他哈希，节点是否还认识原哈希 | 跟踪替换哈希，必要时重新广播或重发 |

### 判断二：看到费用报错时怎么翻译

| 报错/现象 | 常见原因 | 工程处理 |
|---|---|---|
| `insufficient funds` | 余额不足以覆盖 `gasLimit × maxFee + value` | 降低 gasLimit 到合理值、降低 maxFee，或让用户补足余额 |
| `max fee per gas less than block base fee` | 节点直接拒绝或暂时不可打包 | 提高 maxFee 或等 base fee 下降 |
| `replacement transaction underpriced` | 新交易加价幅度不够 | 同时提高 maxFee 和 priority fee，幅度超过客户端要求 |
| `nonce too low` | 该 nonce 已被其他交易占用 | 查对应交易是否已上链，重新分配 nonce |
| `already known` | 同一笔交易已在 txpool | 不是错误，继续等或做替换 |
| `out of gas` | gas limit 不足 | 估算 + 缓冲，检查循环/存储写入 |
| 交易上链但 `status=0` | 执行 revert，费用照扣 | 看 trace 和 revert 原因，不是“gas 没给够”这么简单 |

### 判断三：设计费用与确认 UI 的检查清单

1. 是否把 **max fee（最坏上限）** 和 **预期成交价** 分开显示？
2. 是否展示用户需要预留的最大余额 `gasLimit × maxFeePerGas + value`？
3. 是否用 receipt 的 `effectiveGasPrice` 反算实际费用，而不是拍脑袋？
4. 是否区分“交易还在等 base fee 下降”和“交易已经无法被节点接受”？
5. 加速/取消时，是否按 `(sender, nonce)` 关联新旧交易哈希？
6. 对于 L2，是否把执行费和 L1 数据费分开说明？
7. 是否避免在拥堵时只加 max fee、不加 priority fee 的无效“加速”？

### 判断四：避开几个常见误区

- **gas limit 越高收费越高**：不是，按实际 `gasUsed` 收费；但 gas limit 会影响余额预检，也可能影响钱包展示的预留额。
- **max fee 就是实际单价**：不是，实际单价是 `min(maxFee, baseFee + priority)`。
- **只要提高 max fee 就能更快**：不一定，打包者拿到的是有效小费；base fee 被销毁，只加 max fee 可能让小费被截断。
- **base fee 归验证者**：base fee 被销毁，验证者拿的是 priority fee 和 bundle 收益。
- **交易会 revert 就不会被打包**：revert 的交易照付 gas，只要小费足够仍可能被包含。
- **EIP-1559 能消除 gas 波动**：它让 base fee 变化更平滑可预测，但拥堵、MEV 和排序竞争依然存在。

## 本节小结

交易包含不是“愿意付多少钱”的简单问题，而是 gas limit、base fee、priority fee、max fee、nonce 顺序和区块容量共同作用的结果。gas limit 管资源边界，base fee 是协议自动调节并销毁的拥堵价格，priority fee 决定你在容量竞争中的排序意愿，max fee 只是保护上限。把这几层算清楚，你才能准确解释一笔交易为什么 pending、为什么被替换、为什么实际扣款和界面显示不一致，也才能为后面的 MEV、Rollup 数据费和 L2 费用模型打好底子。
