# Pair 状态与 Swap 主线如何阅读

> **时效注记（2026-12）**：Uniswap V4 已于 2025 年初上线，用 singleton `PoolManager` + hooks 重新组织了池子与状态；2026 年又出现了 permissioned pools、aggregator hooks 等演进。读完本章的 V2 模型（储备 → 价格 → 不变量）再读 V4，会更容易看清 hooks 到底改变了什么。详见 [2026 版时效注记](/appendix/version-notes)。


## 先理解什么

如果你做过去中心化交易所的前端，对 swap 的直觉大概是这样：用户输入数量，页面调用某个报价接口算出能换多少，用户确认后调 Router 的 `swapExactTokensForTokens`，交易成功，余额刷新。这很像一个「后端算价、前端提交、账本更新」的流程。

链上世界把这三个假设都改掉了：

- **没有后端算价**。`getAmountsOut` 只是根据池子当前储备做的纯计算，不锁定任何价格；从读到报价到交易真正执行，储备可能已经被别人的交易改掉。
- **Router 不持有资金，也不是账本**。它只是编排器：算路径、把输入转给第一个 Pair、调用 `swap`。真正的资金和会计在 `UniswapV2Pair`。
- **`swap` 的参数里没有 `amountIn`**。Pair 只接收「我要转出多少」和「转给谁」，输入多少靠执行时读取实际余额、减去上次储备来反推。
- **储备不是余额**。`reserve0` / `reserve1` 是上一次确认的会计快照，`balanceOf(pair)` 是现实余额。直接转账、手续费代币、闪电贷都会让两者暂时分开。

这一章的最小研究对象是：**Pair 的少数几个状态，以及 `mint` / `burn` / `swap` 这三条会改变状态的入口**。Factory 只负责造池子，Router 只负责编排，Library 只负责纯数学，先把 Pair 读明白，其他文件就会自动归位。

### 先把几个词钉牢

**储备记账（Reserve Accounting）**：Pair 内部的 `reserve0` / `reserve1` 与实际代币余额之间的会计关系。它让 Pair 能通过「实际余额 − 上次储备」识别每一笔的真实输入输出，而不需要相信调用方传入的金额。工程后果是：余额和储备一旦脱节（直接转账、fee-on-transfer 代币、闪电贷未归还），所有差额计算都会变化，读源码时先看 `_update` 何时把储备写回去。

**k 不变量（k Invariant）**：Uniswap V2 用乘积关系约束池子状态的核心条件：扣除手续费后的两种资产乘积不能小于上一次的乘积。它存在是因为 AMM 没有订单簿和撮合方，必须用数学条件保证池子不被掏空、价格随储备比例移动。工程后果是：读 `swap` 要盯住「余额差怎么反推输入」和「调整后的乘积怎么检查」，这也是闪电贷能在同一笔交易里先借后还的基础。

**手续费路径（Fee Path）**：0.3% 手续费如何留在池子里、变成 LP 价值、以及协议开启收费后如何通过 `_mintFee` 铸出协议 LP。它同时激励流动性提供者和协议本身。工程后果是：手续费不是单独一笔转账，而是通过「输入打折」体现在不变量检查里；协议费只在 `mint` / `burn` 时结算，`kLast` 记录的是上一次结算点。

**LP Mint / Burn**：添加或移除流动性时铸造、销毁 LP 份额的机制。首次添加按 `sqrt(amount0 × amount1)` 计算份额并永久锁定最少的 `MINIMUM_LIQUIDITY`，之后按当前储备比例取较小值铸造。它让 LP 份额代表池子所有权，并防止首次存款攻击。工程后果是：LP 赎回按**比例**而非固定价格，取整总偏向池子，`mint` / `burn` 都会先处理协议费。

### 先建立一个最小模型

```text
UniswapV2Factory：createPair / getPair，只负责造池子
        │
        ▼
UniswapV2Pair（资金和核心会计都在这里）
  状态：token0 / token1（按地址排序）
        reserve0 / reserve1（uint112，上次确认的储备）
        totalSupply / balanceOf / allowance（LP 份额）
        kLast、price0CumulativeLast、price1CumulativeLast
  入口（都带 lock）：
        mint(to)  ← 调用前先转入两种资产，再按余额差铸 LP
        burn(to)  ← 调用前先转入 LP，再按份额赎回资产
        swap(amount0Out, amount1Out, to, data)
                  ← 先乐观转出，可选回调，最后按余额差检查 k
        sync() / skim(to)  ← 处理储备与余额不一致
  内部记账：_update(...) 统一写储备、累计价、发出 Sync

UniswapV2Router02（编排器，不持有资金）
  addLiquidity / removeLiquidity / swapExactTokensForTokens ...
UniswapV2Library（纯数学：getAmountOut、getAmountsOut、pairFor）
```

读这张图抓住四点：Factory 只造池子；Pair 才是账本；Router 只是编排，多跳时把上一跳的输出直接转给下一个 Pair；`_update` 是唯一写储备的地方。

### 一个具体的例子

假设池子 `token0 = X`、`token1 = Y`，当前 `reserve0 = 100 X`、`reserve1 = 10,000 Y`，`k = 1,000,000`。用户用 10 X 换 Y，Router 先报价：

```text
amountInWithFee = 10 × 997 = 9,970
amountOut = 9,970 × 10,000 / (100 × 1000 + 9,970) ≈ 906.61 Y
```

Router 先把 10 X 转到 Pair，再调用 `Pair.swap(0, 906.61, to, 空数据)`。Pair 内部顺序是：

1. 检查有输出、输出小于对应储备，且 `to` 不是代币合约本身；
2. 先把 906.61 Y 转给 `to`；`data` 为空，不触发闪电贷回调；
3. 读余额：`balance0 = 110 X`，`balance1 = 10,000 − 906.61 = 9,093.39 Y`；
4. 反推输入：

```text
amount0In = 110 - (100 - 0) = 10 X
amount1In = 9,093.39 > (10,000 - 906.61) ? ... : 0 = 0
```

5. 检查不变量（手续费 3/1000 先扣掉）：

```text
balance0Adjusted = 110 × 1000 - 10 × 3 = 109,970
balance1Adjusted = 9,093.39 × 1000 = 9,093,390
要求：109,970 × 9,093,390 ≥ 100 × 10,000 × 1000²
左边约 1.0000001 × 10¹²，右边 1.0 × 10¹²，通过
```

6. 调用 `_update(110, 9,093.39, ...)` 更新储备和累计价，发出 `Sync` 和 `Swap`。

交易结束后，`k` 从 `1,000,000` 变成 `110 × 9,093.39 ≈ 1,000,273`，多出来的是留在池子里的手续费；`totalSupply` 没变，所以每个 LP 份额背后的资产多了一点。

这个例子把四个词串起来了：**储备记账**决定输入是 10 而不是参数里的某个数；**k 不变量**决定 906.61 是否可接受；**手续费路径**决定 0.3% 留在池子里；**LP Mint / Burn** 决定这些手续费最终归谁。

## 为什么重要

### 排障时，你能定位到「是哪一步不满足」

- `UniswapV2: K`：不变量检查失败。可能是输入不足、闪电贷回调没足额归还，或代币转账时被扣税；
- `UniswapV2: INSUFFICIENT_OUTPUT_AMOUNT`：要转出的数量大于允许的储备，或 Router 的最小输出没满足；
- `UniswapV2: EXPIRED`：Router 的 `deadline` 过了；
- `UniswapV2: LOCKED`：重入了正在执行的 `mint` / `burn` / `swap`；
- 报价和成交差很大：不是公式错了，而是报价时和成交时的储备已经不同。

知道这些检查在 `swap` 的哪一行，你就能区分是前端报价问题、滑点设置问题，还是代币本身的行为问题。

### 状态设计上，你理解了「为什么不直接传 amountIn」

Pair 不信任调用方，它只信任**实际余额**。这种设计让同一个 `swap` 同时支持普通交换和闪电贷（先转出、回调、最后检查余额），也让 Router 在多跳时能把中间资产直接传给下一个 Pair。代价是：所有集成方都必须理解「余额差」和「先转出后检查」的语义。

### 安全审查上，你知道攻击面集中在哪

- **现货价格可被操纵**：外部协议若直接读 Pair 的储备比值，很容易在一笔交易内被推高或压低；TWAP 累计价正是为此存在；
- **闪电贷的原子性**：Pair 先转出，回调后检查 `k`；不还钱则整笔 revert，所以攻击者可以在同一笔交易里借到巨额资产去操纵别的协议；
- **fee-on-transfer / rebasing 代币**：实际到账少于预期时，普通 swap 可能触发 `K` 失败；这就是 Router 要提供 `SupportingFeeOnTransferTokens` 系列函数的原因；
- **首次存款攻击**：`MINIMUM_LIQUIDITY` 永久锁在零地址，避免池子份额被抽到极小时再通过捐赠操纵份额价格。

### 读源码的方式上，你会先读 Pair，再读 Router

Router 的函数很多，大多只是参数组合不同；`UniswapV2Library` 是纯数学；真正决定状态的是 Pair。先读 Pair 的 `mint`、`burn`、`swap`、`_update`，再看 Router 怎么调用它们，整个协议其实很小。

## 核心机制

### 1. Pair 是唯一持有资金和维护会计的合约

Factory 管「有哪些池子」，Pair 管「一个池子的全部状态」，Router 管「怎么把用户意图翻译成对 Pair 的调用」。Pair 的关键状态分四组：

- **身份**：`factory`、`token0`、`token1`，两代币按地址排序，内部计算都以这个顺序为准；
- **资金会计**：`reserve0`、`reserve1`（`uint112`）、`blockTimestampLast`；
- **份额**：`totalSupply` 和 ERC20 的 `balanceOf`、`allowance`；
- **价格与协议费**：`price0CumulativeLast`、`price1CumulativeLast`、`kLast`。

为什么把状态都放在 Pair？因为一次交换必须原子地完成「转出—收款—检查—更新」，状态散落在多个合约里就难以保证不变量。Router 不保存任何用户余额，只是临时中转资产，然后立刻调用 Pair。

看多跳 A→B→C 的资金流：Router 先把 A 从用户转到 `Pair(A,B)`，调用 `swap` 时把 `to` 设为 `Pair(B,C)`；`Pair(A,B)` 把 B 直接转给 `Pair(B,C)`，随后 Router 调用 `Pair(B,C)` 的 `swap` 把 C 转给用户。Router 全程不持有 B，也不维护中间余额。

**工程含义**：排查兑换时把注意力放在资金真正落到的 Pair 上，Router 只是调用者。看事件时也以 Pair 的 `Swap` / `Sync` / `Mint` / `Burn` 为准。

### 2. 储备记账：reserve 是「上次确认值」，余额才是现实

`reserve0` / `reserve1` 不是实时的 `balanceOf`，而是上一次 `_update` 时的记录。现实余额可能因为以下原因偏离储备：有人直接向 Pair 转账；有人调用 `sync()` 或 `skim()`；代币在转账时扣税或增发；闪电贷回调期间资产先转出、还没归还。

Pair 的三个入口都利用这个差额工作：

```text
mint(to):   amount0 = balance0 - reserve0；amount1 = balance1 - reserve1
            → 把新增差额当作流动性
burn(to):   amount0 = liquidity × balance0 / totalSupply；amount1 同理
            → 按当前实际余额的比例赎回
swap(...):  amount0In = balance0 - (reserve0 - amount0Out)；amount1In 同理
            → 用余额差反推真实输入
```

`sync()` 把储备强制对齐到当前余额；`skim(to)` 把「余额 − 储备」的超出部分转走。

举个例子：池子储备是 100 X / 10,000 Y，有人直接往 Pair 转了 10 X。此时 `balanceOf(pair) = 110 X`，但 `reserve0` 还是 100 X，报价仍按 100 X 算。下次有人调用 `mint`，这 10 X 会被当成流动性贡献；或者先调用 `sync`，储备变成 110 X，价格才真正改变。

**工程含义**：不要把 `reserve` 和 `balanceOf` 混着用。看报价用 `getReserves`，看真实到账用 `balanceOf`；理解 `sync` / `skim`，才能解释为什么「白送资产」会改变池子状态，也才能理解 fee-on-transfer 代币为什么让普通 swap 失败。

### 3. k 不变量与 swap 的结算顺序：先转出、可选回调、最后算账

`swap(uint amount0Out, uint amount1Out, address to, bytes calldata data)` 没有输入金额，输入由 Pair 在最后通过余额差算出。函数的顺序很有讲究：

1. 检查输出量非零且小于对应储备，检查 `to` 不是 `token0` / `token1`；
2. **乐观转出**：先把 `amount0Out` / `amount1Out` 转给 `to`；
3. 如果 `data` 非空，调用 `to` 的 `uniswapV2Call(msg.sender, amount0Out, amount1Out, data)`，这就是闪电贷；
4. 回调结束后读 `balance0` / `balance1`，计算输入：

```solidity
uint amount0In = balance0 > _reserve0 - amount0Out
    ? balance0 - (_reserve0 - amount0Out) : 0;
uint amount1In = balance1 > _reserve1 - amount1Out
    ? balance1 - (_reserve1 - amount1Out) : 0;
```

5. 扣掉 0.3% 手续费后检查乘积：

```solidity
balance0Adjusted = balance0.mul(1000).sub(amount0In.mul(3));
balance1Adjusted = balance1.mul(1000).sub(amount1In.mul(3));
require(
    balance0Adjusted.mul(balance1Adjusted) >=
    uint(_reserve0).mul(_reserve1).mul(1000**2),
    'UniswapV2: K'
);
```

6. 调用 `_update` 写入新储备、累计价，发出 `Sync` 和 `Swap`。

为什么要「先转出」？因为闪电贷需要在同一笔交易里先拿到资产，用它去做别的事，再在回调里归还。Pair 不关心中间发生了什么，只在最后检查：扣掉手续费后乘积有没有变小。如果没还够，`K` 检查失败，整笔交易连同回调里的所有操作一起回滚。如果完全没有输入，`amount0In` 和 `amount1In` 都是 0，会在 `INSUFFICIENT_INPUT_AMOUNT` 处失败。

**工程含义**：读 `swap` 不要按「先检查输入、再转出、再记录」的直觉去读，它的顺序是**先转出、可选回调、最后算账**。这决定了闪电贷的玩法，也决定了任何不还钱的回调都必然 revert。

### 4. 手续费路径：0.3% 如何进入 LP 和协议

0.3% 手续费藏在两个地方：Router / Library 报价时用 `amountIn × 997 / 1000` 作为有效输入；Pair 检查时用 `balance × 1000 − amountIn × 3`，等价于扣掉输入的 3/1000。手续费没有转走，它留在了储备里，所以每次 swap 后 `k` 略微变大；`totalSupply` 不变，于是每个 LP 份额背后的资产变多。

协议费是另一条路径。Factory 有 `feeTo` 地址（由 `feeToSetter` 管理）。当 `feeTo` 不为零时，Pair 在 `mint` 和 `burn` 开头调用 `_mintFee`：

```text
rootK = sqrt(reserve0 × reserve1)
rootKLast = sqrt(kLast)
如果 rootK > rootKLast：
  liquidity = (rootK - rootKLast) × totalSupply / (rootK × 5 + rootKLast)
  把这部分 LP 铸给 feeTo
```

按 Uniswap 文档，这对应手续费增量的 1/6 归协议（0.3% 中的 0.05%），其余归 LP。`_mintFee` 只在 `mint` / `burn` 时执行，不在每次 `swap` 时执行；`kLast` 也只在 `mint` / `burn` 后、且 `feeOn` 为真时更新。协议费是「在流动性事件上结算」的，`kLast` 记录上一次结算点。

**工程含义**：LP 收益会「自动」增长，是因为手续费留在储备里；fork 项目经常改 `feeTo`，因为它是协议收入的开关。读 `mint` / `burn` 时先看 `_mintFee`，你就知道用户拿到的是扣掉协议费之后的份额。

### 5. LP Mint / Burn：份额、最小流动性与取整

LP 份额代表对池子的按比例所有权，所以 `mint` 和 `burn` 都围绕「比例」计算。

`mint(to)` 的核心步骤：

```text
1. 调用者先把 token0 / token1 转到 Pair；
2. _mintFee 先结算协议费；
3. amount0 = balance0 - reserve0；amount1 = balance1 - reserve1
4. 如果 totalSupply == 0：
     liquidity = sqrt(amount0 × amount1) - MINIMUM_LIQUIDITY
     _mint(address(0), MINIMUM_LIQUIDITY)
   否则：
     liquidity = min(amount0 × totalSupply / reserve0,
                     amount1 × totalSupply / reserve1)
5. require(liquidity > 0)
6. _mint(to, liquidity)；_update(balance0, balance1, ...)
```

几个细节值得记住：`MINIMUM_LIQUIDITY = 1000` 首次铸币时永久锁在零地址，防止池子份额被抽到极小时通过捐赠把后来者的份额取整成 0；后续按 min 取整，存入比例不匹配时只按较少的一边算份额，多出来的部分留在池子里；Pair 不负责 `transferFrom`，只看余额差，所以 Router 必须先转资产再调 `mint`。

`burn(to)` 则先要求调用者把 LP 转到 Pair，然后 `liquidity = balanceOf[address(this)]`，调用 `_mintFee`，按 `liquidity × balance / totalSupply` 算出两种资产，`_burn` 掉 Pair 持有的 LP，再转账并 `_update`。赎回按比例，LP 的资产份额不会被价格波动直接吃掉（除了无常损失），手续费积累通过 `balance / totalSupply` 的增加体现。

**工程含义**：读 `mint` / `burn` 时永远先问「这里的 `amount` 是按储备还是按实际余额算的？」以及「取整后多出来的资产去哪了？」这两个问题能解释大部分「存进去比预期少、取出来比预期多/少」的现象。

### 6. 读 Router 的顺序：先把 Pair 读清，再把 Router 当编排器

Router 只做三件事：计算路径和金额、搬运输入、按顺序调用 Pair。以 `swapExactTokensForTokens` 为例：先 `getAmountsOut` 报价并检查 `amountOutMin`，把输入从用户转到第一个 Pair，然后对路径上每个 Pair 计算输出方向、把下一个接收方设为下一个 Pair 或最终用户、调用 `pair.swap(...)`。`deadline` 和 `amountOutMin` 都是 Router 的用户保护，不是协议状态。

Router 还有一个分支是 `*SupportingFeeOnTransferTokens` 系列。普通 `swapExactTokensForTokens` 按预期金额调用 `swap`，代币扣税会导致实际到账少于预期，最终在 `K` 检查处失败；支持手续费代币的版本则根据每个 Pair 的**实际余额**重新计算输出，用调用前后的余额差检查最终最小输出。

**工程含义**：读 Router 不必记住每个函数的区别，先看它调用了哪个 Pair、传了什么 `to`、用了哪种报价方式。把 Router 当成「路径编排器」，把 Pair 当成「结算引擎」。

## 工程判断

### 读 Uniswap V2 之前先问五句

1. **我现在看的是 Router 还是 Pair？** Router 只编排，Pair 才结算；
2. **这个入口在改哪类状态？** 储备、实际余额、LP 总量，还是 `kLast` / 累计价？
3. **输入金额从哪里来？** 是函数参数、Router 预期值，还是余额差？
4. **哪条检查会 revert？** 输出上限、输入下限、重入锁，还是不变量 `K`？
5. **手续费落在哪？** LP 手续费如何进入储备，协议费何时通过 `_mintFee` 结算？

### 常见错误与排查对照

| 现象 | 优先检查 |
|---|---|
| 交易报 `UniswapV2: K` | 输入是否真的到账、闪电贷回调是否足额归还、是否 fee-on-transfer 代币 |
| 报 `INSUFFICIENT_OUTPUT_AMOUNT` | 要求输出是否大于储备，或 Router 的 `amountOutMin` 是否过高 |
| 报 `EXPIRED` | Router 的 `deadline` 是否已过 |
| 报 `LOCKED` | 是否在回调里重入同一个 Pair 的 `mint` / `burn` / `swap` |
| 报价和成交差很多 | 报价后池子状态是否变化、滑点、是否走了多跳 |
| 直接转账后价格没变 | 储备未 `sync`，报价仍用旧储备 |
| 添加流动性后份额比预期少 | 资产比例不匹配、取整、或协议费开启 |
| 取出资产比预期少 | 按比例赎回、取整、资产比例变化 |

### 四个常见误区

- **只读 Router 不读 Pair**：Router 函数很多，但真正的状态和约束在 Pair；
- **把 `reserve` 当成 `balanceOf`**：忽略直接转账、`sync` / `skim` 和手续费代币的影响；
- **以为 `swap` 的参数里有输入金额**：输入由余额差反推，这是理解闪电贷和多跳的关键；
- **把 `mint` / `burn` 当成按固定价格兑换**：LP 是比例所有权，取整和多存的部分都归池子。

### 一份可照着填的 Pair 阅读笔记

```text
协议：Uniswap V2 Pair
核心状态：
  - reserve0 / reserve1：
  - totalSupply / balanceOf：
  - kLast：
  - price0CumulativeLast / price1CumulativeLast：
三条入口：
  - mint：谁先转资产？份额怎么算？协议费在哪？
  - burn：LP 怎么进入 Pair？按什么比例赎回？
  - swap：输出怎么限制？回调在哪？K 怎么检查？
一条不变量：
  - 调整后的 balance0 × balance1 ≥ reserve0 × reserve1 × 1000²
一条事件链：
  - Sync → Swap / Mint / Burn
```

### 本节小结

Uniswap V2 的源码量不大，但它把 AMM 的核心会计压缩到了极少的几个状态和三条路径里。读它的正确姿势不是记住每个函数，而是先抓住 Pair 的储备记账、`k` 不变量、手续费路径和 LP 份额，再把 Router 当作编排器。做到这一点，你读到的就不再是「经典代码片段」，而是一台真正运行中的池子机器。
