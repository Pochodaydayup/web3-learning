# 以 Trace 为中心的调试方式

## 先理解什么

写前端时，遇到问题我们有一套很顺手的动作：看 Console 报错、看 Network 面板的请求和响应、在源码里打断点、必要时到处加 `console.log`。这套动作成立，是因为浏览器提供了源码级的执行视图，而且 `console.log` 输出的东西基本能直接看到当时的值。

放到合约里，几个默认前提变了：

- **日志不是状态快照**。Solidity 里的 `console.log` 只是 Foundry 在测试环境提供的调试输出，它不会上链，也不能在真实交易里帮你查问题；更重要的是，一次调用 revert 之后，整笔交易的状态修改会回滚，日志里看到的中间值不一定代表链上最终留下了什么。
- **错误常常藏在更深的调用帧里**。你调用的是 A，A 调了 B，B 又通过低级调用调了 C，最后 revert 发生在 C。只看最外层的报错信息，很容易把原因归到 A 的参数上。
- **「为什么错」和「花了多少钱」是两个独立维度**。同样一个通过的测试，可能因为一次多余的存储写入贵了很多；只看「绿了」看不出这个变化。
- **很多失败不是逻辑写错，而是前置状态不完整**。忘了 `vm.prank`、忘了给地址发 ETH、没设置时间、没先授权，都会让调用在真正进入逻辑前就失败。

所以本章的最小研究对象是：**一次合约执行的完整轨迹如何被读懂，以及如何把它和错误数据、单步调试器、gas 基线组合成一条稳定的调试路径**。

### 先把几个词钉牢

**Trace（执行轨迹）**：一次交易或测试执行过程中，按调用层级展开的完整记录：谁调用了谁、带了什么参数和 value、执行到哪一步 revert、每个调用帧消耗了多少 gas。它之所以存在，是因为 EVM 的执行结果只给你「成功或失败 + 返回值」，中间过程默认不可见。工程后果是排障的第一视角应该从「猜」切换成「读执行路径」，先用 trace 定位到具体帧，再决定改哪里。

**Revert Data（回滚数据）**：执行失败时随回滚返回给调用方的字节数据，通常是错误选择器加 ABI 编码的参数。它之所以存在，是因为调用方和工具需要知道「为什么失败」，而不是只知道失败。工程后果是，`require("...")`、`Panic(uint256)` 和 custom error 在链上留下的数据不同，测试可以精确断言它们，前端也可以据此展示原因，低级调用则必须自己检查并向上传递这段数据。

**Debugger（调试器）**：允许你在一次执行中单步前进、查看调用栈、内存、存储和操作码状态的工具，Foundry 中常用 `forge test --debug <test>` 进入。它之所以存在，是因为有些问题用 trace 摘要看不出来，比如某个存储槽是在第几条指令被改掉的。工程后果是它适合处理已经缩小到一条执行的疑难问题，而不适合作为每次失败的第一反应，否则调试成本太高。

**Gas Snapshot（Gas 基线快照）**：把关键测试或脚本的 gas 消耗记录成文件，用来在后续改动中对比是否异常上涨的基准，Foundry 用 `forge snapshot` 生成 `.gas-snapshot`。它之所以存在，是因为 gas 变化很少会主动报错，只会在账单变贵时暴露。工程后果是把成本回归变成可以对比的数字，让重构、循环和存储修改的代价在合并前就可见，但它是观察指标，不是唯一的优化目标。

### 先建立一个最小模型

```text
测试失败 / 交易 revert
        │
        ▼
① 缩小复现：只跑一条测试、最小输入、去掉无关前置步骤
        │
        ▼
② 读 trace：找到最深的那层 revert，看调用路径和最后成功状态
        │
        ▼
③ 分类：断言错？权限或 caller 错？前置状态缺失？外部调用失败？算术或边界？
        │
        ▼
④ 提一个最小假设 → 只改一处 → 重跑
        │
        ▼
⑤ 通过后：对比 gas 与回归测试，确认修复没有引入新代价
```

这张图里最值得记住的是两个「不」：**不要在没缩小复现前读几千行 trace**，信息太多反而抓不住重点；**不要一次改三个地方再猜哪个生效**，那会把调试变成碰运气。先定位到「哪一层、哪一步、哪类问题」，再改一处验证，循环才会收敛。

### 一个具体的例子

假设 `Vault.withdraw` 在余额不足时抛出 `InsufficientBalance(address caller, uint256 requested, uint256 available)`，测试里 alice 存了 1 ether，却错误地以 bob 的身份调用取款，结果挂掉了。下面先把测试缩到最小，再提高 verbosity 看 trace：

```solidity
function test_WithdrawByAlice() public {
    address bob = address(0xB0B);
    vm.deal(alice, 1 ether);
    vm.prank(alice);
    vault.deposit{value: 1 ether}();

    vm.prank(bob); // 这里本该是 alice
    vm.expectRevert(Vault.InsufficientBalance.selector);
    vault.withdraw(1 ether);
}
```

运行 `forge test --match-test test_WithdrawByAlice -vvvv`，trace 会显示类似这样的调用树：

```text
[FAIL] test_WithdrawByAlice()
  ├─ [..] VM::prank(alice)
  ├─ [..] Vault::deposit{value: 1 ether}()
  ├─ [..] VM::prank(bob)
  └─ [..] Vault::withdraw(1 ether)
      └─ ← [Revert] InsufficientBalance(0x...b0b, 1 ether, 0)
```

看 trace 的顺序就清楚了：`deposit` 在 alice 名下成功，`withdraw` 的调用者是 bob，而 bob 的余额是 0，所以 revert 是「预期行为」。问题不在 `Vault`，而在测试的 caller。如果没有 trace，你可能会怀疑 `deposit` 没记上账，甚至去改合约；看了 trace 之后，只需要一行 `vm.prank` 就能定位。这就是 trace-first 的核心：先看实际执行路径，再决定怀疑谁。

## 为什么重要

调试方式直接决定了你在合约工程里能不能把反馈回路压短：

- **排障路径**：从「到处加日志再猜」变成「一次 trace 定位到帧」。尤其当失败发生在低级调用和外部协议内部时，trace 能告诉你是哪一层 revert、上层有没有检查返回值，这是字符串报错给不了的信息。
- **理解状态变化**：trace 里能看到调用前后哪些函数被执行、哪些是 `staticcall`、哪些发生了 `delegatecall`。对于排查「存储被谁改了」「为什么用了别人的余额」这类问题，它比逐行读源码快得多。
- **测试质量**：读懂 revert data 之后，你会更愿意写精确的失败断言（custom error selector、错误参数），而不是笼统的 `expectRevert()`。这让测试真正锁住了失败语义，而不是只锁住「反正失败了」。
- **成本意识**：gas report 和 snapshot 把「这次改动有没有变贵」变成可比较的数字。很多小重构会悄悄让热路径多一次存储写入或多一次外部调用，只有基线对比才会及时提醒。
- **读源码和复现线上问题**：拿到一笔真实链上交易哈希，你可以用 trace 复演它的调用路径，判断它是被抢跑、被滑点保护拦住，还是某个内部调用失败后被静默吞掉。这是从「读合约」走向「读协议行为」的关键一步。

## 核心机制

### 1. 第一步永远是缩小复现，不是直接看大输出

一个失败的全量测试套件可能有几十条测试、几千行 trace。信号被噪声淹没时，最有效的动作是缩小：只跑一条测试、只保留触发失败的最小输入、把无关的部署和初始化尽量简化。

```bash
# 只跑某个合约里的某个测试，并打开完整调用轨迹
forge test --match-contract VaultTest --match-test test_WithdrawByAlice -vvvv

# 只跑某个文件
forge test --match-path test/Vault.t.sol -vvv
```

`-vv` 显示日志，`-vvv` 显示失败测试的 trace，`-vvvv` 显示所有测试的完整 trace 并附带 setup 轨迹；日常定位单条失败时，`-vvvv` 配合 `--match-test` 最实用。如果一条 fuzz 测试失败，Foundry 会直接给出缩小后的反例，把反例复制成一条普通单元测试，往往能让问题更清楚。

**工程含义**：调试速度取决于假设空间的大小，而不是输出多少。先缩小到一条可稳定复现的最小调用，再读 trace，你会发现问题往往一眼就能看见；反之，在完整输出里找一句话，很容易越看越乱。

### 2. 读 trace 的顺序：先找最深的那层 revert

trace 是一棵调用树，缩进表示调用深度。读它时不要从第一行逐字读到最后一行，而是带着四个问题：

1. 最外层的入口函数是什么？
2. 沿着调用链往下，**最深的那层失败**在哪里？
3. 失败前最后一次成功改变状态或传入参数的动作是什么？
4. 这层失败向上返回时，上层是继续 revert、吞掉返回值，还是转换成了自己的错误？

看一个更接近真实情况的 trace：

```text
[FAIL] test_WithdrawAfterExternalCall()
  ├─ [..] Vault::withdraw(1 ether)
  │   ├─ [..] Token::transfer(alice, 1 ether)
  │   │   └─ ← [Revert] ERC20InsufficientBalance(vault, 0, 1 ether)
  │   └─ ← [Revert] TransferFailed()
  └─ ← [Revert] TransferFailed()
```

真正的原因在 `Token::transfer` —— 合约余额不够；`Vault` 的 `TransferFailed()` 只是它处理低级调用失败的结果。如果没有 trace，只看到 `TransferFailed`，你可能会去查 `Vault` 的转账代码，而真正要查的是「为什么 Vault 没有 token」。同样，如果 trace 里出现 `staticcall`，要意识到这层调用不允许写状态；如果出现 `delegatecall`，要意识到代码在调用者的存储里执行。

**工程含义**：trace 帮你区分症状和原因。上层错误往往是包装后的症状，最深的失败帧才是原因所在；先定位原因帧，再回到上层看它如何传播错误，排障顺序就不会反。

### 3. Revert Data：把「失败了」变成可编程的信息

Solidity 的 revert 不是只有一句字符串，常见有三类：

- `require(cond, "message")` 或 `revert("message")`：返回 `Error(string)`，选择器是 `0x08c379a0`，后面跟着 ABI 编码的字符串。
- `Panic(uint256)`：编译器插入的检查失败，选择器 `0x4e487b71`，参数是 panic 码。例如 `0x11` 表示算术溢出或下溢，`0x12` 表示除以零，`0x01` 表示 `assert` 失败。
- **Custom error**：`error InsufficientBalance(address caller, uint256 requested, uint256 available);` 这类错误只编码 4 字节选择器加参数，更省 gas，也能携带结构化信息。用 `cast sig "InsufficientBalance(address,uint256,uint256)"` 可以得到选择器。

测试里断言失败时，应该尽量断言到具体错误，而不是只写 `vm.expectRevert()`：

```solidity
function test_WithdrawRevertsWithDetails() public {
    vm.prank(alice);
    vm.expectRevert(
        abi.encodeWithSelector(
            Vault.InsufficientBalance.selector,
            alice,
            2 ether,
            1 ether
        )
    );
    vault.withdraw(2 ether);
}
```

如果只关心错误类型，传 selector 就够了：`vm.expectRevert(Vault.InsufficientBalance.selector)`；要连参数一起锁住，就传完整 `abi.encodeWithSelector(...)`。对于低级调用，`(bool ok, bytes memory data) = target.call(...)` 返回 `false` 时，`data` 里就是 revert data；合约应该把它向上冒泡或解析后抛出，否则调用方只会看到一个没有原因的失败。

**工程含义**：revert data 是合约 API 的一部分。定义清晰的 custom error、在测试里断言它们、在低级调用边界上正确传递它们，能让线上失败可诊断、前端可展示、集成方可处理。反过来，到处用无信息的 `require(false)` 或吞掉低级调用的返回数据，会让线上问题变成黑盒。

### 4. Debugger：当 trace 摘要还不够时，单步看执行

大部分问题用 trace 就够了，但有些问题需要看「某一步执行前后，存储槽、内存或栈到底变成了什么」。这时才用调试器。Foundry 的交互式调试器通过下面的命令进入某一条测试：

```bash
forge test --debug test_WithdrawByAlice
```

进入后可以单步执行、查看调用栈、内存和存储变化，界面底部会提示可用的快捷键。它的价值在于：当你知道「大概是这一句赋值出了问题」，可以直接走到那一步，看读写的是哪个槽、值是多少，而不用在源码里到处插 `console.log` 再重跑。

对于已经上链的真实交易，Foundry 也可以复演：用 `cast run <tx-hash> --rpc-url <RPC_URL>` 把交易的执行轨迹拉下来看。它适合排查「线上这笔交易到底走了哪条路径」「为什么模拟时能过、上链却失败」。注意，复演依赖归档节点或对应区块的状态；节点不支持时，会拿不到完整历史状态。

**工程含义**：调试器和单步执行是显微镜，不是日常工具。用在已经缩小到单条执行、且问题集中在状态或指令级别的时候，收益最高；把它当成每次失败的第一步，反而会拖慢反馈。

### 5. Gas Report 与 Snapshot：把成本变化变成可对比的数字

合约测试还有一个前端不太熟悉的维度：同一条逻辑，不同的写法成本可能差几倍。gas 报告把每个函数的 min、avg、median、max 和部署成本列出来：

```bash
forge test --gas-report
```

它会按合约和函数聚合 gas，让你看到 `deposit`、`withdraw` 的平均成本和最坏情况。更重要的是回归对比：`forge snapshot` 会把当前测试的 gas 写入 `.gas-snapshot`，后续改动可以用 `forge snapshot --check` 与基线比较，或用 `--diff` 看差异。CI 中可以把它作为提醒或门禁，具体是否阻断合并由项目自己决定。

看 gas 时，先关注量级和趋势，而不是纠结个位数：一次从 40k 到 80k 的变化，和一个从 45,000 到 45,050 的变化，意义完全不同。常见的高成本来源包括：在循环里写 storage、重复读取同一个 storage 变量、不必要的数组拷贝、过大的 calldata、部署时过大的字节码。

**工程含义**：gas 基线让成本回归像测试回归一样可见。它不能替代功能测试，也不应该驱使你为了省几百 gas 把代码写得难读；但它能及时暴露「这次重构让热路径多了一次存储写入」这类有真实用户成本的变化。

### 6. 调试是假设驱动的循环，不是碰运气

把前面几步串起来，成熟的调试节奏应该是这样的：

1. 复现失败，缩到最小；
2. 读 trace，找到最深的失败帧和最后成功的动作；
3. 给失败归类：断言预期、caller 与权限、前置状态、外部调用、算术与边界；
4. 提出一个**最小假设**；
5. 只改对应的一个地方，重跑；
6. 如果假设不成立，记录排除掉的选项，换下一个；如果成立，把它固化成回归测试。

最容易浪费时间的是两种做法：一是同时怀疑十个地方，一次改一堆；二是不看 trace，直接在心智里模拟执行。前者让你不知道哪个改动生效，后者让你在复杂调用里漏掉关键分支。

**工程含义**：把调试过程当成一次小型的假设验证，和写代码时的测试驱动是同一个思路。每次失败都留下一条更精确的认知和一条回归测试，你的项目会越修越稳，而不是越修越不敢动。

## 工程判断

### 看到一次失败，先问五句话

1. **我能用一条最小命令复现它吗？** 例如用 `--match-test` 只跑这一条、把输入缩到最小、去掉无关 setup。
2. **trace 里最深的那层失败帧是什么？** 是合约自身、被调用的外部合约，还是测试环境（caller、余额、时间）？
3. **revert data 说明了什么？** 是 `Error(string)`、`Panic(code)` 还是 custom error？参数值对不对？
4. **我要验证的假设是什么？** 能不能用一句话写出来，并只改一处去验证？
5. **修好之后，成本变了吗？** gas report 或 snapshot 有没有异常上升？需要加回归测试吗？

### 按症状选工具

| 症状 | 先做什么 | 再看什么 |
|---|---|---|
| 测试直接红，不知道哪一步 | 缩小到单条测试，`-vvvv` | 最深 revert 帧、调用路径 |
| 测试说 revert 了，但不知道是不是预期 | 看 revert data，和 `expectRevert` 对照 | 错误选择器、参数 |
| 怀疑某个存储值被改错 | 在最小测试里查 trace；仍不清楚进 debugger | 调用前后 storage 写入 |
| 线上交易失败，本地复现不了 | `cast run <tx> --rpc-url`（归档节点） | 真实调用路径、前置状态 |
| 重构后功能没坏，但账单变贵 | `forge test --gas-report` | 热路径的存储写入和外部调用次数 |
| 改动前后 gas 是否回归 | `forge snapshot`、`--check`、`--diff` | 函数级、部署级差异 |

### 调试清单

- 每次修 bug，先写一条能稳定复现的失败测试；修完保留它。
- 失败断言尽量精确到错误类型，必要时到参数，不要只写 `expectRevert()`。
- 读 trace 时先找最深失败帧，再向上看错误如何传播。
- 修改一次只动一个假设；连续两次失败就停下来重新读 trace。
- 涉及存储布局、代理、外部调用的改动，额外看一次 trace 和 gas。
- 关键路径的 gas 基线要进版本控制，且说明「涨多少需要解释」。

## 常见误区

### 误区一：一上来就加 console.log

日志只能证明你猜到的地方发生了什么，无法告诉你「真正失败在哪一层」。在 trace 已经能直接显示调用路径的情况下，先读 trace，再决定要不要加日志，通常更快。

### 误区二：只看最外层的 revert 信息

最外层错误往往是合约包装后的结果，真正原因藏在更深的调用帧里。读 trace 时先找最深失败点，再看上层如何传播，可以避免把排查方向带偏。

### 误区三：把 gas 报告当成优化令

gas report 和 snapshot 首先是回归观察工具，用来发现异常变化；没有基线和量级判断就盲目改代码，可能换来更高的复杂度、更低的可读性，却只省下可以忽略的成本。

**本节小结**：trace-first 不是「每次都要看最长的输出」，而是一种顺序：先缩小复现，再按调用层级定位失败，再把 revert data 和 gas 变化一起纳入判断。真正高效的不是记住了多少命令，而是每次失败都能更快地说出「哪一层、为什么、下一步验证什么」。
