# 第 6 章练习题参考答案：阅读 Uniswap V3

## 概念题

1. **因为 V3 改变的是“流动性如何表达”，不是给 V2 加字段。** V2 所有人共享全区间 LP、状态是一对储备；V3 把流动性拆成带 `[tickLower, tickUpper]` 的区间头寸，价格存 `slot0.sqrtPriceX96` / `tick`，手续费用 `feeGrowth` 累加器分摊，swap 穿越 tick 时按 `liquidityNet` 增减活跃流动性，头寸还分成 Pool 与 Manager 两层记账。
2. **因为 V3 的第一心智模型是“头寸只在价格区间内生效”。** 先画价格区间与头寸关系，才能理解 tick、活跃流动性、区间外单边资产和费用归属；直接画函数调用图会被 `swap` 循环、回调与数学库淹没，抓不到设计核心。
3. **因为 V3 的状态变化由价格移动和 tick 穿越驱动。** 价格用 `sqrtPriceX96` 表示、用 tick 离散化；每跨过一个已初始化 tick，活跃流动性按 `liquidityNet` 增减、`feeGrowthOutside` 翻转、预言机更新，头寸也从两种资产变成单一资产并停止赚费。
4. **因为数学库只是主线上的精确计算，不是系统骨架。** 先抓概念层、状态层和路径层，知道每一步在改哪个状态（价格、流动性、tick、头寸、费用），再看 `TickMath`、`SwapMath` 等公式就能挂回主线；一上来钻定点数学容易被细节压住。

## 分析题

1. **他跳过了概念层、状态层和路径层，直接进入数学层。**
   - 没先理解集中流动性、区间、价格与 tick 的关系，不知道 `sqrtPriceX96` 是 Q64.96 定点数而非十进制价格；
   - 没看 `slot0`、`liquidity`、`ticks`、`positions`、`feeGrowthGlobal` 这些状态对象，公式算的是谁、写回哪里都不清楚；
   - 没先追 `mint / burn / swap` 骨架与回调支付顺序，遇到 `SwapMath.computeSwapStep` 的中间变量只能疲于应付；
   - 正确顺序是：概念 → 状态 → 路径 → 外围 Manager → 数学库。
2. **会在头寸价值、价格、手续费和提取方式上多处误判。**
   - 以为所有 LP 共享同一份额、按比例赎回整个池子，忽略每个头寸只在自身区间内做市；
   - 用储备相比值算价格，忽略 V3 价格在 `slot0`、储备中包含区间外闲置资产；
   - 以为手续费自动进入余额，忽略 `feeGrowth` 差值、`tokensOwed` 和 `collect` 两步提取；
   - 忽略价格离开区间后头寸变成单一资产且不再赚费；
   - 把 NFT 持有人当成 Pool 里的 position owner，混淆 Manager 的 `tokenId` 与 Pool 的 `(owner, tickLower, tickUpper)` 聚合头寸。
3. **因为文件树按合约和库拆分，而真正的主线跨多个文件和层。**
   - 线性浏览往往先遇到 `TickMath`、`FullMath` 等底层库，还看不到它们在系统里的位置；
   - 核心状态在 `UniswapV3Pool`，头寸权益在 `NonfungiblePositionManager`，报价在 `Quoter`，交易入口在 `SwapRouter`，按文件读会来回跳；
   - 章节建议按五层阅读：概念层 → 状态层 → 路径层 → 外围层 → 数学层，每层先回答“看什么、得到什么”。

## 代码题

1. V3 阅读路线图：

   ```mermaid
   graph TD
     A["概念层：集中流动性、价格区间、tick、头寸"] --> B["状态层：slot0、liquidity、ticks、positions、feeGrowthGlobal、observations"]
     B --> C["路径层：Pool.mint / burn / collect / swap / flash"]
     C --> D["外围层：NonfungiblePositionManager、SwapRouter、Quoter"]
     D --> E["数学层：TickMath、SqrtPriceMath、SwapMath、LiquidityMath、FullMath"]
   ```
2. `mint / burn / swap` 三条主线的“先看什么、后看什么”：

   | 路径 | 先看 | 再看 | 最后 |
   | --- | --- | --- | --- |
   | `mint` | 区间是否对齐 `tickSpacing`、当前价格算出两种代币数量 | 回调 `uniswapV3MintCallback` 收款 | 更新 `liquidityGross`、`liquidityNet`、活跃 `liquidity` 与 position 快照 |
   | `burn` | `owner` 与 `[tickLower, tickUpper]` 定位 position | `pool.burn` 减少流动性并计算本金，累加 `tokensOwed` | `collect` 才真正转出资产；Manager 同步 NFT 记录 |
   | `swap` | 方向、`sqrtPriceLimitX96`、解锁状态 | 循环找下一个 tick → `computeSwapStep` → 累加 `feeGrowth` → 到边界 `cross` | 写回 `slot0` 与 `observations`，回调收款并检查余额，发 `Swap` |
3. 套用到尚未读透的协议（以 Uniswap V4 为例）的阅读骨架：

   ```text
   1. 概念层：V4 用 singleton PoolManager、hooks 与 flash accounting 重新组织池子和状态。
   2. 状态层：PoolManager 中的 pools key、Position、Bitmap 与结算（delta）状态，不再每个池子一个合约。
   3. 路径层：initialize / modifyLiquidity / swap / donate，以及 unlock 与 settle / take 的余额结算。
   4. 外围层：PositionManager、Quoter、Router 与 hooks 合约（beforeSwap / afterSwap 等）。
   5. 数学层：沿用 V3 的 tick / sqrtPrice / feeGrowth 数学，最后再读。
   ```
   先写出五层骨架，再把“我还不懂的点”标到对应层，避免直接陷入 hook 回调细节。

## 实践验收清单

- [ ] 准备并记录了 V3 官方文档与 core 仓库的版本或提交。
- [ ] 写出一句自己的“集中流动性”定义，并画出价格区间与头寸关系图。
- [ ] 列出最初最担心看不懂的三个点，并标出它们属于哪一层。
- [ ] 有一张 V3 结构骨架图，包含 `slot0`、`liquidity`、`ticks`、`positions`、`feeGrowth`。
- [ ] 一份三条核心路径阅读笔记，说明 `mint / burn / swap` 各改了哪些状态。
- [ ] 有一份“我当前还不懂什么、属于哪一层”的清单，区分概念、状态与数学。
- [ ] 至少对一个数学或库模块做了二轮阅读，并把它挂回主流程。
