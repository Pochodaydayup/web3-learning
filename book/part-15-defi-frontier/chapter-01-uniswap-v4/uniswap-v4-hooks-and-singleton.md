# Singleton、Hooks 与 Flash Accounting：Uniswap V4 的状态设计

## 先理解什么

如果只从交易页面看，Uniswap V4 和 V3 几乎没有区别：还是选代币、看报价、授权、swap。但站在工程师视角，V4 动的是**底层组织方式**：池子放在哪里、资金怎样结算、谁能在 swap 前后插入逻辑，这三件事全都变了。

先用前端经验做个类比：

- 在 V3 里，每个交易对的一个费率档位，都像**独立部署的一个小应用**：有自己的合约地址、自己的状态和自己的资金。路由要找到对应池子，再逐个调用。
- 在 V4 里，所有池子住进同一个 `PoolManager`，像前端把散落的小 store 合并成一个**单例全局 store**；每个池子是一块按 `PoolKey` 索引的状态。
- Hooks 像请求链路上的**中间件／插件**：在初始化、加流动性、swap 前后被回调，可以改费率、改结算、加限价单。
- Flash Accounting 像一次**数据库事务**：一次 `unlock` 里可以先做很多操作、累积“谁欠谁多少”，最后统一结算，账不平就整笔回滚。

但类比有边界：前端 store 可以随时丢弃重来，链上 `PoolManager` 托管的是真实资产，任何一笔 delta 没有结清都会导致交易 revert；中间件出错在前端最多是页面异常，在 V4 里可能让整个池子被恶意 Hook 控制或让用户资金受损。所以理解 V4，不能停在“单例 + 插件”这两个词上，还要看清**权限和结算边界**。

这一章的最小研究对象是：**一个 V4 池子如何被 `PoolKey` 标识、一笔 swap 如何在 Hook 参与下改变状态、以及一堆 delta 如何在同一笔交易里被结清。**

### 先把几个词钉牢

**Singleton 与 PoolManager**：V3 是“一个池子一个合约”，V4 是把所有池子的状态和结算放进一个叫 `PoolManager` 的合约。它存在，是为了消除为每个池子单独部署合约的成本，并让多跳交易共享同一个结算入口。工程后果是：池子不再有自己的地址，你查池子、授权、读状态、写索引的方式都要改。

**PoolKey 与 PoolId**：V4 用 `PoolKey` 描述一个池子，核心字段包括 `currency0`、`currency1`、`fee`、`tickSpacing` 和 `hooks` 地址（字段顺序与类型以 v4-core 为准）；`PoolId` 是 `PoolKey` 的哈希。它存在，是因为所有池子共享一个合约后，必须用“键”区分彼此。工程后果是：`PoolId` 是 `bytes32`，不是可直接调用转账的合约地址；找池子时尤其不能漏掉 `hooks` 地址，否则会算出一个完全不同的键。

**Hook**：绑定在某个池子上、在生命周期节点被 `PoolManager` 回调的合约。它存在，是为了让费率、曲线、流动性策略和订单逻辑不必改核心协议。工程后果是：池子的行为不仅取决于 `PoolManager` 的代码，还取决于这个 Hook 的代码、权限和升级方式；**看一个 V4 池子，必须同时看它的 Hook**。

**Flash Accounting**：在一次 `unlock` 内，所有操作不在每一步立刻转账，而是先把每个币种的应收应付记成 delta，等回调结束时再统一结算，净额必须归零。它存在，是为了减少中间转账和授权、让多跳与组合操作更省 gas。工程后果是：调用方必须实现 `unlockCallback`，并按顺序做 `settle`／`take`；任何遗漏都会以 `CurrencyNotSettled` 一类的错误回滚。

**ERC-6909 Claims**：`PoolManager` 支持用 ERC-6909 多代币标准记录“我在 PoolManager 里还有多少可认领余额”。它存在，是为了让用户和集成方不必每次把资产提到钱包再转回来，减少 ERC-20 转账。工程后果是：用户的资产可能同时表现为“钱包里的 ERC-20”和“PoolManager 里的 claim”；前端只看 ERC-20 `balanceOf` 会漏掉后者。

**Native ETH 与 Dynamic Fee**：V4 在 `Currency` 层面直接支持原生 ETH，并允许有权限的 Hook 在 swap 时返回动态费率。它们存在，是为了减少包装和让费率可以随市场条件变化。工程后果是：`address(0)` 成为合法币种，报价与结算路径都要处理原生 ETH；动态费率意味着你不能再假设一个池子的费率永远等于 `PoolKey.fee`。

### 先建立一个最小模型

把一次带 Hook 的 V4 swap 画成一条链：

```text
用户 / Router                PoolManager                    Hook                代币与账本
─────────────              ─────────────                  ────                 ────────
 ① 调 unlock(data) ───────▶ 记录调用者，进入 unlocked
                              │
 ② unlockCallback ◀──────────┘
   │
   ├─ ③ swap(key, params, hookData) ─▶ 读 PoolKey / PoolId
   │                                     │
   │                                     ├─ ④ beforeSwap ─────▶ 返回 selector、
   │                                     │                       BeforeSwapDelta、费率覆盖
   │                                     ├─ ⑤ 更新 sqrtPrice / tick / liquidity
   │                                     ├─ ⑥ afterSwap ──────▶ 返回 selector、delta
   │                                     └─ ⑦ 把币种 delta 写入 transient storage
   │
   ├─ ⑧ settle / settleFor ──────────▶ 收款，把“欠 PoolManager 的 delta”清零
   ├─ ⑨ take / claim ────────────────▶ 付款或记 ERC-6909 claim
   │
 ⑩ 回调结束，unlock 检查所有 delta ───▶ 非零则 revert（CurrencyNotSettled）
```

这张图里有两个关键设计：

第一，**Hook 只能在 `PoolManager` 允许的时机被调用**。Hook 地址低位编码了它声明要实现的回调权限，`PoolManager` 在初始化池子时会校验“地址声明的权限”和“实际回调”是否匹配；不是随便一个合约都能挂上去并假装自己是 Hook。

第二，**所有资产转移都服从 delta 账本**。swap 本身不直接转代币，只是改变池子状态和记录“谁欠谁多少”；真正转钱发生在 `settle` 和 `take` 里，而且是在同一个 `unlock` 窗口、同一笔交易里完成。这就是 “flash”（闪电式、即时结清）的含义：它不是跨交易的赊账，而是同一笔交易内部的批量结算。

### 一个具体的例子

假设用户在 V4 上把 `1 ETH` 换成 `USDC`，路由选中了一个挂了 `beforeSwap` Hook 的 ETH／USDC 池子：

1. 路由调用 `PoolManager.unlock(data)`，进入已解锁状态，并回调路由的 `unlockCallback`。
2. 路由在回调里调用 `swap(key, params, hookData)`。`key` 里包含 `currency0 = address(0)`（原生 ETH）、`currency1 = USDC`、`fee`、`tickSpacing` 和 Hook 地址。
3. `PoolManager` 先调用 Hook 的 `beforeSwap`。这个 Hook 根据波动或池子状态返回一个费率覆盖值，或者返回一个 `BeforeSwapDelta` 表示自己愿意承担一部分兑换（例如做 RFQ 或限价单）。
4. 核心集中流动性逻辑更新 `sqrtPriceX96`、当前 tick、流动性和手续费增长，算出用户应付 `1 ETH + fee`、应收 `约 3,000 USDC`。
5. `afterSwap` 被调用，Hook 可以在这里收尾或记录状态。
6. 路由执行 `settle{value: 1 ether}()`，把 ETH 交给 `PoolManager`；再执行 `take(USDC, 用户地址, 应收数量)`，把 USDC 转给用户。
7. 回调结束，`PoolManager` 检查所有币种 delta 都归零。若路由只付了 ETH 却没取 USDC，或者取多了，整笔交易 revert。

和 V3 对比一下：V3 的池子合约直接 `transferFrom` 收币、算完再 `transfer` 付币，多跳交易每一步都有真实转账；V4 可以在同一个 `unlock` 里做两跳甚至更多操作，中间只改账本 delta，最后按净额结算。**省下来的不只是 gas，还有“每一步都要先 approve、再转账”的交互复杂度。**

## 为什么重要

### 对 LP：策略更自由，但池子风险不再只来自公式

V3 的 LP 只需要理解集中流动性的区间、手续费和 impermanent loss。到了 V4，同一个交易对的池子可能挂载不同 Hook：有的动态调费率，有的做限价单，有的把流动性管理外包给策略合约。LP 的收益和风险因此多了一层：**Hook 的代码质量、权限和动机**。一个可升级或带提款权限的 Hook，可能在你看不见的地方改变规则。选择 V4 池子时，先看 Hook 是不是不可升级、有没有审计、有没有额外收费，再看 APY。

### 对路由与聚合器：找池子从“查地址”变成“拼键”

V3 路由通过 Factory 和 `getPool(tokenA, tokenB, fee)` 就能找到池子地址。V4 里，同一个交易对可能有多个 `PoolKey`（不同 `tickSpacing`、不同 Hook），你必须在路由层维护或查询完整的 `PoolKey` 列表，并把 `hookData` 一起传给报价与执行。报价也不能只套 V3 的恒定公式：动态费率、`beforeSwap` 返回的 delta、Hook 自己吃单或拒单，都会让简单公式算不准。正确做法通常是调用 Quoter 在目标状态下模拟，并把 Hook 行为计入 gas 与滑点。

### 对前端与集成方：结算、余额和事件模型都变了

- 授权与结算：资金通常先结算给 `PoolManager`，而不是 pool 合约；很多集成方会通过 Router／Universal Router 或 Permit2 完成。
- 余额：用户可能持有 ERC-6909 claim，UI 若只展示 ERC-20 余额会少算资产。
- 原生 ETH：`address(0)` 是合法币种，表单和代币列表要特殊处理。
- 索引：池子由 `PoolId` 标识，事件里带的是 `id` 而不是 pool 地址；subgraph 与后端表结构要重新设计。
- 风险提示：对挂了 Hook 的池子，前端应提示 Hook 地址与权限，而不是把池子当作普通 V3 池。

### 2025 上线与 2026 演进

按 `book/appendix/version-notes.md` 的基线：Uniswap V4 自 2025 年初上线，核心变化是 singleton `PoolManager`、Hooks 和 Flash Accounting；2026 年又出现了 **permissioned pools、aggregator hooks、跨多链的费用调整**等演进。这些方向分别对应合规准入、聚合场景的 Hook 实践以及多链部署下的费用治理。具体产品名、启用链和参数变化很快，**以 Uniswap 官方文档、博客和链上部署为准**，不要只凭本文或二手文章下结论。

## 核心机制

### 1. Singleton 与 PoolKey：池子不再是独立合约

V3 的 Factory 每创建一个池子就部署一个新合约，好处是隔离清晰，坏处是：

- 每开一个池子都要部署合约，成本高；
- 多跳交换要跨多个合约，每一步都有代币转账和回调开销；
- 同一个交易对的不同费率档位分散在不同地址。

V4 把这部分收拢到 `PoolManager`：池子状态存在 `mapping(PoolId => Pool.State)` 里，`PoolId` 由 `PoolKey` 计算得出。`PoolKey` 里的每个字段都参与识别池子，尤其是 `hooks` 地址：同一个代币对、同样费率，只要 Hook 不同，就是两个完全不同的池子。

工程后果有三条：

1. **查询要完整**：不能用“tokenA + tokenB + fee”就断定池子，必须带上 `tickSpacing` 和 `hooks`。
2. **共享信任边界**：所有池子共用 `PoolManager` 的代码和升级路径；核心合约通常设计为不可升级，但外围 Router、Quoter、Hook 可以各自升级或更换。
3. **共享结算能力**：多跳和组合操作可以在同一个 `unlock` 中完成，这是 Flash Accounting 能成立的前提。

### 2. Hooks：生命周期回调与权限位

`PoolManager` 在池子的关键生命周期节点调用 Hook，常见回调包括：

| 阶段 | 回调 | 典型用途 |
|---|---|---|
| 初始化 | `beforeInitialize`／`afterInitialize` | 记录池子元数据、设置初始状态、拒绝不合规池子 |
| 加流动性 | `beforeAddLiquidity`／`afterAddLiquidity` | 限制谁能加流动性、额外收费、记录 LP 行为 |
| 移除流动性 | `beforeRemoveLiquidity`／`afterRemoveLiquidity` | 锁定期、退出限制、动态手续费 |
| 交换 | `beforeSwap`／`afterSwap` | 动态费率、自定义曲线、限价单、RFQ、收取额外费用 |
| 捐赠 | `beforeDonate`／`afterDonate` | 处理捐赠逻辑 |

Hook 地址的低位二进制位声明了它要实现哪些回调。`PoolManager` 初始化池子时会检查地址声明与合约实际实现的回调是否一致，因此部署 Hook 时通常需要用 CREATE2 挖一个匹配权限位的地址。**这套机制是“防止声明错”，不是“保证 Hook 安全”**：Hook 依然可以写任意逻辑，包括升级、提权、重入、改变报价、扣留资产。

另一个容易被忽略的点是 `hookData`：调用方可以传任意字节给 Hook，Hook 如果直接信任其中的参数，就可能被第三方伪造或注入。集成方在拼接 `hookData` 时，必须读 Hook 的规范，而不是照抄示例。`beforeSwap` 的返回值通常包括 selector、`BeforeSwapDelta` 和费率覆盖值；`afterSwap` 也会返回 delta 与 selector。具体字段类型和覆盖规则以 v4-core 的 `IHooks` 接口定义为准。

### 3. Flash Accounting：unlock、delta 与净额归零

Flash Accounting 的执行骨架可以压缩成四步：

1. **unlock**：外部调用 `PoolManager.unlock(data)`，PoolManager 记录调用者并进入 unlocked 状态，然后回调调用者的 `unlockCallback(data)`。
2. **执行操作**：回调里可以调用 `swap`、`modifyLiquidity`、`donate` 等；每一步只更新池子状态和币种 delta。
3. **结算**：调用 `settle`／`settleFor` 把欠 PoolManager 的资产付进来，调用 `take` 取走应收资产，或用 ERC-6909 claim 记余额。对于手续费或非标准 ERC-20，常见做法是先 `sync` 记录起始余额，转账后再 `settle` 按余额差确认到账。
4. **校验**：回调返回后，PoolManager 检查所有币种的 delta 是否归零；非零就 revert。

“Flash”依赖 transient storage：V4 在 Cancun（EIP-1153）之后上线，delta 账本可以放在交易结束自动清空的瞬态存储里，比反复读写永久 storage 便宜得多。它不是“允许你欠钱到下一笔交易”，而是“一笔交易内先记账、最后一笔结清”。

这套机制带来的好处：

- 多跳交易可以只在最后结算净额；
- 不再需要每一步都做 ERC-20 转账；
- Hook、Router 和聚合器可以在同一个 `unlock` 里组合多个操作。

代价是：**调用方必须自己维护账本不变量**。回调里任何一步 revert 都正常，但如果 Hook 或 Router 算错 delta、重复 `take`、或者忘了 settle，都会让整个交易失败；如果 Hook 借 unlock 做任意外部调用，还要防重入和权限越界。

### 4. Native ETH 与 ERC-6909：少一次包装，多一种余额

V3 里原生 ETH 必须先包成 WETH 才能进池子；V4 的 `Currency` 直接用 `address(0)` 表示原生 ETH，`settle{value: amount}()` 可以收 ETH，`take` 也可以直接发 ETH。对用户来说少了一步 wrap／unwrap，对路由来说少了一个 WETH 中间地址。

ERC-6909 是一套多代币标准，而 `PoolManager` 内部用它来表示“你在这里还有多少可认领余额”。例如，你 swap 后应收 3,000 USDC，可以选择：

- 直接 `take` 成钱包里的 USDC；
- 或者记成 PoolManager 里的 ERC-6909 claim，下一次 swap 或加流动性时直接用它结算，减少一次 ERC-20 转账。

对前端的影响是：**余额不再只有 ERC-20 一种形态**。展示资产、计算可下单额度、做一键归集时，如果只读 `balanceOf`，用户可能会问“我明明有 USDC，为什么页面显示为 0”。成熟的集成方会同时读 ERC-6909 余额，并在结算路径里优先使用 claim。具体 `mint`／`burn`／`transfer` 等接口名称以 v4-core 的 ERC-6909 实现为准。

### 5. 集中流动性、DLMM 与可编程池型

V4 的核心池子仍然是**集中流动性**（继承 V3 的 tick 与区间做市思路），并没有在核心协议里内置一个叫 DLMM 的池型。DLMM（离散流动性做市，常见于 Solana 生态）一般用“离散 bin + 活跃 bin + 动态 bin step”组织流动性，和 V3／V4 的连续价格区间是两套思路。

那 Hooks 和 DLMM 是什么关系？两点要说清：

- V4 的 Hook 可以用自定义记账（custom accounting）或自定义曲线实现接近 DLMM 的流动性分布和动态手续费，但这属于**生态实现**，不是 V4 自带的池型；判断要基于具体 Hook 的代码，而不是看到 “DLMM” 标签就默认安全。
- 对 LP 来说，无论叫集中流动性、DLMM 还是动态做市，都逃不开同一组问题：价格区间如何选、手续费怎么分、无常损失谁承担、Hook 有没有额外权限。

换句话说，V4 把“池子策略”从核心合约里外置到了 Hook。**策略越自由，LP 越需要像审合约一样审 Hook。**

### 6. 2026 的演进：许可池、聚合器 Hook 与多链费用

按 2026 年的公开演进线索，V4 生态重点大致有三个方向：

**许可池（permissioned pools）**：通过 Hook 给池子加上准入控制，例如只允许白名单地址加入流动性、限制某些地区或机构参与、对合规资产做转移检查。它把“任意人可加入”的 AMM 变成“满足条件才能加入”的市场，适合机构级资产和 RWA，但也牺牲了一部分无需许可的可组合性。

**聚合器 Hook（aggregator hooks）**：围绕聚合器、路由和限价单场景，把报价、成交或费用逻辑放进 Hook，减少外部拼装。它让集成方可以在池子层获得更一致的执行语义，但也要求集成方更仔细地验证 Hook 权限与 `hookData`。

**跨多链的费用调整**：V4 在多条链部署后，费率参数、协议费和治理配置需要跨链协调。2026 年出现的相关演进，核心是让多链部署下的费用调整更可控。具体机制、适用范围与是否已上线，**以 Uniswap 官方文档与治理公告为准**。

这三条线索背后是同一个判断：V4 正在从“协议升级”变成“平台生态”，而平台生态里**最需要被审计的不是核心公式，而是 Hook 和权限**。

## 工程判断

### 判断一：查一个 V4 池子，先确认你查的是哪个“键”

| 你要做的事 | 先问的问题 | 容易踩的坑 |
|---|---|---|
| 查池子状态 | `PoolKey` 的五个字段都齐了吗？ | 漏掉 `hooks` 或 `tickSpacing`，查到错误 PoolId |
| 读价格／流动性 | 是否调用了与当前 Hook 兼容的 Quoter？ | 套用 V3 公式，忽略动态费率和 Hook delta |
| 估算 gas | 这一跳是否有 Hook 回调、是否需要多次 settle？ | 用 V3 的 gas 估算导致交易失败 |
| 展示余额 | 是否同时读了 ERC-6909 claim？ | 只读 ERC-20，漏掉 PoolManager 内部余额 |
| 地址校验 | 路由表里的池子地址是 PoolManager 还是旧 V3 Pool？ | 把 V3 池子地址当 V4 池子用 |

### 判断二：审一个 Hook，用五个问题做快速判断

1. **权限是谁的？** Hook 有没有 owner／admin？参数能不能被随时改？合约能不能升级？
2. **它能动钱吗？** Hook 是否能 `take`、是否能改 delta、是否能通过 `hookData` 让调用方替它付款？
3. **它会改变报价吗？** 有没有动态费率、`beforeSwap` 返回 delta、限价单或拒单逻辑？
4. **它的外部调用安全吗？** 是否调用任意地址、是否有重入风险、是否依赖可被操纵的预言机？
5. **它被验证过吗？** 有没有审计报告、是否有权限时间锁、有没有公开的紧急暂停机制？

任何一条答不上来，就把它当作“带额外信任假设的池子”，而不是普通 AMM。

### 判断三：写集成代码前，先画结算闭环

V4 的集成代码最容易出错的地方不是报价，而是结算。动手前先写出这三行：

```text
1. 我在 unlockCallback 里做了哪些操作？
2. 每个币种的 delta 最终由谁 settle、由谁 take？
3. 如果某个操作 revert，整笔 unlock 会不会回滚？我的错误提示能不能定位到具体步骤？
```

如果回答不了，就先在本地 fork 上用 Foundry 跑通一笔最小 swap，再谈多跳与聚合。

### 判断四：遇到报错，按阶段定位

| 现象或报错 | 先查哪里 |
|---|---|
| `CurrencyNotSettled`／`NonzeroDeltaCount` | 回调结束前是否有币种 delta 没结清 |
| 报价与成交差很多 | Hook 是否动态改费率、`beforeSwap` 是否返回 delta、Quoter 是否用错 |
| Hook 回调没触发 | Hook 地址权限位是否与实现的回调匹配 |
| `take` 失败 | 池子是否真的欠你这个币种、数量是否超过 delta |
| 原生 ETH 交易失败 | 是否正确传了 `value`、是否把 `address(0)` 当 ERC-20 授权 |

### 判断五：把“新特性”与“主网现状”分开

2026 年的 permissioned pools、aggregator hooks、跨链费用调整等内容变化很快。写文档、做需求评审或给团队做技术选型时，至少标注三件事：**信息截止日期、是否已在目标链上线、官方来源链接**。不要把测试网、提案或生态实验说成主网默认能力。

### 集成前检查清单

- [ ] 目标链的 `PoolManager` 与 Router 地址来自官方部署表，并记录了核对日期。
- [ ] 池子的 `PoolKey` 五个字段完整，`PoolId` 经过本地复算。
- [ ] Hook 地址、权限位、是否可升级、审计情况已记录在配置里。
- [ ] 报价通过模拟完成，考虑了动态费率与 `hookData`。
- [ ] 结算回调覆盖 settle／take，并处理原生 ETH 与 ERC-6909 claim。
- [ ] 失败提示能区分报价失败、Hook 拒绝、结算不平和滑点保护。

一个自检问题：

> **你能不能不看资料，画出一个 V4 swap 从 `unlock` 到 delta 归零的全过程，并指出 Hook 能在哪些点改变结果？**

能讲清楚，这一章就真正长在你脑子里了。
