# 借贷状态、风险参数与清算主线

> **时效注记（2026-12）**：Aave V4 已在 2026 年上线并扩展到多条链（2026-12 公开报道显示 TVL 约 19 亿美元、覆盖五条链），并支持代币化股票等新抵押品。本章仍以 V3 的 Reserve / 债务 / 健康因子主线作为教学入口；理解 V3 之后再对照 V4 会更轻松。详见 [2026 版时效注记](/appendix/version-notes)。


## 先理解什么

如果你做过借贷协议的前端，界面上大概有这些数字：Supply APY、Borrow APY、Health Factor、Available to Borrow、Liquidation Price、你的存款余额和借款余额。用户点「Supply」「Borrow」「Repay」「Withdraw」，你调用对应函数，然后刷新数据。

这套经验很容易让你把借贷协议理解成「一个会算利息的余额表」：存进去记一笔，借出去记一笔，后台按时间更新利息。链上没有后台。真实情况是：

- 你的存款余额不是普通的 `balanceOf`，而是一个**缩放余额 × 流动性索引**算出来的数；利息增长体现为索引变大，不是有人定时给你加钱；
- 你的债务也不是一个静态数字，而是**缩放债务 × 借款索引**；债务代币不可转让，只能由 Pool 铸造和销毁；
- 健康因子不是你账户上的一个字段，而是把多个抵押品、多个债务、预言机价格和风险参数合在一起算出来的派生值；
- 健康因子低于 1 之后，协议**不会自动卖你的抵押品**，而是开放一个由外部清算者竞争的机会；
- 价格不是协议自己知道的，而是从预言机读来的；价格更新或预言机过期，会让前面所有数字跟着变。

所以这一章的最小研究对象不是某个函数，而是 **Reserve（一个资产的账本 + 配置）和用户账户（多个 Reserve 上的抵押与债务）**。读 Aave 时，先看 `getReserveData` 和 `getUserAccountData` 能给你什么，再顺着 `supply` / `borrow` / `repay` / `withdraw` / `liquidationCall` 追踪状态变化。

### 先把几个词钉牢

**储备（Reserve）**：Aave 为每个资产维护的一整套账户，包括 aToken 地址、债务代币地址、流动性索引、借款索引、利率策略、风险配置（LTV、清算阈值、清算奖励、储备因子、借贷上限等），而不只是「池子里有多少币」。它存在是因为同一个资产要同时记录存款人的债权、借款人的债务、利率和风险参数。工程后果是：读 Aave 先看 `ReserveData` / `ReserveConfiguration`，再看用户余额；界面上的 Supply / Borrow 数字都能从 reserve 和用户缩放余额推出来。

**债务代币（Debt Token）**：代表债务头寸的不可转让代币，常见的是 `VariableDebtToken`，早期版本或特定场景还有 `StableDebtToken`。它让债务和存款一样能用代币账本表达，参与利息累计、清算和事件追踪。工程后果是：债务不是存在某个 `userDebt[user]` 里的静态数字，而是 `scaledBalance × variableBorrowIndex`；`balanceOf` 会随时间增长，读源码时必须区分 `scaledBalanceOf` 和当前债务。

**流动性索引（Liquidity Index）**：一个初始为 `1e27`（RAY）的累计乘数，按时间累计存款利息；aToken 余额 = 缩放余额 × liquidityIndex，借款侧对应 `variableBorrowIndex`。它让每个存款人的利息按时间自动增长，避免给所有用户逐个记账。工程后果是：读余额要区分 `balanceOf` 与 `scaledBalanceOf`；索引只在 reserve 被触碰时更新，计算利息必须考虑时间差；精度和取整都围绕 RAY 展开。

**清算路径（Liquidation Path）**：从健康因子跌破 1 开始，第三方调用 `liquidationCall`，替借款人偿还部分债务并按清算奖励拿到抵押物的完整流程。协议不能靠借款人自觉还款，必须有外部激励在风险出现时把仓位拉回安全区。工程后果是：读 Aave 要追「HF < 1 → liquidationCall → 债务和抵押变化 → 奖励与坏账」；清算不是自动执行的交易，而是一个开放给所有人的盈利机会。

### 先建立一个最小模型

```text
用户 / 清算者 / 预言机
        │
        ▼
┌──────────────────── Pool / PoolConfigurator ────────────────────┐
│  Reserve(asset)                                                 │
│   ├─ aToken：供给凭证，余额 = scaledBalance × liquidityIndex      │
│   ├─ variableDebtToken：债务凭证，余额 = scaledBalance × borrowIndex │
│   ├─ 利率策略：利用率 → liquidityRate / variableBorrowRate        │
│   └─ 风险配置：LTV / liquidation threshold / bonus / caps        │
│                                                                 │
│  用户账户：Σ(抵押价值 × 清算阈值) ÷ Σ(债务价值) = Health Factor   │
└─────────────────────────────────────────────────────────────────┘
        ▲                                     │
        │ Oracle 价格（Base Currency）          │ Health Factor < 1
        │                                     ▼
   价格输入 / 喂价更新                 liquidationCall（外部清算者）
```

读这张图抓住三件事：第一，每个资产是一个独立的 Reserve，存款和债务各有自己的索引和代币；第二，风险读数不是某一个 Reserve 的数字，而是用户所有仓位的汇总；第三，预言机和清算者都是系统外部的参与者，但它们的输入直接改变系统状态。

### 一个具体的例子

先设定一个简化场景（数值仅用于演示，不代表某个资产的实际参数）：

- Alice 存入 10 ETH，ETH 价格 $2,000；
- 该资产的 LTV 是 80%，清算阈值是 85%，清算奖励是 5%；
- 她的最大借款能力是 `10 × 2,000 × 80% = 16,000 USDC`；
- 她借出 12,000 USDC。

此时健康因子：

```text
HF = 10 × 2,000 × 85% ÷ 12,000
   = 17,000 ÷ 12,000
   ≈ 1.4167
```

价格跌到 $1,400 时：

```text
抵押价值 = 10 × 1,400 = 14,000
风险调整后抵押 = 14,000 × 85% = 11,900
HF = 11,900 ÷ 12,000 ≈ 0.9917 < 1
```

这时清算条件成立。一个清算者调用（V3 写法）：

```solidity
liquidationCall(
    collateralAsset = WETH,
    debtAsset = USDC,
    user = Alice,
    debtToCover = 6,000e6,   // 具体数量受 close factor 限制
    receiveAToken = false
)
```

假设这笔交易处于常规清算区间，close factor 是 50%，清算者最多替她还 6,000 USDC。她支付 6,000 USDC，按 5% 奖励拿到约价值 6,300 美元的 ETH（约 4.5 ETH，按 $1,400 计）。

清算后的仓位：

```text
剩余债务 = 12,000 - 6,000 = 6,000 USDC
剩余抵押 = 10 - 4.5 = 5.5 ETH，价值 5.5 × 1,400 = 7,700
HF = 7,700 × 85% ÷ 6,000 ≈ 1.09
```

仓位被拉回安全线以上。注意这里没有「协议自动扣款」：是清算者为了赚取奖励主动出手，才让仓位恢复。如果价格跌得太快、没人及时清算，或者抵押品流动性不足，就可能出现抵押不足以覆盖债务的坏账。

另外看一眼索引记账：如果存款时 `liquidityIndex = 1.00e27`，存 1,000 USDC 对应缩放余额 `1000 / 1.00 = 1,000`；一段时间后索引涨到 `1.05e27`，`balanceOf` 就变成 `1,000 × 1.05 = 1,050`，不需要任何人给这个用户单独记一笔。借款侧的 `variableBorrowIndex` 同理。

## 为什么重要

### 前端数字和链上状态终于能对上

很多借贷前端的困惑是：「界面显示的可借额度、健康因子、可清算价格，到底是谁算的？」读完 Aave 你会发现，它们大多是**视图函数根据链上状态算出来的**：

- Supply / Borrow APY 来自 reserve 当前的 `liquidityRate` / `variableBorrowRate`；
- Health Factor、可用借款额度来自 `getUserAccountData` 或等价的聚合逻辑；
- 清算价格是令 HF = 1 反推出来的价格；
- 用户存款和债务余额要结合 aToken / debtToken 的 `balanceOf` 与索引理解。

这能直接帮助你解释「为什么刚存进去 APY 就变了」「为什么借款额度比余额少」「为什么还款金额比借的时候多」这类问题。

### 排障时，你知道是哪一层检查拒绝了交易

Aave 的 revert 很多来自风险检查，而不是余额不足：储备未激活、被冻结、借款未开启、超过 LTV、超过借贷上限、超过隔离模式债务上限、健康因子低于阈值、价格预言机异常。Aave V3 还大量使用自定义错误。读源码时把每个入口的检查顺序列出来，比记错误码本身更有用。

### 安全审查时，你抓的是状态、参数和外部输入的组合

借贷协议的风险不只在转账逻辑里，还在：

- **索引和取整**：缩放余额、利息累计、储备因子和 treasury 分成，任何精度处理错误都可能被套利；
- **预言机**：价格来源、过期、异常值、fallback oracle，决定所有派生数字是否可信；
- **风险参数**：LTV、清算阈值、清算奖励、close factor、借贷上限、eMode、隔离模式，参数本身就是风险面；
- **清算与坏账**：清算激励是否足够、清算是否及时、抵押不足时坏账归谁；
- **治理与配置权**：`PoolConfigurator` 能改的参数，往往能在一夜之间改变风险画像。

### 读源码时，你有了清晰的入口顺序

不要从利率曲线或数学库开始读 Aave。先读 Pool 对外接口和 `getReserveData` / `getUserAccountData` 这张「地图」，再读 Reserve 状态和索引，最后才读 `ValidationLogic`、`BorrowLogic`、`LiquidationLogic` 和利率策略。

## 核心机制

### 1. Reserve 是一套账户和配置，而不是一个余额

Aave 把同一资产的所有信息聚在一个 Reserve 里。以 V3 为例，`getReserveData(asset)` 会给出：

- aToken、variableDebtToken（以及旧版本里的 stableDebtToken）地址；
- `liquidityIndex`、`variableBorrowIndex`；
- 当前流动性利率、可变借款利率、最后更新时间；
- 利率策略地址；
- `configuration`（LTV、清算阈值、清算奖励、储备因子、是否激活/冻结、借贷是否开启、caps、eMode 类别、隔离模式等）；
- `accruedToTreasury`、`unbacked` 等辅助状态。

因此「池子里有多少可用流动性」不能只看 `balanceOf(aToken)` 的表面值，还要结合 reserve 的未偿还债务、未提取的 treasury 份额和版本差异。V3 里可用流动性一般对应 aToken 合约持有的底层资产余额；总存款则要结合 aToken 的总量（或缩放总量）与索引来理解。

为什么要把配置和状态放在一起？因为借款、取款、清算都要同时读它们：没有 LTV 就不知道能借多少，没有清算阈值就不知道 HF，没有 caps 就不知道池子还能不能扩张。把这些放在 Reserve 里，所有入口都能用同一套数据做检查。

**工程含义**：读 Aave 的第一步是学会看 `ReserveData` 和 `ReserveConfiguration`。当你在前端或排障时看到某个资产「不能用」「借不了」「额度不对」，先检查这个资产的配置位和 caps，而不是先怀疑利率公式。

### 2. 供给与借款是两张索引账本：aToken 与 Debt Token

Aave 把存款和债务都做成代币，但两者记账方式不同：

```text
存款（aToken）：
  存入 amount 时：scaledBalance += amount / liquidityIndex
  当前余额：balanceOf = scaledBalance × liquidityIndex

借款（variableDebtToken）：
  借出 amount 时：scaledBalance += amount / variableBorrowIndex
  当前债务：balanceOf = scaledBalance × variableBorrowIndex
```

aToken 可以转让，转让时转移的是缩放余额，所以不会破坏利息累计；债务代币不可转让，只能由 Pool 在借款、还款、清算时铸造或销毁。两者都继承自 Aave 的缩放余额代币基类，区别在于所用的索引和权限。

为什么用缩放余额？因为如果利息按时间逐笔加到每个用户头上，gas 会随用户数爆炸。用索引之后，全局只维护一个 `liquidityIndex` 和一个 `variableBorrowIndex`，每次 reserve 被触碰时更新索引，用户余额随索引自动变化。

举例：Alice 在 `liquidityIndex = 1.00e27` 时存入 1,000 USDC，缩放余额是 1,000；索引涨到 `1.05e27` 时，她的 `balanceOf` 是 1,050 USDC，`scaledBalanceOf` 仍是 1,000。Bob 在 `variableBorrowIndex = 1.00e27` 时借 500 USDC，缩放债务是 500；索引涨到 `1.08e27` 时，他的债务是 540 USDC。

**工程含义**：读余额时永远先确认你读的是 `balanceOf` 还是 `scaledBalanceOf`。前者是随时间变化的当前值，后者是索引无关的记账值。在事件、初始化和历史数据重建中，两者不能混用。

### 3. 利息和利率从哪里来：利用率、利率策略与 Reserve Factor

借款人支付的利息是存款人收益和协议收入的来源。Aave 用**资金利用率**把借贷需求和供给联系起来：

```text
利用率 U = 总债务 ÷ (可用流动性 + 总债务)
```

`interestRateStrategy`（V3 的 `DefaultReserveInterestRateStrategy` 或 V2 的策略）根据 U 算出两个利率：`variableBorrowRate` 和 `liquidityRate`。通常 U 越高，借款利率越高，用来鼓励还款和吸引存款；流动性利率大致等于借款利率乘以利用率，再扣除储备因子（`reserveFactor`）那部分归协议 treasury 的收入。具体曲线参数来自每个 reserve 的利率策略配置。

索引按时间更新。Aave 每次对 reserve 执行操作（supply、borrow、repay、withdraw、liquidate 等）时，会先根据上次更新时间把索引推进到当前时间：V3 的 `ReserveLogic` 中，流动性索引通常按线性利息累计，可变借款索引按复利累计（具体看 `MathUtils.calculateLinearInterest` / `calculateCompoundedInterest` 的实现），同时更新 `lastUpdateTimestamp` 和待提取的 treasury 份额。

举例：某资产利用率 80%，当前借款利率 10%，储备因子 10%，流动性利率约等于 `10% × 80% × (1 - 10%) = 7.2%`（具体数值以利率策略为准）。当借款需求增加、可用流动性下降时，利用率上升，借款利率被推高；这不是协议在「调价」，而是利率公式在响应状态。

**工程含义**：APY 是当前状态的读数，不是锁定的承诺。理解索引更新时机后，你就能解释为什么直接读某些变量会看到「没更新」的旧值，也能判断 reserve 被频繁操作时利息如何被计入。

### 4. 健康因子：把多个抵押品和债务折成一个风险读数

Aave 的借款能力与清算边界用的是两个不同的参数：

- **LTV（Loan-to-Value）**：决定「最多能借多少」。可用借款额度大致是 `Σ(抵押价值 × LTV) − 总债务`；
- **清算阈值（Liquidation Threshold）**：决定「什么时候会被清算」。健康因子是 `Σ(抵押价值 × 清算阈值) ÷ 总债务`。

LTV 一般低于清算阈值，中间的差额就是安全缓冲。如果两者相等，你刚借到上限就立刻处于可清算边缘。

`getUserAccountData(user)` 把用户跨所有 reserve 的仓位汇总成六个值：`totalCollateralBase`、`totalDebtBase`、`availableBorrowsBase`、`currentLiquidationThreshold`、`ltv`、`healthFactor`。其中 base 是统一计价单位，Aave V3 主网通常以 USD 为 base 货币，价格和金额按 8 位小数表示；`healthFactor` 以 1e18 为 1。V3 的 eMode 会为相关资产类别提高 LTV 和清算阈值；隔离模式（isolation mode）则限制某个隔离抵押品只能借特定资产，并受债务上限约束。

回到前面的例子：10 ETH × $2,000，LTV 80% 给出 16,000 的借款能力，清算阈值 85% 给出 17,000 的风险调整抵押。借 12,000 时 HF 是 1.4167；借满 16,000 时 HF 是 `17,000 / 16,000 = 1.0625`，虽然还没被清算，但已经离边界很近。

**工程含义**：不要把「可借额度」和「安全」混为一谈。LTV 是借款上限，HF 是清算边界；做风控或 UI 提示时，应该同时展示这两个量，并说明价格变化会如何同时影响它们。

### 5. 清算路径：HF < 1 之后，谁来接手风险

当健康因子跌破 1，任何地址都可以调用 `liquidationCall`（V2 和 V3 的参数基本一致，部分规则不同）：

```solidity
liquidationCall(
    address collateralAsset,
    address debtAsset,
    address user,
    uint256 debtToCover,
    bool receiveAToken
)
```

清算的核心规则：

- **只允许在 HF < 1 时执行**；
- **close factor 限制一次能还多少**：V3 中常规情况最多偿还债务的 50%，当 HF 低于 0.95 时允许 100%（常量可在 `LiquidationLogic` 里看到；V2 规则不同）；
- **清算奖励**：清算者替借款人还债，按配置的 liquidation bonus 拿到折价抵押物；`receiveAToken = true` 时收到 aToken，否则收到底层资产；
- **部分清算**：一次清算通常不会把整个仓位全部关掉，而是把 HF 拉回安全区以上，避免对借款人过度惩罚，也降低单次清算对市场的冲击；
- **坏账**：如果价格急跌、抵押品流动性不足或清算不及时，抵押物可能不足以覆盖债务。不同版本处理坏账的方式不同（储备、treasury、治理或专门的 deficit 机制），读具体版本时需要单独确认。

继续前面的例子：HF 为 0.9917 时，清算者最多还 6,000 USDC，按 5% 奖励拿到价值 6,300 美元的 ETH。清算后 Alice 的 HF 回到 1.09，风险暂时解除。如果 ETH 直接跌到 $900，10 ETH 只值 9,000 美元，而债务是 12,000 美元，这时无论怎么清算都无法全额覆盖，系统就要面对坏账。

**工程含义**：清算路径是价格输入、风险参数和外部参与者交汇的地方，也是借贷协议最值得精读的部分。读源码时按「触发条件 → close factor → 奖励计算 → 代币转移 → 事件 → 坏账处理」列一张清单，几乎不会漏掉关键状态变化。

### 6. 阅读顺序：从 Pool 到 Reserve，再到验证、配置与预言机

Aave V3 的模块可以这样分：

```text
Pool                 用户入口：supply / withdraw / borrow / repay /
                     liquidationCall / flashLoan / setUserUseReserveAsCollateral
PoolConfigurator     管理入口：改 LTV、阈值、奖励、caps、启停资产
ReserveLogic         储备状态推进：索引、利率、treasury 份额
ValidationLogic      风险检查：HF、LTV、caps、隔离/eMode、资产状态
BorrowLogic / SupplyLogic / LiquidationLogic  各自的主流程
AToken / VariableDebtToken                   缩放余额的载体
InterestRateStrategy 利用率 → 利率曲线
AaveOracle           base currency 价格与 fallback
AaveProtocolDataProvider  视图辅助：把状态拼成可读数据
```

推荐阅读顺序：

1. 先看文档和产品界面，确认用户看到的数字对应哪些概念；
2. 看 `Pool` 接口和 `getReserveData` / `getUserAccountData`，把「地图」读出来；
3. 读 Reserve 配置和索引，理解存款与债务如何随时间变化；
4. 跟 `supply`、`borrow`、`repay`、`withdraw` 四条主流程，记录每条流程改了哪些状态、做了哪些检查；
5. 重点读清算路径和验证逻辑；
6. 最后读利率策略、预言机和配置管理。

Aave V2 的对应物是 `LendingPool`、`LendingPoolCore`、`LendingPoolConfigurator`、`aToken` / debt token 和 `LendingPoolAddressesProvider`，模块名不同但主线相似。读之前先确认版本，不要拿 V3 的函数名硬套 V2。

**工程含义**：不要从数学公式开始读 Aave。先建立「用户账户 + Reserve」这张地图，再用视图函数验证自己的理解；真正要审计或排障时，再进入 `ValidationLogic`、`LiquidationLogic` 和利率策略。

## 工程判断

### 读任何借贷协议先问五句

1. **资产侧的账和债务侧的账分别存在哪？** 是 aToken / debtToken，还是别的记账结构？
2. **利息是写进用户余额，还是通过索引乘出来？** 上次更新时间在哪，索引怎么更新？
3. **借款能力和清算边界分别用哪个参数？** LTV 和 liquidation threshold 不要混。
4. **价格从哪里来，谁有权更新，过期或异常时怎么办？**
5. **HF < 1 后谁有动力清算？** close factor、奖励、坏账由什么约束？

### 界面数字与链上来源对照

| 界面上的数字 | 链上来源 / 计算方式 |
|---|---|
| Supply APY | reserve 的 `liquidityRate`，来自利率策略和利用率 |
| Borrow APY | reserve 的 `variableBorrowRate` |
| Health Factor | `getUserAccountData` 或按抵押阈值 / 债务聚合计算 |
| 可用借款额度 | LTV、可用流动性、caps、隔离模式与 eMode 共同约束 |
| 清算价格 | 令 HF = 1 反推的资产价格 |
| 存款余额 | aToken 的 `balanceOf`（缩放余额 × liquidityIndex） |
| 债务余额 | debtToken 的 `balanceOf`（缩放余额 × variableBorrowIndex） |
| 清算奖励 | reserve 配置的 liquidation bonus，按抵押物计算 |

### 三个常见误区

- **把健康因子当 LTV**：LTV 决定能借多少，清算阈值决定何时被清算，两者之间存在安全缓冲；
- **以为利息按用户逐笔记账**：Aave 靠索引自动累计，不需要循环更新每个用户；
- **以为 HF < 1 会自动清算**：协议只是开放清算条件，需要外部清算者主动调用，且可能因价格、流动性或延迟产生坏账。

### 本节小结

Aave 的源码看起来模块很多，但主线很清楚：每个资产是一个带配置和索引的 Reserve，用户存款与债务分别挂在 aToken 和 debtToken 上，健康因子把多个仓位汇总成一个风险读数，清算路径则由外部清算者接手风险。抓住这条「状态 → 风险 → 清算」主线，再复杂的借贷协议也只是同一套结构的变体。
