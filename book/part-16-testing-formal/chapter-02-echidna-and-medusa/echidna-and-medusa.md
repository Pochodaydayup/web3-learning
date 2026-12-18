# 第 2 章 属性测试：Echidna 与 Medusa

## 先理解什么

写前端时，如果你用过 fast-check 或 Hypothesis 这类属性测试库，会对这个思路不陌生：与其写 `expect(formatDate("2026-01-01")).toBe("2026-01-01")`，不如写「对任意合法日期，格式化后再解析应回到原日期」。你不列举例子，而是描述一条性质，让工具生成成百上千个输入去撞它。

链上属性测试把这个思路又往前推了一步：不仅要生成随机输入，还要生成**随机的多步调用序列**，让合约状态在一次次交易中演化，并在每一步之后检查性质是否成立。Foundry 在第 1 章已经给了我们这套模型；这一章要认识的是两套更老牌或更偏长跑的独立引擎：Echidna 和 Medusa。

为什么有了 Foundry invariant 还要学它们？因为**独立引擎有不同的变异策略、语料管理方式和并行能力，能发现另一套工具没撞到的路径**；而且把同一组性质写给多个工具检查，本身也是对你「性质写得是否清楚」的一次压力测试。

### 先把几个词钉牢

**属性测试（Property-Based Testing）**：不写具体例子，而是写一条对任意合法输入都应成立的性质，让工具自动生成输入或调用序列寻找反例。它之所以存在，是因为人手工枚举例子会下意识避开自己没想到的边界；工程后果是，你必须把「什么算合法输入」「什么性质必须成立」写清楚，否则工具只会更快地验证一个模糊的愿望。

**属性模式（Property Mode）**：把性质写成一个返回 `bool` 的公开函数，例如 Echidna 的 `echidna_*`、Medusa 的 `property_*`。工具在每个序列步骤之后调用这些函数，返回 `false` 就说明性质被违反。它之所以存在，是因为布尔性质最直观、最容易和业务语言对应；工程后果是，它只能表达「返回真或假」的单条断言，复杂的前后状态对比需要你在函数里自己组织。

**断言模式（Assertion Mode）**：在业务或 harness 代码里直接使用 `assert`，工具在每次调用中发现断言失败就报告反例。它之所以存在，是因为有些性质在动作内部更容易表达，比如「扣款后余额不能为负」「更新账本后总和必须一致」；工程后果是，断言触发的位置更精确，但它要求工具明确开启断言模式，并且不要把输入校验写成 `assert`。

**调用序列（Sequence）**：工具生成的一串交易调用，包含每一步的调用者、函数和参数。它之所以存在，是因为状态机漏洞往往需要「先做 A、再做 B、最后做 C」才能触发；工程后果是，序列长度 `seqLen` 直接决定工具能触达多深的状态，越长越能发现组合问题，也越慢、越难缩小。

**Corpus（语料目录）**：工具保存的一组有代表性的调用序列和覆盖信息，用来在后续运行中继续变异、重放和扩展。它之所以存在，是因为随机生成很难每次从零走到复杂状态，保留「已经走到过的好路径」能让下一次运行从更深处开始；工程后果是，corpus 可以跨次运行复用，但也需要固定工具版本和清理策略，避免旧语料拖慢或污染结果。

**覆盖引导（Coverage-Guided Fuzzing）**：工具根据代码覆盖率反馈选择更有希望产生新路径的序列继续变异。它之所以存在，是因为纯随机在复杂合约上效率很低；工程后果是，它能更深地探索分支和状态组合，但覆盖率高不等于不变量强，仍然需要你写出能证伪的性质。

**缩小（Shrinking）**：找到失败序列后，工具自动删减调用、缩小参数，给出最短或最小的复现路径。它之所以存在，是因为原始失败序列通常很难读；工程后果是，缩小后的序列是写回归测试和定位 bug 的最佳材料。

### 先建立一个最小模型

把属性 fuzzer 的循环画出来：

```text
初始状态（部署 harness，设置初始余额/角色）
        │
        ▼
┌──────────────────────────────────────────────────┐
│ 生成或从 corpus 变异一条调用序列                  │
│   for 每一步（最多 seqLen 次）：                   │
│     选择一个公开动作函数                          │
│     随机生成调用者和参数                          │
│     在 EVM 上执行，记录覆盖与新状态                │
│     执行后检查：                                   │
│       · 属性函数是否返回 false？                   │
│       · 断言模式下的 assert 是否失败？              │
│     若失败：记录序列 → 缩小 → 保存反例              │
│     若发现新覆盖：把序列加入 corpus                 │
└──────────────────────────────────────────────────┘
        │
        ▼
重复到 testLimit／时间上限／发现反例
```

和三套工具对应起来看：

- **Foundry invariant**：在 `forge test` 内跑，性质写成测试合约里的 `invariant_*`，配置在 `foundry.toml`。
- **Echidna**：独立命令行工具，读取 YAML 配置，性质写成 harness 里的 `echidna_*` 或断言。
- **Medusa**：独立命令行工具，面向 Foundry 项目，读取 JSON 配置，性质写成 `property_*` 或断言。

它们共享同一个核心模型：**动作集合 + 初始状态 + 性质 + 序列生成 + 缩小**。学会一个，另外两个只是换配置和换入口。

### 一个具体的例子

我们用一个简化的份额账本作为被测对象。为了避免依赖 ETH 转账和 cheatcode，这个 harness 只处理内部记账，任何合约地址都可以调用它的公开动作；fuzzer 会随机选择调用者，从而自然模拟多个用户。

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {StdUtils} from "forge-std/StdUtils.sol";

contract ShareLedgerFuzz is StdUtils {
    mapping(address => uint256) public balanceOf;
    uint256 public totalShares;
    uint256 public ghostDeposited;
    uint256 public ghostWithdrawn;

    function deposit(uint256 rawAmount) external {
        uint256 amount = bound(rawAmount, 1, 1000 ether);
        balanceOf[msg.sender] += amount;
        totalShares += amount;
        ghostDeposited += amount;
    }

    function withdraw(uint256 rawAmount) external {
        uint256 owned = balanceOf[msg.sender];
        if (owned == 0) return;
        uint256 amount = bound(rawAmount, 1, owned);
        balanceOf[msg.sender] -= amount;
        totalShares -= amount;
        ghostWithdrawn += amount;
    }

    // Echidna 属性模式
    function echidna_accounting() public view returns (bool) {
        return totalShares == ghostDeposited - ghostWithdrawn;
    }

    // Medusa 属性模式
    function property_accounting() public view returns (bool) {
        return totalShares == ghostDeposited - ghostWithdrawn;
    }
}
```

注意：`StdUtils` 只提供 `bound` 等纯工具函数，不像 `Test` 那样带入一堆测试辅助入口；如果你所用版本的 forge-std 不允许 Echidna／Medusa 直接编译它，也可以把 `bound` 换成一个本地 clamp 函数，思路不变。

Echidna 的配置可以放在 `echidna.yaml`：

```yaml
testMode: property
seqLen: 100
testLimit: 50000
corpusDir: "corpus"
coverage: true
```

运行命令形如 `echidna . --contract ShareLedgerFuzz --config echidna.yaml`，具体参数以 `echidna --help` 和官方文档为准。Echidna 会编译项目、找到目标合约，随机调用 `deposit` 和 `withdraw`，并在每一步之后检查 `echidna_accounting()`。如果不变量被打破，它会输出调用序列并尝试缩小。

Medusa 的典型流程是先在项目根目录运行 `medusa init` 生成 `medusa.json`，检查或调整目标合约、序列长度、测试上限、worker 数量和 corpus 目录，再运行 `medusa fuzz`。不同版本的配置字段可能变化，所以这里不展开完整 JSON；重点是它和 Echidna 一样在找「让 `property_accounting()` 返回 `false` 的序列」。

假设 `withdraw` 里漏了 `totalShares -= amount`。只要 fuzzer 先让某个地址存一笔、再取一部分，`totalShares` 就会大于幽灵变量记录的净流入，`echidna_accounting()` 返回 `false`，反例立刻出现。把 `totalShares -= amount` 改成断言模式里的 `assert(totalShares == ghostDeposited - ghostWithdrawn)`，则可以在同一步定位到失败的精确位置。

## 为什么重要

### 独立引擎能提供「第二双眼睛」

同一个性质在 Foundry、Echidna、Medusa 上分别跑，最有价值的地方不是「多跑几遍更保险」，而是它们的生成策略、调用者模型、边界处理和覆盖反馈并不相同。一个工具长期没有撞到的深路径，另一个工具可能因为不同的变异顺序或更长的序列碰到。对高风险协议来说，这种独立性本身就是证据的一部分。

### 它让「性质」从测试代码变成可交接的规格

在 Foundry 里，不变量常常和 `setUp`、handler、测试配置绑在一起；在 Echidna／Medusa 里，harness 的公开动作和布尔属性更接近一份独立的「可执行规格」：

```text
动作：deposit、withdraw、transfer
状态：balanceOf、totalShares
性质：totalShares == ghostDeposited - ghostWithdrawn
```

审计人员、前端和协议设计者都能读懂这份东西。它不依赖某个测试框架的细节，而是直接描述系统允许做什么、必须保持什么。写不出这样的属性，通常说明协议的会计关系还没有被想清楚。

### Corpus 让长跑变成资产，而不是一次性抽奖

纯随机 fuzzer 每次从零开始，效率会很低。带覆盖引导和 corpus 的工具会把「已经走到过的有趣状态」保存下来，下次运行继续变异。对团队来说，这意味着夜间的长时间 fuzzing 可以逐步积累覆盖深度；遇到 bug 时，corpus 里的序列还能帮助复现和缩小。

但 corpus 不是免费的：它占磁盘、可能让运行变慢，跨工具版本或代码大变后也可能失效。工程上要把 corpus 当作可缓存、可清理、可版本化管理的资产，而不是一个永远不看的黑盒目录。

### 它明确暴露了「有界抽样」的性质

属性测试无论跑 5 万次还是 500 万次，仍然是在有限时间内抽样。工具没有报告反例，只能说明「在给定的动作、参数范围、序列长度和随机种子下没有撞到」。把这句话说清楚，比宣称「属性测试通过所以安全」要专业得多。真正的强结论需要第 3 章的形式化方法，或者至少把多种独立证据叠加起来。

## 核心机制

### 1. 属性模式与断言模式：两种表达性质的方式

Echidna 和 Medusa 都支持两种常见的性质表达方式：

**属性模式**：写一个公开的、只读的、返回 `bool` 的函数，工具在每个序列步骤后调用它。Echidna 惯用 `echidna_` 前缀，Medusa 惯用 `property_` 前缀，具体前缀和配置以各工具当前文档为准。它适合表达「系统级状态关系」，例如：

```solidity
function echidna_totalSharesNeverExceedGhost() public view returns (bool) {
    return totalShares <= ghostDeposited - ghostWithdrawn;
}
```

**断言模式**：在动作函数内部或外部直接写 `assert(...)`，并让工具运行在断言模式（Echidna 的 `testMode: assertion` 等）。它适合表达「某一步执行完之后必须成立」的局部条件，例如：

```solidity
function withdraw(uint256 rawAmount) external {
    uint256 owned = balanceOf[msg.sender];
    if (owned == 0) return;
    uint256 amount = bound(rawAmount, 1, owned);
    balanceOf[msg.sender] -= amount;
    totalShares -= amount;
    ghostWithdrawn += amount;
    assert(totalShares == ghostDeposited - ghostWithdrawn);
}
```

两者有一个重要区别：**输入校验用 `require`，系统不变量用 `assert`。** `require` 表示「调用者违反了前置条件，应该回滚」；`assert` 表示「如果这里不成立，说明代码或模型有 bug」。Echidna／Medusa 在断言模式下会把 `assert` 失败当成反例，而 `require` 触发的普通 revert 通常被当作无效调用忽略。如果把系统不变量写成 `require`，工具可能只是把它当成「这条路径不合法」，反而抓不到 bug。

### 2. Echidna 的配置与工作流

Echidna 是 Trail of Bits 开发的 Haskell 属性 fuzzer，支持通过 `crytic-compile` 编译 Foundry、Hardhat 等项目。一个典型工作流是：

```text
1. 写 harness：公开动作 + echidna_* 属性函数（或 assert）
2. 写 echidna.yaml：testMode、seqLen、testLimit、corpusDir 等
3. 运行 echidna . --contract XXX --config echidna.yaml
4. 阅读失败序列 → 缩小 → 修复 → 重跑并保存 corpus
5. 把反例写进回归测试，把配置和命令写进 CI 文档
```

常见配置项及取舍：

| 配置项 | 作用 | 取舍 |
|---|---|---|
| `testMode` | `property` 或 `assertion` 等模式 | 选错模式会直接看不到对应断言或属性 |
| `seqLen` | 每条序列最多多少步调用 | 太短到不了深状态，太长单条成本高 |
| `testLimit` | 生成或执行多少条测试序列 | 决定抽样预算；长跑任务可增大 |
| `corpusDir` | 语料保存目录 | 跨运行复用能加深覆盖，但要管理版本和体积 |
| `coverage` | 是否启用覆盖信息与报告 | 有助于分析盲区，也会带来额外开销 |
| `shrinkLimit` | 缩小失败序列时的尝试上限 | 越大越接近最小反例，也越耗时 |

Echidna 的配置文件与命令行参数会随版本增加或调整，上表只是最常见的核心项。真正落到项目里时，以 `echidna --help` 和官方仓库文档为准，并把选择的配置提交到仓库。

### 3. Corpus、序列长度与覆盖引导

**序列长度决定「能走多远」。** 如果一条漏洞路径需要「存款 → 等待 → 管理员改参数 → 再存款 → 取款」五步，而 `seqLen` 只有 3，工具永远到不了。反过来，把所有状态机都设成上千步也没有意义：状态空间会爆炸，单条序列的失败也很难缩小。实务上先从中等长度（比如几十到一百步）开始，根据覆盖情况和反例长度调整。

**Corpus 决定「能不能从已有深度继续」。** 覆盖引导 fuzzer 会把产生新覆盖的序列加入 corpus，下一次变异以这些序列为种子。这样，工具不是每次都在随机游走，而是在「已经走到过的有意思状态」附近继续探索。corpus 里的序列还可以手动重放，帮助你把一个偶发反例变成稳定复现。

**覆盖引导不是不变量测试的替代品。** 覆盖率高只说明代码被执行过，不说明结果被断言过，也不说明你的属性足够强。一个所有动作都能执行到的 harness，如果只有一条永真属性，仍然什么也证明不了。把覆盖报告用来找「哪些动作/分支从未被触发」，而不是用来给安全感打分。

### 4. Medusa 的定位与使用

Medusa 同样是 Trail of Bits 维护的 Solidity fuzzer，用 Go 编写，强调并行执行和对 Foundry 项目的兼容。它面向的常见场景是：

- 团队已经用 Foundry 管理编译与依赖，希望直接对同一项目做属性 fuzzing；
- 夜间任务或 CI 需要多 worker 并行，缩短长跑时间；
- 希望用一份 JSON 配置把目标合约、序列长度、测试上限、覆盖和 corpus 目录固定下来。

典型命令是先 `medusa init` 生成 `medusa.json`，检查目标合约和编译设置，再运行 `medusa fuzz`。常见可调项包括调用序列长度、测试上限、worker 数量、覆盖开关、corpus 目录等；不同版本的字段名和默认值可能变化，请以 `medusa init` 生成的模板和官方仓库文档为准。

Medusa 的属性和断言写法与 Echidna 类似：属性模式下使用工具约定的属性前缀（常见为 `property_`），断言模式下通过 `assert` 触发失败。使用时有两个实际注意点：

1. **先确认编译配置能找到你的 Foundry 项目**，包括 `remappings`、依赖目录和 Solidity 版本；编译不过时先排查环境，不要急着改属性。
2. **并行会放大环境差异**，例如随机种子、gas 限制、部署参数在不同 worker 间是否一致。第一次接入时先用小 `testLimit` 跑通，再逐步放大。

### 5. 与 Foundry invariant 的区别与互补

| 维度 | Foundry invariant | Echidna | Medusa |
|---|---|---|---|
| 运行方式 | `forge test` 内置 | 独立 CLI | 独立 CLI |
| 性质入口 | `invariant_*`（测试合约） | `echidna_*` 或 `assert` | `property_*` 或 `assert` |
| 配置形式 | `foundry.toml` | YAML | JSON |
| 典型优势 | 开发回路快、trace 直观、和单测/fuzz 同一套命令 | 成熟、覆盖引导与 corpus 体系完整、被大量审计项目使用 | Go 实现、并行 worker、面向 Foundry 项目 |
| 典型使用时机 | 本地开发、PR 门禁、快速回归 | 审计前长跑、独立引擎交叉验证 | 夜间任务、并行长跑、团队已有 Foundry 工程 |
| 主要边界 | 仍是有界抽样；handler 漏入口就漏风险 | 配置与 harness 需要单独维护；跨版本语料要管理 | 生态较新，具体功能与配置以当前版本文档为准 |

它们不是互相替代关系。一个实用的组合是：

```text
本地 / PR：Foundry invariant（快，和单测一起跑）
夜间长跑：Echidna 或 Medusa（长序列、覆盖引导、corpus 累积）
发布前：两套引擎都跑一轮，冻结提交、配置和结果
```

**共享 harness 是保持性质同步的关键。** 可以写一个不依赖测试框架的 harness，公开动作函数和内部 `_checkInvariants()`，然后分别用薄包装暴露给 Foundry 的 `invariant_*`、Echidna 的 `echidna_*`、Medusa 的 `property_*`。这样，动作集合和断言逻辑只有一份，不会出现「Foundry 里修了不变量，Echidna 里还留着旧版本」的漂移。

### 6. 怎样写「不该被违反」的性质

好的属性不是「描述代码现在怎么写的」，而是「描述系统无论在什么合法状态下都绝不能违反的底线」。可以从下面几个角度写：

**守恒类**：`totalShares == ghostDeposited - ghostWithdrawn`；转账不改变总供应量；手续费不超过本金。关键是找到「不随操作顺序变化的总量」。

**偿付类**：合约持有的资产不少于用户可提取总额；借贷协议的总债务不超过抵押品可覆盖范围。注意区分 `>=` 与 `==`，并把舍入、利息、强制转入等边界纳入模型。

**权限类**：非管理员调用管理函数后关键状态不变；只有 owner 能改变实现地址；暂停期间不能新增仓位。权限属性既要测「该拒绝的确实拒绝」，也要测「该允许的确实成功」，否则一条永远返回 `true` 的实现也能通过。

**状态约束类**：状态只能单向流转；已结算订单不能再次结算；队列长度不会因某个动作永久卡死。活性性质较难用 fuzzer 验证，可以先用「在合理步数内，某个关键动作仍可成功」做弱化版本。

写完之后，做三个自检：

1. **这条性质能被一个合理的 bug 推翻吗？** 如果不能，它就太弱。
2. **这条性质会在正常行为下误报吗？** 如果能，先修模型或边界，而不是把性质改成永真。
3. **它依赖的前置条件写清楚了吗？** 把「在暂停之前」「在管理员未作恶时」这类作用域写进函数名或测试说明。

## 工程判断

### 先问：我现在需要哪一套引擎？

| 你现在的目标 | 首选 | 理由 |
|---|---|---|
| 保存代码后马上验证不变量有没有被破坏 | Foundry invariant | 和 `forge test` 同一命令，反馈最快 |
| 给审计前做一轮长时间、覆盖引导的探索 | Echidna | 成熟、corpus 体系完整，长跑经验多 |
| 想用第二个独立引擎交叉验证同一组性质 | Echidna 或 Medusa | 不同引擎生成策略不同，减少相关盲区 |
| 项目已有 Foundry 工程，需要并行 worker 长跑 | Medusa | 面向 Foundry 项目，Go 实现，配置 JSON 化 |
| 只写了一个函数，想验证输入边界 | 普通 fuzz | 属性测试的状态机能力用不上，成本不划算 |

### 性质清单模板

| 编号 | 性质 | 类型 | 作用域 | 证据工具 | 当前状态 |
|---|---|---|---|---|---|
| P-01 | `totalShares == ghostDeposited - ghostWithdrawn` | 会计守恒 | 任意调用序列 | Foundry + Echidna | 已覆盖 |
| P-02 | 非 owner 不能修改 `fee` | 权限 | 所有调用者 | Foundry + Medusa | 已覆盖 |
| P-03 | 暂停期间 `deposit` 不改变余额 | 状态约束 | `paused == true` | Echidna assertion | 待补 |

把这张表放进仓库，按阶段更新「当前状态」和「工具」，比在聊天里说「我们 fuzz 过了」可交接得多。

### 常见误区

**误区一：把 `require` 当不变量。** `require` 失败在 Echidna／Medusa 里通常只表示这次调用无效，不等于系统违反了属性。系统级底线要用 `assert` 或属性函数表达。

**误区二：属性永远返回 `true`。** 例如只检查 `balance >= 0`，或者属性函数里漏掉了被测状态。写完后故意注入一个 bug，确认属性真的会失败；不会失败的属性没有价值。

**误区三：动作集合太窄。** 只暴露用户存取，不暴露管理员、暂停、转账、时间推进，fuzzer 就永远到不了相关状态。动作集合的覆盖面和属性本身一样重要。

**误区四：把「没有反例」当成「已经证明」。** 属性测试是有界抽样。把 `testLimit`、`seqLen`、corpus 和运行时间写进报告，才能让结论可解释。

**误区五：三套工具各写一份 harness，最后各自漂移。** 复制粘贴三份不变量，很快就会有一份过期。用一个共享 harness 加薄包装，是更省心的工程做法。

### 最后

Echidna 和 Medusa 不会替你「想清楚什么不能破」，它们只是把你在第 1 章写下的不变量拿到另一套引擎里反复撞。真正决定质量的，仍然是你的动作集合是否覆盖真实威胁、属性是否能被合理 bug 推翻、以及你是否把反例变成了回归测试。下一章会进入更重的一层：当抽样已经不够，怎样用符号执行和规则验证，对小而关键的性质给出「模型内的全称结论」。
