# 集中流动性协议应该怎样读

> **时效注记（2026-12）**：Uniswap V4（2025 年上线）在 V3 集中流动性的基础上加入 singleton、hooks 与 flash accounting。本章先把 V3 的 Tick、流动性与 Fee Growth 读透，再去看 V4 会顺很多。详见 [2026 版时效注记](/appendix/version-notes)。


## 先理解什么

如果你读过或接过多年前 Uniswap V2 的前端，对 AMM 的直觉大概是这样：一个池子就是 `token0` 和 `token1` 两个储备，价格由 `reserve1 / reserve0` 决定，所有人都往同一个池子里加流动性，LP 拿到可互换的 LP token，手续费让池子里的余额慢慢变多。

Uniswap V3 把这些直觉几乎全部改掉了：

- **LP 头寸不再是一张同质化的 LP token**，而是带价格区间的 NFT：你有自己的 `[tickLower, tickUpper]`，只有价格在该区间内时，你的流动性才参与做市；
- **价格不是储备比**。池子的当前价格保存在 `slot0.sqrtPriceX96` 和 `slot0.tick` 里；储备仍然存在于代币余额中，但有一部分是区间外不参与当前定价的「闲置」资产；
- **手续费不再自动滚进一个统一余额**，而是通过 `feeGrowthGlobal` 累加器加上每个 tick 的 `feeGrowthOutside` 和每个头寸的快照来计算；
- **一次 swap 不再是改一对储备**。价格在移动过程中会穿越一个个已初始化的 tick，每到边界，活跃流动性会按 `liquidityNet` 增减，同时更新手续费快照和预言机；
- **LP 的两种代币构成会随价格变化**：价格低于区间时全是 token0，高于区间时全是 token1，区间内才会同时持有两种资产。

所以这一章的最小研究对象是：**Pool 的价格与 tick 状态、带区间的流动性、头寸记账，以及把这三者串起来的 `mint` / `burn` / `collect` / `swap` 主路径**。不要去背 `SwapMath` 的每一行，先理解「集中流动性」如何改变状态模型。

### 先把几个词钉牢

**Tick**：把连续价格离散化的刻度单位，价格约为 `1.0001^tick`，在代码里进一步表示为 `sqrtPriceX96 = sqrt(price) × 2^96`（Q64.96 定点数）。它存在是因为链上不可能为每个可能的价格都初始化状态，离散刻度让流动性边界、手续费快照和 tick 搜索可以在有限状态里完成。工程后果是：读 V3 要时刻确认自己面对的是 `tick`、`sqrtPriceX96` 还是十进制价格；区间边界必须是 tickSpacing 的整数倍；价格移动会按 tick 逐个跨越。

**流动性区间（Liquidity Range）**：LP 选择的价格区间 `[tickLower, tickUpper]`，只有当前价格在区间内时该头寸的流动性才参与做市。它存在是为了集中资本、提高资金效率：同样一笔钱，放在当前价格附近能赚更多手续费。工程后果是：头寸的代币构成随价格变化，区间外不赚手续费；读 `Position` 时必须同时看 lower/upper 和当前 tick；评估 LP 收益要把「价格是否在区间内」算进去。

**Fee Growth**：每单位流动性累计获得的手续费，用 Q128.128 定点数记录；Pool 维护 `feeGrowthGlobal0X128` / `feeGrowthGlobal1X128`，tick 维护 `feeGrowthOutside`，头寸保存上次的 `feeGrowthInside` 快照。它存在是因为池子不可能每次 swap 都遍历所有 LP 逐个分钱，只能用一个全局累加器加头寸快照。工程后果是：头寸费用 = `liquidity × (feeGrowthInside - feeGrowthInsideLast) >> 128`，未 touch / collect 时 `tokensOwed` 可能滞后；读源码要跟 inside / outside 的计算。

**头寸记账（Position Accounting）**：Pool 以 `keccak256(abi.encodePacked(owner, tickLower, tickUpper))` 为 key 记录 `Position.Info`，包含 `liquidity`、两个 `feeGrowthInsideLastX128` 和 `tokensOwed0/1`；官方 `NonfungiblePositionManager` 再以 NFT tokenId 记录每个用户的区间、流动性和费用快照。它存在是因为同一个 LP 可以拥有多个不同区间的仓位，必须按区间独立记流动性、费用和提取。工程后果是：Pool 里的 position key 和 NFT tokenId 不是一回事；读 `mint` / `burn` / `collect` 要分清 Manager 层和 Pool 层。

### 先建立一个最小模型

```text
UniswapV3Pool（core，资金和价格状态都在这里）
  身份：factory、token0、token1、fee、tickSpacing
  slot0：sqrtPriceX96、tick、observationIndex、observationCardinality、
         feeProtocol、unlocked
  liquidity：当前 tick 活跃的 L 总量
  ticks[tick]：liquidityGross、liquidityNet、
               feeGrowthOutside0X128、feeGrowthOutside1X128、...
  positions[keccak(owner, tickLower, tickUpper)]：
      liquidity、feeGrowthInside0LastX128、feeGrowthInside1LastX128、
      tokensOwed0、tokensOwed1
  feeGrowthGlobal0X128 / feeGrowthGlobal1X128
  observations：TWAP 预言机环形缓冲

NonfungiblePositionManager（periphery）
  ERC721：tokenId → pool、tickLower、tickUpper、liquidity、
           feeGrowth 快照、tokensOwed
  mint / increaseLiquidity / decreaseLiquidity / collect

Swap 路径：sqrtPrice 移动 → 跨过 initialized tick →
           liquidity 按 liquidityNet 增减 → feeGrowth / oracle 更新
```

读这张图先抓住三件事：第一，Pool 里只有当前价格、当前活跃流动性、tick 边界和头寸快照，没有「每个 LP 的余额表」；第二，每个用户的 NFT 权益记录在 Manager 里，Pool 通过 Manager 合约的 owner 来持有聚合头寸；第三，swap 的本质是在这些状态之间移动，而不是简单地加减储备。

### 一个具体的例子

假设一个 0.3% 手续费的池子（tickSpacing = 60），当前 tick 是 0，对应价格 1。LP 选择区间 `[-600, 600]`，对应价格大约 `[0.9418, 1.0618]`，并存入两种代币。

**第一步：mint。** Manager 调用 `pool.mint(address(this), -600, 600, L, data)`，Pool 做这些事：

```text
1. 计算当前价格在区间内，需要多少 token0 / token1；
2. 回调 Manager 的 uniswapV3MintCallback，让 Manager 把资产转入 Pool；
3. 更新 tickLower / tickUpper：
     liquidityGross += L
     liquidityNet：在 tickLower += L，在 tickUpper -= L
4. 如果当前 tick 在区间内，pool.liquidity += L
5. 计算并记录该 position 的 feeGrowthInside 快照
6. Manager 的 _positions[tokenId] 记录该 NFT 的流动性和快照
```

**第二步：价格在区间内移动。** 有人卖出 token0 换 token1，价格向上穿过 tick，手续费以 token0 收取，`feeGrowthGlobal0X128` 持续增加。这个头寸的 `L` 在活跃流动性里，所以按 `L / 总活跃 L` 的比例赚取手续费；具体能拿多少要等头寸被 touch 或 collect 时才结算。

**第三步：价格越过上界。** 当 tick 涨到 600 以上时，Pool 在穿越 tick 600 时读取 `liquidityNet`（这里为 `-L`），把活跃流动性减少 `L`。这个头寸现在 100% 是 token1，不再赚手续费，直到价格回到区间内。

**第四步：burn / collect。** LP 调用 `decreaseLiquidity` 减少流动性时，Manager 调用 `pool.burn`：Pool 按当前价格与区间计算应取回的 token0 / token1，把累计费用记到 `tokensOwed`；真正转出资产要等 `collect`，Pool 通过 `collect` 把 owed 的资产转给指定接收者。

这个例子把 Tick、流动性区间、Fee Growth 和头寸记账都串起来了：**tick 决定边界，区间决定流动性何时生效，feeGrowth 决定费用归谁，position 记账决定你的权益存在哪一层。**

## 为什么重要

### 前端展示头寸时，不能再只读一个余额

在 V2 里，LP 的资产大致是 `LP 总量 × 储备 / totalSupply`，很好算。到了 V3，要显示一个 NFT 头寸的当前价值，至少要读：

- 当前 `slot0.tick` / `sqrtPriceX96`；
- 头寸的 `tickLower`、`tickUpper` 和 `liquidity`；
- 按区间与当前价格计算两种代币数量；
- 尚未 collect 的手续费（`tokensOwed` 加未 touch 的 fee growth）；
- 仓位是否在区间内、区间外全是哪一种代币。

如果直接把 NFT 当「池子份额」来展示，数字一定会错。

### 排障时，你能区分「滑点问题」还是「状态理解错了」

V3 swap 常见失败原因包括：价格滑点限制 `sqrtPriceLimitX96` 不满足、区间参数不是 tickSpacing 的整数倍、区间内流动性不足、回调没有支付应付代币、池子处于 locked 状态。知道 `slot0`、`tickBitmap`、`liquidity` 和 callback 的角色，你就能判断问题出在前端参数、路由路径，还是链上状态。

### 安全审查时，边界集中在 tick 穿越和回调

V3 的复杂性带来了新的风险面：

- **tick 穿越与 `liquidityNet`**：符号写反、边界漏算，会导致流动性计算错误；
- **回调支付**：Pool 在 `swap` 末尾检查余额，`mint` 通过 callback 收款；集成方必须验证 callback 的调用者是预期 pool；
- **手续费与取整**：Q128 定点、`feeGrowthInside` 的 outside 计算、`tokensOwed` 的更新时机，都是容易出精度问题的位置；
- **预言机**：`observations` 的容量和写入，影响 TWAP 是否可用、是否容易被操纵；
- **协议费与治理**：`feeProtocol`、factory 所有者权限、池子创建和 fee 档位的启用。

### 读源码时，你知道什么时候可以暂时跳过数学

很多人被 V3 的数学吓退。其实读源码可以先回答「状态是什么、谁改它、路径怎么走」，把 `SwapMath`、`SqrtPriceMath` 的细节放到最后。只要先抓住「价格 → tick → 流动性 → 头寸 → 费用」这条主线，后面的数学只是这条主线上的精确计算。

## 核心机制

### 1. V3 不是「更快的 V2」，而是把流动性拆成带区间的头寸

V2 的 LP 提供的是全价格区间流动性：无论价格走到哪里，你的资金都在池子里，按统一份额分手续费。V3 把流动性切成一个个带区间的头寸：

```text
V2：一个池子 = 所有人共享的 L，覆盖 (0, ∞)
V3：一个池子 = 很多个 [tickLower, tickUpper] 的 L_i
     当前活跃 L = Σ L_i（当前 tick 落在区间内的头寸）
```

这带来两个直接后果：资本效率更高，但风险更集中。假设同样投入价值 1,000 美元的资产，全区间头寸可能只有很小的 `L`；把区间缩小到当前价格附近，`L` 会大很多，赚手续费的速度也更快。但一旦价格离开区间，你持有的全部是表现较差的那一边资产，而且不再赚手续费。

这种变化还会影响无常损失：集中区间放大了手续费收益，也放大了价格偏离时的损失；区间越窄，两者都越剧烈。

**工程含义**：读任何 V3 函数前，先问一句「这里假设的是全区间流动性，还是区间流动性？」V2 储备比、`k` 不变量、LP 按比例赎回的公式都不能直接套用；V3 的每个头寸都带有自己的价格边界。

### 2. Tick 与 sqrtPriceX96：把连续价格变成可遍历的离散状态

V3 的价格表示不是储备比，而是 `sqrtPriceX96`：

```text
price = token1 / token0
tick = floor(log_1.0001(price))
price ≈ 1.0001^tick
sqrtPriceX96 = sqrt(price) × 2^96        // Q64.96 定点数
```

价格范围大致是 `TickMath.MIN_TICK = -887272` 到 `MAX_TICK = 887272`。每个池子有 `tickSpacing`，由 fee 档位决定：主网上 0.01% 池对应 1，0.05% 对应 10，0.3% 对应 60，1% 对应 200。区间边界必须是 tickSpacing 的整数倍，否则 `mint` 会拒绝。

为什么用 `sqrtPriceX96` 而不是直接存 `price`？因为在区间 `[Pa, Pb]` 内，头寸的两种代币数量公式对 `√P` 是线性的：

```text
当前价格 P = price，sqrtP = √P
若 Pa ≤ P ≤ Pb：
  amount0 = L × (1/√P - 1/√Pb)
  amount1 = L × (√P - √Pa)
若 P ≤ Pa：amount0 = L × (1/√Pa - 1/√Pb)，amount1 = 0
若 P ≥ Pb：amount0 = 0，amount1 = L × (√Pb - √Pa)
```

在 swap 循环里直接用 `sqrtPriceX96`，就不必每一步都开平方。tick 则让「哪里需要改变活跃流动性」变成有限个离散边界，用 `tickBitmap` 就能快速找到下一个已初始化的 tick。

看一个干净的例子：tick = 1906 时，`1.0001^1906 ≈ 1.21`，`sqrt(price) = 1.1`，所以 `sqrtPriceX96 ≈ 1.1 × 2^96`。如果当前价格是 1，对应 tick = 0。

**工程含义**：读 V3 代码、写测试或做前端换算时，第一件事是确认单位。`slot0.tick` 是离散刻度，`slot0.sqrtPriceX96` 是 Q64.96 定点，`TickMath.getSqrtRatioAtTick(tick)` 能在 tick 和 sqrtPrice 之间转换。不要用十进制价格去和 tick 直接比较，也不要把 `sqrtPriceX96` 当成价格。

### 3. 穿越 tick：liquidityNet 如何改变活跃流动性

每个初始化过的 tick 有两个关键字段：`liquidityGross`（经过该 tick 的所有头寸流动性总和）和 `liquidityNet`（向上穿过该 tick 时活跃流动性的净变化）。

LP 添加区间 `[a, b]`、流动性为 `L` 时：

```text
tick a：liquidityNet += L
tick b：liquidityNet -= L
liquidityGross：两端都 += L
```

当 swap 让价格向上穿过 tick `t` 时，`liquidity += liquidityNet[t]`；价格向下穿过时，`liquidity -= liquidityNet[t]`（源码在 `Tick.cross` 中根据 `zeroForOne` 处理符号）。所以活跃流动性永远等于所有覆盖当前 tick 的头寸之和。

看一个双头寸例子：

```text
头寸 1：[-600, 600]，L = 1,000
头寸 2：[   0, 1200]，L =   500

tick = -100：只覆盖头寸 1              → 活跃 L = 1,000
tick =  100：头寸 1、2 都覆盖            → 活跃 L = 1,500
tick =  700：头寸 1 已超出上界，头寸 2 仍覆盖 → 活跃 L = 500
tick = 1300：都超出上界                  → 活跃 L = 0
```

在 tick = 700 时，头寸 1 已经全部变成 token1 并退出活跃流动性，头寸 2 仍在区间内，同时持有两种代币。swap 经过 tick 0、600、1200 时，都会调用 `cross` 更新活跃流动性、`feeGrowthOutside` 和预言机累计值。

**工程含义**：读 `swap` 的主循环时，抓住「找下一个 initialized tick → 计算这一步的价格/数量/费用 → 到达边界则 cross」这条节奏。`liquidityNet` 的正负号和方向处理是 fork 与审计中最常见的 bug 来源之一，必须结合 `zeroForOne` 方向逐行确认。

### 4. 头寸记账：Pool 的 Position 与 Manager 的 NFT 是两层

在 Pool 里，头寸是按 `(owner, tickLower, tickUpper)` 记账的：

```text
positionKey = keccak256(abi.encodePacked(owner, tickLower, tickUpper))
Position.Info {
    uint128 liquidity;
    uint256 feeGrowthInside0LastX128;
    uint256 feeGrowthInside1LastX128;
    uint128 tokensOwed0;
    uint128 tokensOwed1;
}
```

这里的 `owner` 不一定是最终用户。官方 `NonfungiblePositionManager` 在调用 `pool.mint` 时传的接收者是它自己（`address(this)`），因此 Pool 里的 position 归 Manager 所有，并按区间聚合流动性；Manager 再用 ERC721 记录每个 `tokenId` 的 `pool`、`tickLower`、`tickUpper`、`liquidity`、`feeGrowthInside` 快照和 `tokensOwed`。用户持有的是 NFT，而不是直接持有 Pool 里的 position。

为什么这样分层？因为用户需要可转让、可展示、可组合的仓位（NFT），而 Pool 只需要按区间维护聚合状态，减少存储和计算。代价是读代码时容易混淆：

- `pool.positions(positionKey)` 看到的是 Manager 在某个区间的聚合头寸，不是某个 NFT 的完整权益；
- `NonfungiblePositionManager._positions(tokenId)` 才记录单个用户的流动性和费用快照；
- 当 NFT 转移时，Manager 更新的是 token 所有者，不需要逐个修改 Pool 里的 owner；
- 提取资产要经过 `decreaseLiquidity`（减少流动性、计算本金）和 `collect`（转出 owed 资产）两步，`burn` NFT 之前通常要先把流动性和 owed 清零。

**工程含义**：排查头寸问题时，先确定自己看的是哪一层：是 Pool 的聚合 position，还是 Manager 的 NFT position。前端展示用户头寸要读 Manager 的 `_positions[tokenId]`（或 `positions(tokenId)` 视图）并结合 Pool 的当前价格和 feeGrowth；只读 Pool 的 `positions` 会把同区间其他人的流动性算进来。

### 5. Fee Growth：为什么 swap 不用遍历 LP，也能精确分手续费

V3 的手续费结算是一个很漂亮的「全局累加器 + 头寸快照」设计。

每次 swap 的某一个价格步骤中，如果当前有活跃流动性 `L > 0`，手续费 `feeAmount` 会按单位流动性累加：

```text
feeGrowthGlobal0X128 += feeAmount × 2^128 / L   // fee 收在 token0 时
```

如果开启了协议费，一部分手续费会先被记到 `protocolFees`，剩下的才进入 LP 的 `feeGrowthGlobal`。

一个头寸在区间 `[a, b]` 内应得的手续费，不是直接拿 `feeGrowthGlobal` 减快照，因为头寸可能只覆盖价格路径的一部分。Pool 通过每个 tick 的 `feeGrowthOutside` 把全局增长拆成三段：

```text
feeGrowthInside =
    feeGrowthGlobal
    - feeGrowthBelow(a)
    - feeGrowthAbove(b)
```

其中 `feeGrowthBelow` / `feeGrowthAbove` 根据当前 tick 相对于边界的位置，从边界的 `feeGrowthOutside` 取值得出；当价格穿过边界 tick 时，`feeGrowthOutside = feeGrowthGlobal - feeGrowthOutside`，相当于把「边界一侧的累计」翻到另一侧。

头寸在被 mint、burn 或 collect touch 时，用当前 `feeGrowthInside` 减去上次记录的 `feeGrowthInsideLastX128`，乘以自己的 `liquidity`，除以 `2^128`，累加到 `tokensOwed`：

```text
fees = liquidity × (feeGrowthInside - feeGrowthInsideLast) / 2^128
tokensOwed += fees
feeGrowthInsideLast = feeGrowthInside
```

看一个例子：某头寸 `L = 10,000`，池子活跃 `L = 100,000`；某一轮 swap 产生 100 美元手续费，`feeGrowthGlobal` 增加 `100 / 100,000 = 0.001`（每单位 L）。这个头寸如果全程在区间内，能拿到 `10,000 × 0.001 = 10` 美元。如果价格离开了区间，它不再参与活跃 L，`feeGrowthInside` 不再增长，也就不会再分到新手续费。

**工程含义**：未提取的手续费不在钱包余额里，而是在 Pool 的 `tokensOwed` 或头寸快照的差值里。理解 `feeGrowthInside` 与 `feeGrowthOutside` 的翻转，才能正确实现前端收益展示、索引器和审计检查；固定点乘法和取整方向也必须与源码一致。

### 6. 阅读顺序：先对象与状态，再主路径，最后数学库

V3 仓库文件多，但可以按五层读：

```text
1. 概念层：集中流动性、tick、区间、头寸
2. 状态层：UniswapV3Pool 的 slot0、liquidity、ticks、positions、
           feeGrowthGlobal、observations
3. 路径层：Pool 的 mint / burn / collect / swap / flash
4. 外围层：NonfungiblePositionManager、SwapRouter、Quoter
5. 数学层：TickMath、SqrtPriceMath、SwapMath、LiquidityMath、
           FullMath、FixedPoint96/128、TickBitmap
```

以 `Pool.swap` 为例，读的时候先抓骨架，不急着看每一步的数学：

```text
swap(zeroForOne, amountSpecified, sqrtPriceLimitX96, data)
  1. 检查参数、方向、价格限制、解锁状态
  2. 循环：
       找到下一个已初始化的 tick（TickBitmap）
       用 SwapMath.computeSwapStep 计算这一步的价格、输入输出、费用
       把费用累加到 feeGrowthGlobal（以及 protocolFees）
       更新剩余输入/输出
       如果到达 tick 边界：调用 ticks.cross，更新活跃 liquidity 与 outside 值
  3. 写回 slot0、liquidity、observations，发出 Swap 事件
  4. 回调 msg.sender 的 uniswapV3SwapCallback，让调用方支付应付代币
  5. 检查 Pool 余额是否收到了足够的输入，否则 revert
```

外围的 `SwapRouter` 负责把用户意图转成一次或多次 `pool.swap`，并在回调里把代币转给 Pool；`Quoter` 则通过「模拟执行然后 revert」来返回报价。读 `NonfungiblePositionManager` 时，重点看它如何把 `tokenId` 映射到区间、如何调用 Pool 的 `mint` / `burn` / `collect`、以及如何在回调里向用户收取代币。

**工程含义**：不要一上来读 `SwapMath.computeSwapStep` 的定点公式。先把状态和主路径读通，知道每一步在改哪个状态；数学库只是精确计算这一步的数量和价格。读 `swap` 时要特别注意最后两步的 callback 和余额检查，这是集成方最容易出错的地方。

## 工程判断

### 读 Uniswap V3 先问五句

1. **当前值是什么单位？** `price`、`sqrtPriceX96`、`tick`、Q128 的 feeGrowth，还是 token 数量？
2. **这个头寸在不在当前价格区间内？** `tickLower` / `tickUpper` 是多少，边界是否按 tickSpacing 对齐？
3. **这一步改的是哪层状态？** 活跃 liquidity、tick 边界、Pool position 快照，还是 Manager 的 NFT？
4. **费用在哪里？** 是全局 feeGrowth 的差值，Pool 的 `tokensOwed`，还是已经 collect 到钱包？
5. **我卡在哪一层？** 概念层（集中流动性）、状态层（tick / position），还是数学层（SwapMath / TickMath）？

### 状态对象速查表

| 对象 | 先看什么 | 常见误解 |
|---|---|---|
| `slot0` | `sqrtPriceX96`、`tick`、`feeProtocol`、`unlocked` | 把 sqrtPriceX96 当价格 |
| `liquidity` | 当前 tick 活跃 L 总量 | 把池子总流动性当成所有区间的流动性 |
| `ticks[tick]` | `liquidityGross`、`liquidityNet`、`feeGrowthOutside` | 忽略 tick 是否初始化 |
| `positions[key]` | Pool 聚合 position，owner 通常是 Manager | 把 NFT 持有人当成 Pool position owner |
| Manager 的 `_positions[tokenId]` | 单个 NFT 的区间、L、费用快照 | 以为只读 Pool 就能展示用户头寸 |
| `feeGrowthGlobal` | Q128.128 累加值 | 直接拿它当某个头寸的收益 |
| `observations` | 预言机环形缓冲、容量 | 忽略 cardinality 与 TWAP 可用性 |

### 三个常见误区

- **用 V2 的储备比算价格**：V3 的价格在 `slot0`，储备中包含区间外闲置资产，不能直接相除；
- **把 NFT 持有人当成 Pool 里的 position owner**：Pool 里通常是 Manager 合约持有聚合头寸，NFT 权益在 Manager 层；
- **把未 collect 的费用当成钱包余额**：手续费在 feeGrowth / tokensOwed 里，需要 touch 或 collect 才转出。

### 本节小结

Uniswap V3 的复杂度来自「流动性表达方式变了」，而不是单纯的代码变多。先抓住集中流动性这个核心变化，再按「价格与 tick → 活跃流动性 → 头寸记账 → 手续费累加 → swap 主路径」的顺序读，你会发现那些看起来很吓人的数学，都只是这条主线上的精确计算。复杂协议阅读最重要的不是速度，而是结构感。
