# 主流 Rollup 架构：OP Stack、Arbitrum Nitro 与 zk 系

## 先理解什么

你打开一条 L2 的区块浏览器，看到的东西和主网几乎一样：区块号、交易、gas、合约、事件。于是很容易产生一种错觉——「L2 就是一条跑得快一点的链」。

但从用户视角看到的只是外壳。让这条链成为 L2 的，是一串你在浏览器首页看不到的角色：谁接收你的交易并决定顺序？谁把成百上千笔交易压缩后发到主网？谁向主网提交「L2 现在长这样」的承诺？如果这个承诺是错的，谁能发现并纠正？在 zk 系里，那个生成证明的「证明者」又站在哪？

用前端熟悉的话说：你调用的 L2 RPC 只是一个 API 网关，网关后面还有消息队列、批处理任务、对账系统、审计与仲裁。**这一章要做的，就是把这套后端流水线拆开，并把它和你在官方文档里看到的架构图一一对上。**

### 先把几个词钉牢

**Sequencer（排序者）**：接收用户交易、决定先后顺序、执行并产出 L2 区块的角色。它存在是因为 L2 需要一个低延迟的入口把交易排好序；工程后果是：排序者通常是中心化的单点，停机、审查或重排都会直接影响用户体验，也会影响 MEV 的分配。

**Batcher / Batch poster（批量发布者）**：把一批 L2 交易压缩、打包，再作为 L1 交易发布到主网的角色。它存在是因为每笔 L2 交易单独发到 L1 太贵；工程后果是：数据发布的延迟和格式，决定了别人能否从 L1 重建 L2 状态，也直接影响第 3 章要讲的 L1 数据费。

**Proposer / Validator（状态提议者 / 验证者）**：向 L1 提交 L2 状态承诺的角色。OP Stack 传统上叫 proposer（提交 output root，现在通过争议游戏体现），Arbitrum 叫 validator（提交 assertion）。它存在是因为 L1 需要知道「L2 现在认可的状态是什么」；工程后果是：它提交错了，需要挑战或证明机制来纠正；它停摆了，提现和结算会延迟。

**Challenger（挑战者）**：监控 L1 上的状态承诺，一旦发现错误就发起挑战、参与争议程序的角色。它存在是因为 Optimistic Rollup 默认信任提交者，必须有人在窗口内说「不对」；工程后果是：挑战者需要能拿到 L1 数据、有能力运行争议程序，挑战本身也可能被审查或延迟。

**Fraud proof（欺诈证明）**：在 Optimistic Rollup 中，用来向 L1 证明「某个状态转换是错的」的机制。它存在是因为在 L1 上逐笔重算太贵；工程后果是：它通常是交互式的多轮博弈，需要 L1 裁定，并带来一段挑战窗口。

**Validity proof（有效性证明）与 Prover（证明者）**：zk Rollup 用密码学证明（SNARK/STARK 等）直接证明「状态转换算得对」，由 L1 上的验证合约核验；生成证明的角色叫 prover。它存在是因为 L1 可以直接验证证明，避免长挑战窗口；工程后果是：证明生成需要时间和算力，prover 的可用性、证明系统的正确性和升级密钥都成为新的信任面。

**推导（Derivation）**：L2 节点从 L1 上发布的数据（以及 L1 的顺序）重建出规范 L2 链的过程。它存在是因为 Rollup 要求「即使运营方跑了，别人也能从 L1 数据推出 L2 状态」；工程后果是：判断一条链是不是 Rollup，要看它的 L2 区块是否能由 L1 数据推导出来，而不是只看它有没有一个 RPC。

**L1 合约与 L2 系统合约**：L1 合约负责桥、配置、数据收件箱、状态验证与仲裁；L2 系统合约（预部署在 L2 上）负责把 L1 信息带给 L2（如 `L1Block`）、计算费用（如 `GasPriceOracle`）、记录提款消息（如 `L2ToL1MessagePasser`）。工程后果是：读架构图时，先分清哪些方框是链下程序、哪些是 L1 合约、哪些是 L2 合约，你就不会把「链下服务」当成「链上规则」。

### 先建立一个最小模型

无论 Optimistic 还是 zk 系，大多数 Rollup 都可以先画成同一条流水线：

```text
  用户 ──RPC──▶ ┌───────────────────────────────┐
                │ ① Sequencer：排序、执行、出 L2 块 │──▶ L2 区块与 receipt
                └───────────────┬───────────────┘
                                │
                 ┌──────────────┴───────────────┐
                 ▼                              ▼
      ② Batcher / Batch poster          ③ Proposer / Validator / Prover
        压缩、批量发布到 L1                 向 L1 提交状态承诺或证明
                 │                              │
                 ▼                              ▼
     ┌───────────────────────────────────────────────────────┐
     │ ④ L1 合约：数据收件箱、桥、系统配置、验证 / 仲裁        │
     └───────────────────────────────────────────────────────┘
                 ▲
                 │ ⑤ Challenger：监控并挑战错误承诺
                 │    （zk 系：由 L1 验证合约直接验证 prover 的证明）
```

这张图有两条主线：

- **数据线**：② 把交易数据发到 L1，让别人可以重新执行、验证、挑战，或者在未来重建 L2 状态。
- **结果线**：③ 把状态结果交给 L1，④ 通过欺诈证明或有效性证明决定这个结果能不能被最终认可。

用前端的话说，L1 同时扮演三个角色：**档案室**（收数据）、**银行金库**（锁资产、处理跨层消息）、**法院**（验证证明或裁定争议）。少掉任何一个，Rollup 的安全承诺都会打折。

### 一个具体的例子

假设 Alice 在一条 OP Stack 链上做了一笔 swap。我们从她点下确认开始，把流水线走一遍：

| 时间线 | 发生什么 | 对应角色 |
|---|---|---|
| t=0 | 钱包签名，交易发到 L2 RPC | RPC / 节点 |
| t≈2 秒 | Sequencer 接收交易、执行、产出 L2 区块；Alice 拿到 L2 receipt | Sequencer |
| t≈几秒到几分钟 | Batcher 把这段时间的 L2 交易压缩成 batch，作为 L1 交易发到 BatchInbox 地址（可以用 calldata 或 blob） | Batcher |
| 周期性 | Proposer 通过 `DisputeGameFactory` 创建故障争议游戏，提交 L2 output root 与保证金 | Proposer |
| 挑战窗口内 | Challenger 可以检查 output，发现错误则参与 `FaultDisputeGame`，用 Cannon（MIPS）逐步定位错误指令 | Challenger |
| 7 天窗口结束 | 争议游戏没有成功挑战，output 被最终认可 | L1 合约 |
| 之后 | Alice 若要提现到 L1，需要用 output root 证明提款消息并 finalize | OptimismPortal / 桥 |

把同一笔交易放到 Arbitrum Nitro 里，角色名字会变：排序者是 Arbitrum Sequencer，批量发布是 Batch poster 发到 Inbox，结果是 Validator 提交 assertion，争议由交互式欺诈证明（现在以 BoLD 等协议为主，具体以官方部署为准）处理。

放到 zk 系里，结果线会多出一个 Prover：Sequencer 出块后，Prover 为一批区块生成有效性证明，L1 上的验证合约验证通过后，状态才被 L1 认可。提现不再等 7 天挑战窗口，而是等证明生成、提交和被 L1 验证。

## 为什么重要

你可能会问：我只是写前端或合约，真的需要认识这些角色吗？需要，因为它们直接决定你遇到问题时的排查方向：

- **「L2 上成功了，为什么桥还没到账？」**：如果不知道「L2 receipt」和「L1 状态认可」是两件事，就很容易以为前端读错了 RPC。实际上可能卡在数据发布、output 提交、挑战窗口、证明验证或 finalize。
- **「排序者挂了怎么办？」**：你会去看这条链有没有 L1 强制交易入口（比如 OP Stack 的 L1 deposit、Arbitrum 的 DelayedInbox），而不是干等。
- **「这条链的升级密钥在谁手里？」**：读架构图时你会去找 `SystemConfig`、代理管理员、安全委员会，而不是只看官网的「去中心化」口号。
- **「为什么这笔交易手续费里有一笔 L1 fee？」**：因为 Batcher 要把数据发到 L1，这笔成本最终会分摊到用户头上（第 3 章详讲）。
- **「读官方文档不再迷路」**：当文档说 `op-batcher`、`SequencerInbox`、`Verifier`、`ScrollChain` 时，你知道它们分别站在数据线还是结果线上。

## 核心机制

### 1. 所有 Rollup 都在回答的五个问题

看任何 Rollup 架构图，先问五个问题，把方框归类：

1. **谁排序？** 用户交易先经过谁？是单一 sequencer，还是一组排序者？
2. **谁执行？** 执行环境是 EVM 等价、EVM 兼容，还是独立 VM（例如 Cairo VM）？
3. **谁发布数据？** 数据以 calldata 还是 blob 发到 L1？发到哪个地址或合约？
4. **谁提交结果？** 状态承诺是 output root、assertion，还是带证明的 batch？
5. **谁验证或仲裁？** 是欺诈证明加挑战窗口，还是有效性证明直接验证？挑战者或证明者是谁？

这五个问题就是阅读任何新 L2 文档的万能索引。你可以把答案填进一张表，剩下的细节（部署地址、升级记录、参数）都是在这张表上补注释。

### 2. OP Stack：模块化的「积木」，Rollup 只是其中一种组装

OP Stack 是 Optimism 维护的一套模块化组件。它的 L2 节点主要由两个程序构成：**`op-node`**（rollup 节点，负责从 L1 推导 L2 链、处理共识与排序逻辑）和 **`op-geth`**（执行客户端，负责跑 EVM、出状态）。在此之上还有三个链下服务：

- **`op-batcher`**：收集 L2 区块数据，压缩成 channel/frame/batch，发到 L1 的 BatchInbox 地址；
- **`op-proposer`**：向 L1 提交 L2 的 output root（在当前故障证明体系下，通过 `DisputeGameFactory` 创建争议游戏来体现）；
- **`op-challenger`**：监控争议游戏，在发现错误 output 时参与 `FaultDisputeGame`，用 Cannon 虚拟机执行 MIPS 指令逐步定位争议点。

L1 侧通常包括这些合约或角色（名称与部署以官方规范为准）：

| 组件 | 作用 |
|---|---|
| `OptimismPortal` | 存款与提款入口，处理 prove / finalize |
| `SystemConfig` | 系统配置、升级与参数 |
| `L1CrossDomainMessenger` / `L1StandardBridge` | 跨层消息与标准资产桥 |
| `BatchInbox` 地址 | Batcher 发布数据的 L1 目的地（通常是保留地址） |
| `DisputeGameFactory` / `FaultDisputeGame` | 创建和运行故障争议游戏 |
| `AnchorStateRegistry` | 记录可信的锚点状态，供争议游戏使用 |

L2 侧则有一批预部署的系统合约，常见的有：

- `L1Block`：把 L1 的区块号、时间戳、base fee 等信息带给 L2；
- `GasPriceOracle`：提供 L2 的 gas 价格与 L1 数据费估算（第 3 章会用到）；
- `L2ToL1MessagePasser`：记录 L2 发往 L1 的提款消息，供 L1 证明；
- `L2CrossDomainMessenger` / `L2StandardBridge`：L2 侧的跨层消息与桥；
- `SequencerFeeVault`、`BaseFeeVault`、`L1FeeVault`：费用归集与分配。

为什么说 OP Stack 是「积木」？因为 `op-node`、`op-geth`、`op-batcher` 等组件可以按不同方式组装：可以做 Rollup，也可以做 L3、应用链或其他配置。**读 OP Stack 的架构图时，要分清哪些是「OP Stack 的标准件」，哪些是「这条链自己的部署与治理选择」。**

### 3. Arbitrum Nitro：把 EVM 和状态转换函数放进同一个模型

Arbitrum Nitro 是 Arbitrum 在 2022 年升级后的架构。它的核心想法是：把 L2 的执行规则定义成一个确定的**状态转换函数**，这样只要两份状态承诺不一致，就可以通过交互式欺诈证明把争议缩小到一条具体指令，让 L1 裁定。

Nitro 的主要角色：

- **Sequencer**：给交易排序、执行并快速出块，是用户的低延迟入口；
- **Batch poster**：把 L2 交易压缩后发布到 L1 的 `SequencerInbox`（可以用 calldata 或 blob，取决于版本和网络配置）；
- **Validator**：向 L1 的 `Rollup` 合约提交 assertion（状态承诺）并质押保证金；
- **L1 合约**：`Inbox`（含 `SequencerInbox` 与 `DelayedInbox`）、`Outbox`、`Rollup`、`ChallengeManager`、`Bridge` 等；
- **欺诈证明**：Validator 之间对 assertion 有分歧时，进入交互式争议程序，由 `ChallengeManager` 仲裁。Arbitrum 引入了 **BoLD（Bounded Liquidity Delay）** 协议来支持更开放的验证者参与，具体部署状态以 Arbitrum 官方文档为准。

这里有两个容易被混淆的点：

1. **Batch poster 和 Validator 不是同一个角色。** Batch poster 负责「把交易数据交上去」，让任何人都能重建状态；Validator 负责「把状态结果交上去」，并参与争议。数据发布停了，L2 仍可能出块，但别人无法从 L1 重建状态；结果提交停了，提现与结算会延迟。
2. **`DelayedInbox` 是逃生通道的一部分。** 用户可以把交易直接发到 L1 的 DelayedInbox，等一段延迟后由系统强制纳入 L2。这样即使排序者拒绝处理，交易也有机会上链（具体延迟和流程以官方文档为准）。

另外，Arbitrum 还有 **Stylus**：它是 Nitro 上的第二套执行环境，支持用 Rust、C++ 等语言编译到 WASM，并与 EVM 合约互相调用。理解本章主线时，你只需要知道它是「另一套执行环境」，不改变排序、数据发布与欺诈证明这条主架构。

### 4. Base：复用 OP Stack 的「标准件」

Base 是 Coinbase 推出的 L2，2023 年上线主网。它没有从零开发一套 Rollup，而是直接构建在 OP Stack 之上：

- 复用 OP Stack 的 `op-node`、`op-geth`、`op-batcher`、`op-proposer`、`op-challenger`；
- 复用标准的桥与 Portal、消息传递、故障证明合约模式；
- 加入 Optimism 提出的 **Superchain** 愿景：多条 OP Stack 链共享升级与标准件，同时各自运营生态。

这样做的**好处**很实际：经过实战检验的合约与工具链、成熟的标准桥、熟悉的开发文档；对开发者来说，学会 OP Stack 的词汇，基本就能读 Base 的架构。

**代价**是：共享代码也意味着共享潜在缺陷；升级治理上有共同依赖；而 Base 自己的排序者、升级密钥与运营方仍然是信任面（以 Base 官方文档和 L2Beat 的治理分析为准）。所以「用了 OP Stack」不能回答「去中心化程度如何」，它只回答了「用哪套积木搭的」。

### 5. zk 系：zkSync、Starknet、Scroll 的共性与分工

zk 系 Rollup 的共同流水线是：

```text
Sequencer 排序、执行 → 产出 batch 与状态差异
        │
        ├──▶ 数据发布到 L1（calldata / blob）
        │
        ▼
Prover 生成有效性证明（zk proof）
        │
        ▼
L1 验证合约验证证明 → 认可新的状态根 → 桥可以处理提现
```

与 Optimistic 系相比，多出来的关键角色是 **Prover**，结果线从「提交承诺 + 等待挑战」变成了「提交证明 + 立即验证」。三条常见路线的分工和取舍并不相同：

| 项目 | 执行环境 | 证明方式 | 排序 / 证明角色 | 与 EVM 的关系 |
|---|---|---|---|---|
| zkSync Era | 自研 zkEVM | zk 有效性证明（ZK Stack 可复用组件） | Validator（排序）+ Prover | 兼容 Solidity，但底层与 EVM 有差异，需要专门工具链 |
| Starknet | Cairo VM | STARK 有效性证明 | Sequencer + Prover | 不是 EVM，使用 Cairo 语言，开发范式不同 |
| Scroll | EVM 等价 zkEVM | zk 有效性证明 | Sequencer + Coordinator + Prover（roller） | 尽量贴近 EVM 字节码，迁移 Solidity 成本较低 |

几条共同的信任面也要记住：

- **排序者通常仍是中心化的**：zk 证明解决的是结果验证，不是排序去中心化；
- **Prover 的可用性**：证明者停机或算力不足时，批次确认与提现都会变慢；
- **升级与验证密钥**：L1 验证合约、代理管理员、证明系统升级都可能影响安全；
- **数据仍然要可用**：zkEVM 需要把 pubdata 或状态差异发布到 L1（calldata 或 blob），否则会退化成 Validium；
- **「EVM 等价」不等于「完全一样」**：交易成本、预编译、工具链和边界行为都可能有差异，需以官方文档为准。

### 6. 对照架构图读：在同一张图上认出每个角色

把三条路线放进同一张角色表，再读架构图就不会迷路：

| 角色 | OP Stack | Arbitrum Nitro | zkSync Era | Starknet | Scroll |
|---|---|---|---|---|---|
| 排序 | Sequencer（`op-node` + 执行引擎） | Sequencer | Validator（排序角色） | Sequencer | Sequencer |
| 数据发布 | `op-batcher` → BatchInbox | Batch poster → `SequencerInbox` | 发布 pubdata 到 L1 | 发布状态差异到 L1 | 发布 batch 数据到 L1 |
| 状态承诺 | `op-proposer` / 争议游戏 output root | Validator 提交 assertion | Batch 与状态根 | L1 核心合约记录状态根 | `ScrollChain` 提交 batch |
| 验证 / 仲裁 | `FaultDisputeGame` + `op-challenger` + Cannon | 交互式欺诈证明（BoLD 等） | L1 验证合约验证 zk 证明 | L1 核心合约验证 STARK 证明 | L1 验证合约验证 zk 证明 |
| 用户桥入口 | `OptimismPortal` / 标准桥 | `Inbox` / `Outbox` / `Bridge` | zkSync 桥合约 | Starknet 桥 / 核心合约 | Scroll 桥合约 |
| 逃生通道 | L1 deposit 等 | `DelayedInbox` 强制纳入 | 强制交易 / 延迟队列（看版本） | 以官方实现为准 | 以官方实现为准 |

读架构图的四步法：

1. **找入口**：用户交易从哪个 RPC 进来，资产从哪个桥进来；
2. **找排序者**：谁决定顺序，是否是单一服务；
3. **找数据发布**：哪笔 L1 交易（或 blob）承载了 L2 数据，发到哪个地址；
4. **找结果与退出**：谁向 L1 提交状态，怎么验证/挑战，提现要经过哪些步骤。

## 工程判断

### 判断一：遇到 L2 问题，先定位卡在数据线还是结果线

| 现象 | 先查哪里 |
|---|---|
| L2 交易一直 pending | Sequencer 是否正常、RPC 是否落后、L2 gas 是否够、是否有拥堵 |
| L2 交易成功，但 L1 上找不到对应 batch | Batcher 是否延迟、是否在等批量阈值、L1 是否拥堵 |
| 提现一直不能 finalize（OP Stack） | output / 争议游戏是否已提交、挑战窗口是否结束、是否已 prove、Portal 是否已 finalize |
| 提现一直不能 finalize（Arbitrum） | assertion 是否已提交并确认、Outbox 是否已可验证 |
| 提现迟迟不到（zk 系） | batch 是否已提交、证明是否已生成、L1 验证是否通过 |
| 排序者停机 | 看这条链的 L1 强制交易通道（如 DelayedInbox、deposit）与状态页 |
| 升级后行为变化 | 查 `SystemConfig`、代理管理员、治理公告与官方规范，不要只看前端 SDK |

### 判断二：看架构图时的四个「不要混淆」

- **不要把 Sequencer 当 Validator**：前者排序出块，后者向 L1 提交状态承诺。
- **不要把 Batcher 当 Proposer**：前者发数据，后者发结果；两者可以停不同的时间。
- **不要把 L2 receipt 当 L1 最终性**：L2 上成功只表示 Sequencer 执行了；提现和跨链消息还要看 L1 认可。
- **不要把「有 zk 证明」当「没有信任假设」**：排序者、prover、升级密钥、DA 都还是要逐个检查。

### 判断三：读官方文档时的检索词表

| 你想找什么 | 可以搜的词 |
|---|---|
| 排序者与推导 | sequencer、derivation、rollup node、batch inbox |
| 数据发布 | batcher、batch poster、blob、calldata、pubdata、state diff |
| 状态承诺 | output root、assertion、state root、batch、commit |
| 验证 / 争议 | fault proof、fraud proof、dispute game、BoLD、challenger、verifier |
| 桥与提款 | portal、bridge、inbox、outbox、prove、finalize、withdraw |
| 费用与配置 | gas price oracle、L1 block、system config、fee vault |

### 判断四：一张自检清单

- [ ] 我能不看资料说出 OP Stack 的 Sequencer、Batcher、Proposer、Challenger 分别对应哪个程序。
- [ ] 我能说清 OP Stack 的 BatchInbox、OptimismPortal、DisputeGameFactory 各自做什么。
- [ ] 我能说清 Arbitrum Nitro 的 Batch poster 与 Validator 的区别，以及 DelayedInbox 的作用。
- [ ] 我能解释 Base 为什么可以直接复用 OP Stack 的词汇。
- [ ] 我能说出 zk 系里 Prover 和 L1 验证合约的分工，以及三条路线在 EVM 兼容上的取舍。

下一章我们把「数据线」上的账算清楚：一笔 L2 交易的手续费到底由哪两部分组成，blob、BPO 和 EIP-7918 又是怎样改变这笔账的。
