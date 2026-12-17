# 2026 版时效注记：协议、工具链与阅读路线

## 先说结论

这本书里的**心智模型**（状态、EVM 资源模型、Gas 账单、安全边界、协议阅读方法）不会因为一次升级而过期；但**具体参数、升级名称、EIP 编号、工具链版本和生态项目**会持续变化。

本页记录的是**截至 2026-12-17** 核对到的以太坊主线状态，告诉你：

- 书里哪些内容已经对齐了 2024–2026 的升级；
- 哪些内容是在 2026 年底刚刚发生、书里正文还没展开的；
- 哪些数字和事实你需要在上手前再查一次官方来源。

> 阅读建议：正文放心读，遇到「gas 数字、blob 数量、合约大小上限、Solidity 版本、协议版本」这类参数时，把本页当作对照表。

## 协议升级时间线（截至 2026-12-17）

| 时间 | 升级 | 关键内容 | 和本书的关系 |
|---|---|---|---|
| 2024-03 | Dencun（Cancun / Deneb） | EIP-4844 blob 交易；EIP-1153 瞬态存储；EIP-6780 改写 `SELFDESTRUCT` 语义 | 卷四第 7、8 章与卷七第 4 章已按新语义书写 |
| 2025-05 | Pectra（Prague / Electra） | EIP-7702 让 EOA 可委托代码；EIP-7691 把 blob 目标/上限提到 6/9 | 卷四第 8 章已讲 EIP-7702；卷七第 4 章已区分 blob gas 市场 |
| 2025-12-03 | Fusaka（Fulu + Osaka） | EIP-7594 PeerDAS 上线；EIP-7892 引入 BPO（Blob Parameter Only）机制；EIP-7825 交易 gas 上限；EIP-7823 / EIP-7883 调整 ModExp；EIP-7918 给 blob base fee 设下限；EIP-7934 限制区块 RLP 大小；EIP-7939 新增 `CLZ` opcode；EIP-7951 新增 secp256r1 预编译；EIP-7935 把默认区块 gas limit 提高到 60M；EIP-7642 `eth/69`；EIP-7910 `eth_config` | 卷七第 4、6、7 章与卷四第 7 章已在正文里加注 |
| 2025-12-09 | BPO1（EIP-8134） | 只调整 blob 费用/数量参数，不需要完整硬分叉 | 卷七第 4、7 章已加注 |
| 2026-01-07 | BPO2（EIP-8135） | 继续上调 blob 参数；2026-01 的公开报道显示单块 blob 上限已升至 21 | 卷七第 4、6、7 章已加注 |
| 2026-10-06 | Glamsterdam → Sepolia 测试网 | 首个公共测试网激活 | 见下方「Glamsterdam」小节 |
| 2026-12-15 | Glamsterdam → Hoodi 测试网 | 最后一个测试网激活；主网目标 2027-01-26（截至 2026-12-17 尚未上主网） | 卷七第 4、5、8 章与卷四第 6 章已加注 |

### Fusaka 之后：默认版本与 blob 经济

- 目前 Solidity 编译器的**默认 EVM 版本是 Osaka**（Fusaka 的执行层部分），`amsterdam` 仍属实验性版本。
- blob 参数不再是「一次硬分叉定死」：Fusaka 引入了 **BPO 机制（EIP-7892）**，可以只通过 BPO 分叉单独调整 blob 的 target / max。BPO1（2025-12-09）与 BPO2（2026-01-07）已经把 blob 容量连续抬高。
- **EIP-7918** 让 blob base fee 不再能无限跌到 1 wei，而是被执行成本托底——Rollup 的数据发布成本模型因此比 EIP-4844 刚上线时更稳定。

### Glamsterdam（测试网已激活，主网目标 2027-01-26）

按 `ethereum/execution-specs` 中 Amsterdam fork 的定义，Glamsterdam 的执行层改动包括：

- **EIP-7928**：Block-Level Access Lists（BAL），让区块级并行读取、并行校验、并行计算状态根成为可能；
- **EIP-7708**：ETH 转账也发出 log（此前只有 ERC-20 有 `Transfer` 日志）；
- **EIP-7778**：区块 gas 记账不再把 refund 算进区块上限；
- **EIP-2780 / EIP-7976 / EIP-7981 / EIP-8037 / EIP-8038**：一轮 gas 计价的重新定价（内在交易 gas、calldata、访问列表、状态创建、状态访问）；
- **EIP-7954**：合约运行时代码上限从 EIP-170 的 24 KiB 提高到 **64 KiB**，initcode 上限从 EIP-3860 的 48 KiB 提高到 **128 KiB**；
- **EIP-7997**：确定性的 CREATE2 工厂合约；**EIP-8024**：栈访问指令；**EIP-7843**：`SLOTNUM`；**EIP-8246**：移除 `SELFDESTRUCT` 的余额销毁；**EIP-8282**：builder execution requests。

共识层对应的是 **ePBS（Enshrined Proposer-Builder Separation，EIP-7732）**：把「谁选区块」「谁构建区块」写进协议，引入协议内的 builder 和 Payload Timeliness Committee（PTC），不再完全依赖链外的 relay 信任链。

> 重要提醒：**Glamsterdam 目前只在测试网激活，主网尚未生效。** 在 2027-01-26 主网激活之前，读本书正文时仍以当前主网规则（Osaka）为准；加注只是告诉你「下一班车要改什么」。

### Hegotá（Glamsterdam 之后的下一升级）

2026 年底，以太坊基金会与核心开发者把 **Hegotá** 的范围大幅收缩，优先级转向**后量子安全（post-quantum）共识**：包括后量子签名、共识层迁移与相关 devnet 实验；一些非关键 EIP（例如原本讨论的 EIP-8363 奖励销毁）被移出。EF 的目标是让以太坊的共识层逐步演进到抗量子，公开讨论里提到的长期目标延伸至 2029 年。

对开发者的含义：**近期不需要重写合约，但钱包、签名方案、账户抽象和后量子迁移会是接下来几年需要持续关注的方向。**

## Solidity 与工具链

### Solidity 0.9.0（2026-12-08 发布）

0.9.0 是自 0.8.0（2020）以来第一个 breaking release，但它刻意做得比较小：

- **移除**：ABI coder v1、`abicoder v1` / 实验性的 `ABIEncoderV2` pragma、`virtual` modifier、内部函数指针比较、`constantinople` 之前的 EVM 版本、SMTChecker 的 BMC 引擎等；
- **没有**把 IR pipeline 设为默认——这件事被推迟到后续版本；
- 0.8 系列止于 **0.8.39**（2026-11-19），此后只会有 0.9.x 的 bugfix；下一个 breaking release 计划为 0.10.0（届时 `transient`、`layout`、`at` 等标识符的警告将变成错误）。

**对本书代码的影响**：书中的 Solidity 示例以 `^0.8.x` 语法为主，全部仍适用于 0.9.0 的基本写法；但如果你把示例贴进新项目，需要按 0.9.0 的 breaking changes 调整 `pragma` 与已移除特性。新项目请以 `docs.soliditylang.org` 的当前版本为准。

### 瞬态存储（Transient Storage，EIP-1153）

Cancun 之后，EVM 有了 `TLOAD` / `TSTORE` 与瞬态存储：数据只在**一笔交易**内存在，交易结束自动清除，不需要写入永久 storage。Solidity **0.8.28**（2024-10-09）开始完整支持值类型的瞬态状态变量（`transient` 关键字）。

它适合「同一笔交易内跨调用共享、交易结束即作废」的场景，例如重入锁、临时记账；但它**不是** storage 的替代品。卷五第 1 章、卷六第 1 章加注了它和重入防护的关系。

### Foundry / 编译器版本

- `solc_version` 仍是可复现构建的一部分：升级 0.9.x 或切换到 `--evm-version amsterdam` 前，先确认 Foundry、forge-std、OpenZeppelin 等依赖对版本的兼容性。
- Solidity 0.8.39 起，使用 `--evm-version amsterdam` 会按 EIP-7954 提示 64 KiB 代码上限；默认仍按 Osaka 的旧上限提示。

## 2026 年需要知道的两个生态变化

### EIP-7702 与智能账户

EIP-7702 自 Pectra（2025-05）上线后，2026 年出现了更广泛的智能账户与委托钱包实践；同时，2026 年也出现了多起与 7702 委托相关的钱包盗币/钓鱼事件（公开报道中有 wallet drainer 与委托滥用案例）。技术结论没有变：

- 不要用 `code.length == 0` 区分 EOA 与合约（卷四第 8 章已经讲过）；
- 钱包和 dApp 要校验委托目标、链 ID 与用户意图；
- 对用户签名的内容，永远按「这份签名可能授权了什么」来审查。

### DeFi 协议版本

- **Uniswap V4** 自 2025 年初上线，核心变化是 singleton `PoolManager` + hooks + flash accounting；2026 年又出现了 permissioned pools、aggregator hooks、跨多链的费用调整等演进。本书卷九仍以 **V2 / V3** 为教学主线——这是理解 AMM 的最短路径；读完 V3 后再读 V4 的 hooks 与 singleton 状态设计。
- **Aave V4** 在 2026 年上线并扩展到多条链（2026-12 公开报道显示 TVL 约 19 亿美元、覆盖五条链），并在 Base 等链上引入代币化股票作为抵押等新市场。卷九第 4 章仍以 Aave V3 的 Reserve / 债务 / 健康因子主线为教学入口；理解 V3 之后再看 V4 的模块化结构会更轻松。
- **MakerDAO → Sky**：2024 年起品牌与代币（USDS、SKY）演进，但多抵押 Dai 的核心账本（`Vat`、`Jug`、`Spotter`、`Dog`、`Vow` 等）仍是理解这套系统的入口（卷九第 7 章已提醒）。

## 阅读本书时如何对待「数字」

| 内容类型 | 稳定性 | 建议 |
|---|---|---|
| 状态 / 执行 / 调用上下文 / 安全边界等模型 | 高 | 放心按书读，几年内都不会过时 |
| Gas 计价的具体数字、区块 gas limit | 中 | 记量级，不背精确值；升级会调整 |
| Blob 数量、base fee 公式参数、EIP 编号 | 中低 | 查 EIP 与 `execution-specs` 当前版本 |
| Solidity / Foundry / 协议版本与 API | 低 | 上手前查官方文档与 release notes |
| 生态叙事、项目排名、TVL | 很低 | 只当背景，不作为判断依据 |

## 权威来源（2026-12-17 核对）

- EIPs 仓库：[ethereum/EIPs](https://github.com/ethereum/EIPs)（EIP-7594、EIP-7732、EIP-7892、EIP-7918、EIP-7928、EIP-7954、EIP-7708 等）
- 执行层规范与各 fork 定义：[ethereum/execution-specs](https://github.com/ethereum/execution-specs)（`src/ethereum/forks/osaka`、`bpo1`～`bpo5`、`amsterdam`）
- 共识层规范：[ethereum/consensus-specs](https://github.com/ethereum/consensus-specs)
- 升级公告与路线图：[ethereum.org](https://ethereum.org/)（Fusaka Mainnet Announcement、Protocol Priorities Update 2026）
- Solidity 发布说明：[soliditylang.org/blog](https://soliditylang.org/blog/)（0.8.28、0.8.39、0.9.0）
- Uniswap 官方博客：[uniswap.org/blog](https://uniswap.org/blog)（V4、hooks、permissioned pools）
