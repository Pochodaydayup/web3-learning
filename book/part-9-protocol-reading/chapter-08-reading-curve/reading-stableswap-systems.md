# 怎样阅读稳定交换系统

## 先理解什么

前面读 Uniswap V2 和 V3 时，你大概形成了两个 AMM 直觉：

- 池子里两种资产，价格由储备比例或集中流动性决定；
- 交换沿着一条曲线移动，滑点由曲线形状和当前状态决定。

如果你把这两个直觉直接套到 Curve，很快就会觉得它「怪」：同样是稳定币兑换，为什么 Curve 的滑点可以低到几乎感觉不到？为什么它要引入一个叫「放大系数」的参数？为什么池子失衡时表现和普通 AMM 不一样？为什么 LP 份额还会有个 `virtual_price`？

原因在于，Curve 的 StableSwap 不是「任何两种资产都能交换」的通用 AMM，它从设计一开始就带着一个明确假设：

> **池子里的资产价格本应彼此接近，比如稳定币、锚定资产或包装资产。**

这个假设决定了它的数学、参数和风险结构。理解这一点，比背下几条公式重要得多：

- 当资产接近 1:1 时，StableSwap 希望曲线尽量平，交易滑点极低；
- 当池子失衡时，曲线要逐渐变得像恒定乘积，防止池子被单边抽干；
- 这个「多平」由放大系数 `A` 控制，`A` 既是效率参数，也是风险参数；
- 如果某天某个稳定币真的脱锚了，高 `A` 反而可能让 LP 被更便宜地换走健康资产；
- 手续费、管理费、LP 份额价值和参数变更，都要放进同一张阅读图里。

另外，Curve 不是只有一个合约实现。经典的 StableSwap 池、metapool、较新的 StableSwapNG、以及针对波动资产的 CryptoSwap（2Crypto / 3Crypto）在数学和接口上都有差异。本章聚焦 StableSwap 这一脉的阅读方法，读具体池子时先确认它属于哪一代实现。

### 先把几个词钉牢

**放大系数（Amplification Coefficient）**：稳定池里控制曲线形状的参数 `A`。它存在是因为稳定资产在正常情况下价格接近 1:1，可以用更平的曲线获得更低滑点；`A` 越大，曲线在平衡附近越接近「恒定和」，`A` 越小越接近「恒定乘积」。工程后果是：`A` 不是单纯提高效率的旋钮，高 `A` 在脱锚时会放大 LP 被套利抽走健康资产的风险；读合约要确认 `A` 的精度（`A_PRECISION` 等）、当前值和是否正在 `ramp_A`。

**不变量曲线（Invariant Curve）**：用方程约束池子储备和报价关系的数学曲线。StableSwap 把恒定和项与恒定乘积项按 `A` 混合起来，核心是求解不变量 `D` 和在给定一边余额时求另一边余额 `get_y`。它存在是因为 AMM 没有订单簿，必须用不变量定义「什么状态是合法的」以及「一次交换能换出多少」。工程后果是：读 Curve 要先理解 `D` 和 `get_D` / `get_y`，再读 `exchange`；很多报价、LP 铸造和 `virtual_price` 都从 `D` 出发。

**Virtual Price（虚拟价格）**：`D` 与 LP 总量 `totalSupply` 的比值（通常以 1e18 为 1），代表每份 LP 份额相对的内部价值。它存在是为了给 LP 份额一个可比较、可组合的内部价值尺，供前端、收益聚合器和其他池子（如 metapool）使用。工程后果是：正常运行时它随手续费累积而上升，但它是名义不变量口径，不是市场价格；资产脱锚时，它可能仍然看起来稳定甚至上升，而 LP 的真实价值已经下降。

**Imbalance（失衡）**：池子实际储备比例偏离目标配比的状态，比如 50/50 池变成 70/30。它存在是因为交易和单边存取必然会把池子推到不平衡状态，StableSwap 允许失衡但会对失衡定价和收费。工程后果是：失衡越大，单边交易和单边存取的费用、滑点越高；在脱锚场景下，高 `A` 加高失衡会让 LP 承受更大损失；读源码时要看 `balances` / `xp` 与 `D` 的关系。

### 先建立一个最小模型

```text
StableSwap 池（以两币池为例）
  状态：
    balances[0..n-1]       池内余额（按各币精度存储）
    xp[i]                  balances[i] 归一化到 18 位后的值（含 rate）
    amp / A                放大系数（合约里常带 A_PRECISION）
    fee、admin_fee         交易费率和其中归 admin 的比例
    totalSupply            LP 份额总量
    admin_balances[i]      admin 可提取的手续费
  数学：
    D = get_D(xp, amp)                 不变量值
    y = get_y(i, j, x, xp, amp)        给定一边余额，求另一边
    get_virtual_price() = D × 1e18 / totalSupply
  三条主路径：
    exchange(i, j, dx, min_dy)         → 报价、扣费、更新 balances / admin fee
    add_liquidity(amounts, min_mint)   → 按 D 增量铸 LP（不平衡时收费）
    remove_liquidity / one_coin        → 按比例或单边赎回
  控制面：
    owner / admin、fee 变更、ramp_A、metapool 扩展
```

读这张图抓住三个要点：第一，池子的核心状态是 `balances` 和 `xp`，`D` 是从它们算出来的不变量；第二，`A` 决定曲线的局部形状，进而决定滑点和脱锚风险；第三，LP 份额的价值由 `D / totalSupply` 体现，而不是某一个币的余额。

### 一个具体的例子

假设一个 USDC/USDT 池，两边各 1,000,000，总 LP 份额 2,000,000，`D ≈ 2,000,000`，`virtual_price` 初始为 1.0。

**场景一：正常兑换。** 用户用 10,000 USDC 换 USDT。因为池子平衡且 `A` 较高，报价非常接近 1:1，滑点远小于同样规模的恒定乘积池；交换完成后扣除少量手续费，手续费留在池子里，`D` 略微增加，`totalSupply` 不变，于是 `virtual_price` 从 1.0 缓慢上升到比如 1.00005。LP 没有收到转账，但每份 LP 对应的内部价值增加了。

**场景二：池子失衡。** 大量用户把 USDC 换成 USDT 后，池子变成 1,500,000 USDC / 500,000 USDT。此时再用 USDC 换稀缺的 USDT，报价就会变差；反过来用 USDT 换 USDC 则更划算。套利者会把池子往平衡方向推，但在这个过程中，失衡本身已经改变了价格和滑点。如果此时有人单边存入 USDC 或单边取出 USDT，还会触发额外的失衡费用。

**场景三：USDT 脱锚到 0.90 美元。** 高 `A` 的特性是让池子在接近平衡时保持「几乎 1:1」的报价。这意味着套利者可以不断拿价值 0.90 的 USDT 按接近 1:1 的价格换走池子里的 USDC，直到池子被大量 USDT 填满。LP 表面上看到 `virtual_price` 可能没有大跌（因为 `D` 是按名义值算的），但手里持有的 USDT 实际价值已经下降，真实损失很大。如果 `A` 更低，曲线会更早反映失衡，套利者换走健康资产的速度会慢一些，代价是正常时期滑点更高。

**场景四：管理费与参数。** 每次交换的手续费中有一部分记入 `admin_balances`，管理员可以提取，不归 LP；`virtual_price` 反映的是 LP 可分享的 `D`。管理员还可以通过 `ramp_A` 在一段时间内调整 `A`，或更改费率；这些参数变化会同时改变上面的收益与风险。

这个例子把四个词串了起来：`A` 改变曲线形状；`imbalance` 改变价格和滑点；`D` 与 `virtual_price` 反映 LP 内部价值；而这一切都建立在不变量曲线之上。

## 为什么重要

### 前端报价和滑点不再是「恒定乘积公式」

如果你用 Uniswap V2 的 `x × y = k` 公式去估算 Curve 的兑换，结果会差很多。Curve 的报价要经过 `get_D` / `get_y`（或直接调 `get_dy`），并且要考虑：

- 池子当前的 `balances` / `xp` 是否失衡；
- 当前的 `A` 以及是否正在 ramp；
- 手续费和 admin fee 的扣费方式；
- 不同池子版本（StableSwap、StableSwapNG、metapool、CryptoSwap）的接口差异。

理解这些，才能正确展示「预计收到」「价格影响」「最小收到」和「单边存取费用」。

### 解释「低滑点」和「脱锚风险」如何同时存在

Curve 的低滑点不是魔法，而是用资产相关性假设换来的：`A` 越高，正常时交易体验越好，但假设破裂时 LP 损失越集中。这个 trade-off 会直接体现在：

- 为什么高 `A` 的稳定币池在脱锚事件中损失更大；
- 为什么治理要逐步调整 `A` 而不是突然拉高；
- 为什么单边流动性操作要收失衡费；
- 为什么 `virtual_price` 不能单独当作 LP 的「真实净值」。

### 读源码时，先抓数学骨架再看实现

Curve 的合约里会有大量定点运算、循环和边界判断，如果从第一行开始读很容易陷进去。先理解三个东西——不变量曲线、放大系数、费用路径——再看 `exchange`、`add_liquidity`、`remove_liquidity`，你会发现实现只是这些概念的精确化。

### 安全审计时，风险集中在参数和假设

Curve 池的风险面包括：脱锚时高 `A` 的 LP 损失、预言机 / rate 输入（尤其是 metapool）、管理权限（owner / admin / fee 变更 / `ramp_A`）、`virtual_price` 被误用为价格、以及不同版本合约的边界差异。读源码时要把这些控制面和数学面一起看。

## 核心机制

### 1. 先确认池子在假设什么资产关系

读任何 Curve 池，第一步不是看函数，而是确认它服务的资产：

- 是稳定币对（USDC/USDT、USDC/DAI 等），还是锚定 ETH 的衍生资产（stETH/ETH、rETH/ETH）？
- 是普通池（plain pool）、metapool（把另一个池的 LP token 当作资产），还是 CryptoSwap（面向波动资产的另一套曲线）？
- 池子的 `rates` / 价格来源是什么？有没有依赖某个池的 `virtual_price` 或外部 rate？

为什么这一步最关键？因为 StableSwap 的全部设计都建立在「大多数时候资产价格接近」这个假设上。如果资产本身波动很大，StableSwap 的曲线和 `A` 参数就不合适，应该使用 CryptoSwap 这类不同实现。metapool 则把一层风险叠到另一层上：metapool 里的 base pool LP 价格来自 base pool 的 `virtual_price`，base pool 出问题时 metapool 也会受牵连。

**工程含义**：读源码前先写一句话总结「这个池子假设什么资产关系、依赖哪些外部 rate」，它决定了你应该用什么心态理解 `A`、滑点和最坏情况。

### 2. 不变量曲线与 A：在恒定和与恒定乘积之间调形

StableSwap 的不变量可以写成下面这个形式（`n` 为币种数量，`x_i` 为归一化余额，`D` 为不变量）：

```text
A × n^n × Σx_i + D = A × D × n^n + D^(n+1) / (n^n × Πx_i)
```

不需要背这个式子，抓住两个极端就够了：

- 当 `A → ∞` 时，方程趋近于 `D ≈ Σx_i`，也就是**恒定和**：不管怎么换，总价值不变，价格被钉在 1:1 附近；
- 当 `A → 0` 时，方程趋近于推广的**恒定乘积**：`D ≈ n × (Πx_i)^(1/n)`，两币时就是 `x × y = k` 的变体。

Curve 的 `A` 就是在这两个极端之间取一个位置。实现上，`get_D` 用牛顿迭代求 `D`，`get_y` 在给定其他币余额的情况下求目标币的新余额；合约里的 `amp` 通常还会带精度放大（例如 `A_PRECISION`），所以你在代码里看到的数值不一定是白皮书里的裸 `A`。

看一个直观对比：同样是 1,000,000 / 1,000,000 的池子，`A = 100` 时，小额兑换的报价非常接近 1:1；`A = 10` 时，同样大小的兑换滑点会更大，但脱锚时价格也会更快偏离 1:1。再看极端情况：如果池子已经严重失衡，高 `A` 仍然试图维持接近 1:1 的边际价格，这既能让套利更快把池子拉回平衡，也会在资产真的失去锚定时让 LP 更快被换走健康资产。

**工程含义**：读 Curve 时应把 `A` 当成一等风险参数，而不是「越大越好」的性能选项。确认 `A` 的精度、当前值、是否在 ramp，以及在不同失衡程度下它对价格的影响。

### 3. Imbalance：失衡如何改变价格、滑点和 LP 风险

StableSwap 允许池子失衡，但失衡会通过曲线改变边际价格。直观上：

```text
平衡附近：曲线平缓，价格接近 1:1，滑点小
轻中度失衡：价格开始偏离，换稀缺资产更贵
严重失衡：曲线越来越像恒定乘积，滑点显著增大
```

失衡不仅影响 `exchange`，也影响流动性操作：

- **按比例存取**：按当前份额比例存入或取出所有币，不改变失衡程度，通常不收失衡费（具体以版本为准）；
- **单边或不平衡存取**：只存一种币、只取一种币，会改变池子比例，通常要收失衡费用；
- **套利**：失衡时，反向交易更划算，套利者会推动池子回到平衡，但这也意味着失衡本身就是市场信息。

在脱锚场景下，失衡和 `A` 会相互作用：高 `A` 让池子在偏离 1:1 之前仍按接近 1:1 报价，套利者会把健康币换走；当池子越来越失衡时，曲线才会明显弯曲。低 `A` 更早反映偏离，保护 LP 一些，但正常时期的滑点更高。

**工程含义**：读 `exchange`、`add_liquidity`、`remove_liquidity_one_coin` 时，注意它们都基于当前 `balances` / `xp` 和 `D` 计算；失衡费是隐藏成本的重要来源。做前端时，要展示当前池子比例和单边操作费用，而不是只展示「1:1」。

### 4. Virtual Price：LP 份额价值的内部标尺

`get_virtual_price()` 的定义很简单：

```text
virtual_price = D × 1e18 / totalSupply
```

它衡量的是「每份 LP 份额对应多少内部不变量价值」。新池子初始时 `D` 和 `totalSupply` 通常按 1:1 对应，`virtual_price = 1e18`；随着交易手续费留在池内，`D` 增加而 `totalSupply` 不变，`virtual_price` 缓慢上升。添加或移除流动性时，`D` 和 `totalSupply` 按比例变化，理论上不会改变 `virtual_price`（忽略取整和费用）。

但 `virtual_price` 有三个容易被误解的地方：

1. **它不是市场价格**。它按池子的名义不变量 `D` 计算，如果池子里的某个资产脱锚，`D` 可能仍按名义值计算，`virtual_price` 不会立刻反映真实损失；
2. **它不包含 admin fee**。手续费中归 admin 的部分通常记在 `admin_balances`，不进入 LP 可分享的 `D`，所以 `virtual_price` 反映的是 LP 的价值；
3. **只能在同口径下比较**。不同池子、不同资产、不同风险下的 `virtual_price` 不能直接比较；metapool 使用 base pool 的 `virtual_price` 作为 rate 时，风险也是叠加的。

例子：存入 1,000 USDC + 1,000 USDT 得到 2,000 LP，`virtual_price = 1.0`。手续费让 `D` 涨到 2,000.10，`virtual_price = 1.00005`，每 1,000 LP 对应的名义价值变成约 1,000.05。如果 USDT 脱锚到 0.90，而池子仍持有大量 USDT，`virtual_price` 可能看起来没怎么跌，但 LP 实际可赎回资产的市场价值已经下降。

**工程含义**：`virtual_price` 适合用来追踪手续费累积、计算 LP 份额内部价值和作为 metapool 的 rate 输入，但不要把它当成 LP 的市场价格或抵押品估值。评估 LP 头寸时，必须结合池子的资产构成和实际市场价格。

### 5. 费用路径与三条主流程：exchange、add、remove

Curve 池的主流程可以分成三条：

```text
exchange(i, j, dx, min_dy)
  ├─ 把 dx 按精度和 rate 换算进 xp
  ├─ 用 get_y 计算新的目标币余额，得到输出 dy
  ├─ 扣除手续费：一部分留池归 LP，一部分记入 admin_balances
  ├─ 更新 balances[i]、balances[j]
  └─ 转出 dy，检查 min_dy，发事件

add_liquidity(amounts, min_mint_amount)
  ├─ 转入各币，更新 balances
  ├─ 根据 D 的变化计算应铸 LP 数量
  ├─ 不平衡存入时扣失衡费
  └─ 铸造 LP，检查 min_mint_amount

remove_liquidity / remove_liquidity_one_coin / remove_liquidity_imbalance
  ├─ 销毁 LP（或按比例/单边计算可取数量）
  ├─ 单边或指定金额取出时扣失衡费
  └─ 转出资产，检查 min_amount
```

手续费的方向和记账在不同版本里有差异：经典 StableSwap 往往从输出中扣手续费，再按 `admin_fee` 比例切出一部分记到 `admin_balances`；StableSwapNG 等新实现可能有不同参数和记账方式。读具体池子时不要只凭记忆，跟着 `exchange` 的每一行看 `fee`、`admin_fee` 在哪里被减掉、加到哪个变量。

以经典实现为例：用户换出 `dy`，手续费按 `dy × fee` 计算，其中 `dy × fee × admin_fee` 记到 `admin_balances`，剩余部分留在池内成为 LP 收益。于是 `balances` 记录的是 LP 的池内余额，`admin_balances` 是 admin 的待提取份额；`D` 基于 LP 的 `balances` 计算，因此 `virtual_price` 不会被 admin fee 推高。admin 通过提款函数提取自己的份额，提取后池子的实际代币余额与账本重新对齐。

**工程含义**：读 Curve 不要只读 `exchange`。把三条主流程放在一起看，才能理解手续费如何进入 LP、admin fee 如何积累、单边流动性为什么有额外成本，以及 `D` / `totalSupply` 如何同步变化。

### 6. 参数面与扩展：admin、ramp_A、metapool 与版本差异

StableSwap 池不是纯数学合约，它还有一组控制参数：

- **`owner` / `admin` / `future_owner`**：谁有权更改费率、提取 admin fee、转移所有权；部分实现还有 `emergency_admin` 等角色；
- **`ramp_A`**：在一段时间内线性调整 `A`，避免参数突然变化带来的风险；通常有 `initial_A`、`future_A` 和时间字段，`stop_ramp_A` 可中止；
- **费率变更**：很多实现要求先提交新费率，经过延迟后再应用（`commit_new_fee` / `apply_new_fee` 一类机制，具体因版本而异）；
- **metapool**：把一个 base pool 的 LP token 作为资产，通过 `rates` 乘以 base pool 的 `virtual_price` 来折算价值；风险会从 base pool 传导到 metapool；
- **版本差异**：StableSwap、StableSwapNG、CryptoSwap 在数学、接口、费率、精度和权限上都有差别，不能混用一套源码结论。

为什么这些控制面和数学面同样重要？因为 `A` 和费率直接决定 LP 收益与脱锚风险；如果管理员可以瞬间改参数，或者 `ramp_A` 被用来在短时间内把 `A` 拉到很高，LP 的风险就会在不知情的情况下变化。metapool 则让风险以「嵌套」的方式传播：base pool 脱锚 → base pool `virtual_price` 名义值不变但实际价值下降 → metapool 的 LP 也被动暴露。

**工程含义**：读一个 Curve 池时，除了 `balances`、`amp`、`fee`，还要看 `owner`、`admin`、`future_A` / 时间字段、metapool 的 base pool 和 rate 来源。把「数学参数」和「治理控制」放在同一张表里，才是完整的阅读笔记。

## 工程判断

### 读 Curve 池先问五句

1. **这是什么类型的池？** plain、metapool、StableSwapNG 还是 CryptoSwap？资产相关性假设是什么？
2. **池子失衡了吗？** 当前 `balances` / `xp` 与目标配比偏离多少，`D` 和 `virtual_price` 说明什么？
3. **放大系数是多少、是否在 ramp？** 高 `A` 在正常时和脱锚时分别带来什么结果？
4. **手续费怎么扣、归谁？** 交易费、admin fee、失衡费分别记在哪些变量里？
5. **参数和 rate 由谁控制？** owner / admin 能改什么，metapool 的 base pool 会怎样传导风险？

### 现象与排查对照

| 现象 | 优先检查 |
|---|---|
| 报价滑点比预期大 | 当前失衡程度、`A` 值、池子版本、费率 |
| 相同交易在不同池子结果差异大 | 池子类型、`rates` / metapool、失衡费 |
| `virtual_price` 不涨或看起来异常 | `D`、`totalSupply`、手续费留存、admin fee 记账 |
| LP 实际价值与 `virtual_price` 不一致 | 资产脱锚、池子资产构成、名义不变量口径 |
| 单边存取成本高 | 失衡费 + 交易费，检查 `add_liquidity` / `remove_liquidity_one_coin` |
| 参数突然变化 | `ramp_A` 状态、fee 变更延迟、owner / admin 权限 |

### 三个常见误区

- **把 StableSwap 当普通 `x × y = k`**：Curve 的曲线在平衡附近接近恒定和，滑点和价格行为完全不同；
- **把 `virtual_price` 当市场价格**：它是内部名义不变量口径，脱锚时可能失真；
- **忽略高 `A` 在脱锚时的 LP 风险**：高 `A` 提升正常时期体验，也放大假设破裂时的损失。

### 本节小结

阅读 Curve 的关键，不是先把所有公式背下来，而是先理解它针对的是「本应接近的资产」，并围绕这个假设组织了不变量曲线、放大系数、失衡定价、virtual price 和费用路径。抓住这条主线，再结合具体池子版本的实现去看管理面和 metapool 扩展，Curve 就不会只剩下数学焦虑。
