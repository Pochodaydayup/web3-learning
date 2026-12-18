# 第 1 章 有状态不变量测试

## 先理解什么

写前端时，我们对「测试一个状态系统」并不陌生：一个购物车 store 有加商品、改数量、用优惠券、结算等动作，单元测试会分别验证每个 action，端到端测试会走一条完整流程。但真正让人头疼的 bug，往往不是某一个 action 写错了，而是**某几个动作按某种顺序组合之后，总价对不上、库存变成负数、优惠券被重复使用**。

链上合约是更纯粹的状态机：没有后端兜底，没有热修，所有公开函数都是任何人都能调用的状态转移入口。你在第 3 卷学过的单元测试和 fuzz，大多只验证「一次调用」或「一组固定参数」；但很多严重问题要经过多步操作才会出现：

- 先存一小笔，再反复存取，份额和资产总额慢慢偏离；
- 管理员改完参数，普通用户立刻在旧参数留下的状态上操作；
- 一个回调函数在另一个入口执行到一半时重入，把中间状态当成了最终状态。

所以这一章要建立的最小模型，不是「再写更多测试用例」，而是：**把合约看成一个状态机，让工具自动生成任意合法调用序列，并在每一步之后检查系统必须始终成立的性质。**

### 先把几个词钉牢

**有状态不变量测试（Stateful Invariant Testing）**：不是检查某一次调用的返回值，而是让测试工具随机组合多次合约调用，在每一个调用之后检查某个性质是否仍然成立。它之所以存在，是因为漏洞常常藏在调用顺序和跨函数组合里；工程后果是，你必须先想清楚「什么动作是合法的」「什么性质绝不能破」，否则工具只能乱跑。

**不变量（Invariant）**：系统在所有可达状态下都应该保持成立的条件，例如「合约实际持有的资产不少于账本记录的用户总额」。它之所以存在，是因为它把模糊的「要安全」改写成一条可以被机器反复检查的断言；工程后果是，不变量写得太弱（比如「余额大于等于 0」）等于没写，写得太强（把正常的外部转账也算成违约）又会制造误报。

**Handler（处理器合约）**：一个专门给 fuzzer 调用的包装合约，里面只暴露你想让工具尝试的合法动作，负责约束参数范围、切换调用者、更新幽灵变量。它之所以存在，是因为直接让 fuzzer 调业务合约，既会撞到大量无意义的非法输入，也很难模拟多个用户；工程后果是，**handler 的设计质量直接决定不变量测试能发现什么、漏掉什么**。

**幽灵变量（Ghost Variable）**：测试侧额外维护的变量，用来记录合约本身没有暴露的累计量，比如「历史累计存入多少」「某个角色调用成功多少次」「所有用户份额之和」。它之所以存在，是因为合约不一定提供所有对账所需的读数，或者你不想为了测试去改业务代码；工程后果是，幽灵变量让「实际状态」和「预期账本」可以互相校验，但更新它的位置必须与被测动作保持原子一致。

**缩小序列（Shrinking）**：工具找到一个让不变量失败的调用序列后，自动删除或简化其中不必要的步骤，留下最短或最小的复现序列。它之所以存在，是因为 fuzzer 生成的失败序列可能长达几十步，人很难直接读懂；工程后果是，缩小后的序列可以很快转写成一条确定的回归测试，成为修复后的长期防线。

**`runs`／`depth`**：Foundry 的 invariant 配置里，`runs` 通常表示跑多少条独立的随机序列，`depth` 表示每条序列最多执行多少次调用。它们之所以存在，是因为状态机测试的覆盖范围由「序列数量 × 序列长度」决定；工程后果是，调大它们能提高撞到深路径的概率，但也会明显增加测试时间。

### 先建立一个最小模型

把整个过程画成一张图：

```text
setUp()
  部署 Vault、部署 Handler、targetContract(handler)
        │
        ▼
┌───────────────────────────────────────────────┐
│ 重复 runs 次（每次从一个干净状态开始）          │
│   随机挑一个 Handler 的公开函数               │
│   随机参数 → Handler 用 bound 收进合法范围      │
│   切换 msg.sender → 调用 Vault 的真实函数       │
│   更新幽灵变量                                │
│        │                                      │
│        ▼                                      │
│   检查所有 invariant_* 函数                    │
│   通过 → 继续下一次调用，最多 depth 次          │
│   失败 → 记录调用序列 → 缩小 → 输出反例         │
└───────────────────────────────────────────────┘
```

这张图里有三个关键角色：

1. **被测合约**：真正持有状态和资金的业务合约。
2. **Handler**：可被 fuzzer 调用的动作集合，既包括普通用户动作，也可以包括管理员动作、时间推进等。
3. **不变量函数**：在每个动作执行完之后运行的断言，只负责回答「系统底线还在不在」。

注意一个容易混淆的点：**状态机测试不是把同一个随机输入重复喂给一个函数，而是让多个函数按随机顺序互相影响。** 一步测试只能证明「存 1 ETH 之后账本多 1 ETH」，状态机测试才能问出「存 1 ETH、取 0.5 ETH、再存 2 ETH、再全部取出之后，合约余额和账本还对不对得上」。

### 一个具体的例子

假设我们有一个最小的 ETH 金库 `Vault`：用户按 1:1 的比例存入 ETH 换份额，取出份额时合约把对应数量的 ETH 转回去。

```solidity
contract Vault {
    mapping(address => uint256) public shares;
    uint256 public totalShares;

    function deposit() external payable {
        require(msg.value > 0, "zero amount");
        shares[msg.sender] += msg.value;
        totalShares += msg.value;
    }

    function withdraw(uint256 amount) external {
        require(shares[msg.sender] >= amount, "insufficient shares");
        shares[msg.sender] -= amount;
        totalShares -= amount;
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "eth transfer failed");
    }
}
```

我们希望它满足两条性质：第一，合约里的 ETH 至少能覆盖所有未提取的份额；第二，合约余额应该等于历史累计存入减去历史累计取出。第二条在测试里需要幽灵变量，因为 `Vault` 没有记录这两个累计值。

先写一个 Handler：

```solidity
contract VaultHandler is Test {
    Vault public vault;
    address[] public actors;
    uint256 public ghostDeposited;
    uint256 public ghostWithdrawn;

    constructor(Vault _vault) {
        vault = _vault;
        actors.push(address(0xA11CE));
        actors.push(address(0xB0B));
    }

    function deposit(uint256 rawAmount, uint256 rawActor) external {
        address actor = actors[bound(rawActor, 0, actors.length - 1)];
        uint256 amount = bound(rawAmount, 0.01 ether, 10 ether);
        vm.deal(actor, actor.balance + amount);
        vm.prank(actor);
        vault.deposit{value: amount}();
        ghostDeposited += amount;
    }

    function withdraw(uint256 rawAmount, uint256 rawActor) external {
        address actor = actors[bound(rawActor, 0, actors.length - 1)];
        uint256 owned = vault.shares(actor);
        if (owned == 0) return;
        uint256 amount = bound(rawAmount, 1, owned);
        vm.prank(actor);
        vault.withdraw(amount);
        ghostWithdrawn += amount;
    }
}
```

再写不变量测试与配置：

```solidity
contract VaultInvariantTest is Test {
    Vault vault;
    VaultHandler handler;

    function setUp() public {
        vault = new Vault();
        handler = new VaultHandler(vault);
        targetContract(address(handler));
    }

    function invariant_Solvency() public view {
        assertGe(address(vault).balance, vault.totalShares());
    }

    function invariant_GhostAccounting() public view {
        assertEq(address(vault).balance, handler.ghostDeposited() - handler.ghostWithdrawn());
    }
}
```

```toml
[invariant]
runs = 256
depth = 100
fail_on_revert = false
```

运行 `forge test` 时，Foundry 会发现 `VaultInvariantTest`。`setUp` 部署合约并把 handler 设为唯一目标；随后 fuzzer 随机调用 `VaultHandler.deposit` 和 `VaultHandler.withdraw`，每次调用后检查 `invariant_Solvency` 与 `invariant_GhostAccounting`。

假设 `Vault` 里有一处写错的逻辑：`withdraw` 转出了 ETH，却忘了从 `totalShares` 里减去 `amount`。只需「存入 → 取出」两步，`address(vault).balance` 就小于 `totalShares`，`invariant_Solvency` 会失败。Foundry 会把随机序列缩小成类似 `deposit → withdraw` 的最小调用，并打印每一步的合约、函数和参数。修复之后，把这条最小序列改写成一条普通单元测试，就能让回归保护不依赖随机性。

这里也解释两个设计选择：`invariant_Solvency` 用 `>=` 而不是 `==`，是因为真实合约可能收到强制转入的 ETH，余额略大于账本是正常现象；`invariant_GhostAccounting` 用 `==`，是因为这个测试里只有 handler 能往合约里转钱，没有其他资金来源。**不变量的严格程度要跟真实世界的边界一致，不能为了好看而写死，也不能为了不报错而放得太松。**

## 为什么重要

### 它补上了「单步正确、多步出错」的盲区

单元测试和普通 fuzz 的视角是局部的：它们验证某个函数在某个输入下有没有写错。但真实的资损往往来自状态演化：单步看 `deposit` 正确、`withdraw` 正确、`setFee` 正确；组合起来却可能因为「改参数之后旧仓位按新参数结算」而让账对不上。状态机不变量测试把「组合」交给机器随机探索：你不需要提前想到攻击路径，只需要写清系统底线，并让 handler 覆盖所有能改变相关状态的入口。

### 它逼你把「合法动作」和「系统底线」说清楚

写 handler 的过程，其实是在回答一个架构问题：**谁能调用什么函数？在什么前提下调用才合法？哪些入口会改变关键状态？** 很多团队在写测试时才发现：某个管理员函数漏了权限检查，但 handler 从来没让普通用户调用它；某个 `pause` 状态下仍然可用的入口，不在测试的动作集合里；一个回调函数可以修改状态，但 handler 没有模拟重入。

同样，写不变量会逼你把「偿付能力」「份额守恒」「权限边界」「状态只能单向变化」逐条写出来。写不出来的地方，往往就是代码里还没有想清楚的地方。

### 它让失败从「红了一下」变成「可复现的最小场景」

Invariant 失败时最怕看到一句「某个任意序列失败了」。缩小序列把几十步的随机调用压缩成几步最小复现，并保留每一步的参数和调用者。你拿到的不只是一条错误信息，而是一份可以直接转成回归测试的 bug 报告。对审计交接和团队协作来说，这比「我本地 fuzz 了十万次」有用得多。

### 它也有明确的边界

状态机不变量测试仍然是**抽样**，不是证明。它的有效性取决于三件事：**不变量写得对不对、够不够强**；**handler 的动作集合全不全**；**运行预算够不够**。漏掉一个能改变关键状态的公开入口，fuzzer 就永远到不了那条路径；`runs` 和 `depth` 太小，深路径很难被随机命中；太大，又会拖慢 CI。

记住这句话：**不变量测试的绿灯，只说明「在这组动作、这组参数范围、这些运行次数下，没有撞到反例」；它是一份有价值的证据，不是一张免死金牌。**

## 核心机制

### 1. 从单步测试到状态机测试：问题的形状变了

单元测试回答的是「给定输入，函数是否返回预期结果」。它默认输入之间互不影响，测试结束状态就被丢掉。Fuzz 测试把这个问题的输入从具体值扩展成参数空间，但仍然常常是「一次调用」的视角。

状态机测试把问题换成了：

> 从一个初始状态出发，经过任意合法的状态转移序列，系统是否始终满足性质 P？

这个转换带来三个变化：**输入从参数变成动作序列**，每一步要选函数、选参数、选调用者；**断言从返回值变成状态关系**；**失败从一组参数变成一条路径**。所以它不是「更高级的 fuzz」，而是测试对象从函数变成了状态机。只要合约有多个会互相影响状态的入口，这个视角就适用：金库、借贷、AMM、拍卖、治理、权限管理，甚至一个带队列的提现合约。

### 2. `invariant_*` 与运行配置：让 Foundry 找到它

在 Foundry 中，继承 `Test` 的测试合约里，以 `invariant_` 开头的函数会被当作不变量检查。它们通常在每次目标调用之后被调用，因此函数本身应该只读状态并做断言，不要依赖执行顺序，也不要修改状态。

配置通常放在 `foundry.toml` 的 `[invariant]` 表中：

| 配置项 | 作用 | 工程上的取舍 |
|---|---|---|
| `runs` | 运行多少条独立调用序列 | 太小容易漏深路径，太大拖慢测试 |
| `depth` | 每条序列最多执行多少次调用 | 影响能到达的状态深度，过大会让单条序列变慢 |
| `fail_on_revert` | 目标调用 revert 时是否直接判失败 | 设 `false` 会忽略回滚，设 `true` 要求 handler 只生成合法调用 |
| `targetContract` | 限制 fuzzer 只调用指定合约 | 工程上几乎总是指向 handler，避免调用无关辅助函数 |
| `targetSelector` | 只允许调用指定合约的指定函数 | 用于精确控制行动集合，避免意外的公开入口 |
| `excludeContract`／`excludeSelector` | 排除某些合约或函数 | 在无法完全重写 handler 时做减法 |

这里不需要背全部字段。你真正要记住的是：**配置是在调节「探索空间」和「运行成本」的平衡；默认值未必适合你的协议，尤其是 `fail_on_revert` 和行动集合。** Foundry 的配置项和默认值会随版本演进，写进团队规范前，以当前版本文档和 `forge config` 的输出为准。

### 3. Handler：把随机输入变成合法动作

很多初学者直接对业务合约跑 invariant，结果发现 fuzzer 大量调用非法输入、全部 revert，什么都没测到；或者它调用了测试合约里的辅助函数，生成了完全无意义的序列。Handler 就是解决这个问题的中间层，它至少承担四件事：

- **约束参数范围**：用 `bound` 把任意随机数映射到有意义区间，让每次调用都能真正改变状态。
- **模拟多个角色**：用 `vm.prank` 切换 `msg.sender`，至少准备两个普通用户，并覆盖管理员、暂停、时间推进等角色。单用户测试发现不了「A 的操作影响 B 的份额」。
- **维护幽灵变量**：成功执行动作后更新累计存入、累计取出等记录。更新要放在外部调用成功之后，这样业务调用一旦 revert，整个 handler 调用也会回滚，不会凭空增加幽灵计数。
- **控制动作前置条件**：比如用户没有份额时 `withdraw` 直接 `return` 而不是 revert，让 handler 始终只发出可执行动作，为打开 `fail_on_revert = true` 做准备。

常见误区是**把 handler 写成「只模拟正常用户」的接口**。攻击者不会只按业务前端设计的路径操作；只要某个入口会影响你关心的不变量，就应该进入行动集合。如果暂时不模拟，也要明确写进测试说明，而不是假装它不存在。

### 4. `targetContract` 与 `targetSelector`：收窄行动集合

在 `setUp` 里调用 `targetContract(address(handler))` 后，Foundry 的 invariant fuzzer 会把 handler 的公开函数作为目标动作。更精确的做法是使用 `targetSelector`，只允许特定函数被调用：

```solidity
bytes4[] memory selectors = new bytes4[](2);
selectors[0] = VaultHandler.deposit.selector;
selectors[1] = VaultHandler.withdraw.selector;
targetSelector(FuzzSelector({ addr: address(handler), selectors: selectors }));
```

这段代码限制 fuzzer 只能调用 handler 的 `deposit` 和 `withdraw`。`FuzzSelector` 是 forge-std 提供的结构体，具体签名以项目安装的 forge-std 版本文档为准。

为什么需要它？因为 handler 可能继承 `Test`、带入一堆测试辅助函数，也可能包含不该被随机调用的管理函数。用 `targetContract` 加 `targetSelector` 把行动集合精确圈出来，既避免噪声，也让测试意图更清楚。但收窄也有代价：**每排除一个入口，就排除了一类可能的状态转移。** 实务上建议先列出所有能改变资金、份额、权限、关键配置和暂停状态的公开函数；逐个判断是否需要覆盖，不需要的写下理由，需要的就在 handler 里包装成合法动作。

### 5. `fail_on_revert`：合法动作与意外回滚的边界

`fail_on_revert` 是 Foundry invariant 里最容易用错的配置之一。

- 设为 `false`（常见默认）时，handler 调用如果 revert，fuzzer 会忽略这次调用并继续。它适合「handler 故意包含一些可能非法的动作」的场景。
- 设为 `true` 时，任何目标调用 revert 都会让测试失败。它适合「handler 已经保证只生成合法动作」的场景，此时任何回滚都可能意味着业务逻辑出了意外。

这两种模式对应两种不同的测试假设：

```text
模式 A：fail_on_revert = false
  假设：fuzzer 可能发出非法动作
  风险：本来一定合法的动作因 bug 而 revert，会被静默忽略

模式 B：fail_on_revert = true
  假设：handler 只发出合法动作（bound、前置检查都做对了）
  收益：意外 revert 会立刻暴露
  风险：handler 漏了一处前置条件，就会产生大量误报
```

工程上更推荐把 handler 写扎实，然后打开 `fail_on_revert = true`。因为很多漏洞的表现形式就是「本不该 revert 的合法操作突然失败」；关掉这个开关，测试可能一直绿灯，直到上线才炸。

### 6. 幽灵变量与缩小序列：让失败可解释、可复现

**幽灵变量解决「没有读数可对账」的问题。** 比如合约只暴露 `totalShares`，没有暴露历史累计存取；或者你想验证「所有用户份额之和等于总份额」，但合约没有提供遍历所有用户的接口。这时可以在 handler 里记录 `ghostTotalUserShares`，每次存款、取款成功后同步增减，再写一条不变量断言它等于 `vault.totalShares()`。如果合约在某条路径上给某个用户多记了份额却没有增加 `totalShares`，或者反过来，这条不变量就会抓到差异。幽灵变量还能记录成功调用次数、某地址是否曾经成为 owner、累计手续费等状态，使不变量表达力大大增强。

**缩小序列解决「失败不可读」的问题。** Foundry 在发现失败序列后会尝试删除不必要的调用，尽量保留一条最短的失败路径。例如原始序列可能是 47 次调用里夹杂一次 `deposit` 和一次 `withdraw`，缩小后输出只剩这两步。拿到缩小序列后，建议立刻做三件事：把每一步的参数、调用者和前后状态写进 bug 记录；把最小序列改写成一条确定的单元测试；判断这是业务 bug、不变量写错，还是 handler 建模错误。

失败序列通常会被缓存以便下次重放，具体缓存目录和重放行为随 Foundry 版本变化，以官方文档为准。关键是：**不要只修业务代码却丢掉复现路径；缩小序列是你最值钱的测试资产之一。**

## 工程判断

### 遇到一个合约，先问四个问题

```text
1. 这个系统靠什么守恒或偿付？余额、份额、债务、抵押品之间应该满足什么关系？
2. 有哪些动作会改变这些状态？谁能调用？哪些角色和顺序需要被模拟？
3. 哪些动作的前提条件必须由 handler 约束，哪些意外 revert 应该被当成 bug？
4. 哪些状态合约没有暴露，需要用幽灵变量补记账？哪些边界会造成误报？
```

把这四个问题写成一页「不变量测试设计说明」，再去写 handler，效率会比直接抄模板高很多。

### 按性质类型选不变量

| 性质类型 | 典型不变量 | 适合的断言 | 常见错误 |
|---|---|---|---|
| 偿付能力 | 合约资产 ≥ 用户可提取总额 | `assertGe` | 忽略强制转入、利息或未实现收益 |
| 会计守恒 | 实际余额 = 幽灵变量记录的累计净流入 | `assertEq` | 忘记把手续费、舍入、奖励计入幽灵变量 |
| 份额一致 | 所有用户份额之和 = `totalShares` | `assertEq` | 只验证单个用户，漏掉多用户互相影响 |
| 权限边界 | 非管理员不能改变 owner／参数／实现 | 断言状态未变或调用 revert | handler 没有以普通用户身份尝试调用 |
| 状态约束 | 暂停时不能新增仓位；状态只能单向变化 | 断言状态机合法 | 没有模拟暂停／恢复与时间推进 |

### Handler 检查清单

- [ ] 每个能改变关键状态的公开函数，都有对应的 handler 动作或被明确排除的理由。
- [ ] 所有随机金额都用 `bound` 收进合法范围，避免大量无效调用。
- [ ] 至少有两个普通用户角色，并覆盖管理员、暂停、时间推进等与不变量相关的角色。
- [ ] 成功动作后同步更新幽灵变量；更新顺序与业务调用保持原子一致。
- [ ] handler 只生成合法动作，并据此评估能否打开 `fail_on_revert = true`。
- [ ] 不变量里区分 `>=` 与 `==`：外部可能强制转入或产生舍入差异时，不写死等号。
- [ ] 每次修复 invariant 失败后，都留下一条确定的回归测试和最小复现序列。

### 配置与运行预算怎么定

| 场景 | 建议取向 | 说明 |
|---|---|---|
| 本地开发保存即跑 | 较小的 `runs`／`depth` | 保证秒级反馈，先抓浅层状态错误 |
| PR 合并前 | 中等预算 | 覆盖主要 handler 与全部核心不变量 |
| 夜间定时任务 | 较大预算，或交给 Echidna／Medusa 长跑 | 用时间换覆盖深度，并保存 corpus |
| 发布前／审计前 | 固定配置、冻结提交，记录完整运行结果 | 结果要可复现，不能依赖「昨天碰巧跑过了」 |

### 常见误区

**误区一：不变量写成永真式。** 比如 `assertGe(address(vault).balance, 0)`。它永远不会失败，也永远不会告诉你任何事。好的不变量应该能被一个「合理的 bug」推翻。

**误区二：Handler 只覆盖正常路径。** 只模拟存款和取款，不模拟管理员改参数、暂停、外部回调或多用户穿插，测试再久也到不了很多风险路径。

**误区三：看到全绿就认为已经证明安全。** 状态机不变量测试是有界抽样。它回答的是「在给定动作、参数范围和运行预算下没有发现反例」，不是「所有路径都安全」。想进一步收紧结论，需要第 2 章的独立 fuzzer、第 3 章的形式化验证和第 4 章的差分测试。

**误区四：把 `fail_on_revert = false` 当成省事开关。** 它确实能让测试快速跑起来，但也会吞掉「合法动作意外 revert」这一类问题。要么把 handler 写扎实并打开它，要么清楚知道自己放弃了哪类信号。

**误区五：修复后不留回归。** 随机测试这次撞到了，下次不一定还能撞到。每个被找到的问题都应该沉淀成一条确定的测试或一条更精确的不变量。

### 最后

有状态不变量测试的价值，不是让你多跑几千次调用，而是逼你回答一个更本质的问题：**这个系统在任何合法操作序列之后，究竟靠什么保持自洽？** 当你能把偿付、守恒、权限和状态约束写成机器能检查的断言，并用 handler 把真实世界的操作空间覆盖住，你就已经从「写测试的人」变成了「在用测试表达系统设计的人」。下一章会把这套性质交给 Echidna 和 Medusa 两套独立引擎，看看多引擎互补能把证据做到什么程度。
