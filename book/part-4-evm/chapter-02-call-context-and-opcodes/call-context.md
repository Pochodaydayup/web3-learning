# 调用上下文怎样改变语义

## 先理解什么

写前端时，你对「调用一个函数」的直觉大概是这样：点击按钮，发起一个请求，服务端某个 handler 收到 `req.user`、`req.body`，然后按当前进程里的配置和数据库把事办了。在这个世界里，「谁在调用」「在哪执行」「数据属于谁」通常是一层稳定的背景，你不需要每次特意去想。

这个直觉一带进 EVM，很快会撞墙：

- 为什么用户直接调 Vault，积分记在用户名下；经过 Router 转一手，就记到了 Router 名下？
- 为什么明明在 Router 里附带了 1 ETH，Vault 里看到的 `msg.value` 却可能是 0？
- 为什么代理合约执行了 Implementation 的代码，改的却是代理自己的 storage？
- 为什么 trace 里同一段逻辑会以不同的 `from`、`to` 出现好几次？

原因在于：**EVM 把「执行哪段代码」和「以谁的身份、改谁的状态执行」拆成了两个独立维度。** Solidity 源码看起来是一段连续逻辑，但真正跑起来时，每一层调用都在一个具体的**调用上下文**里推进。

这一章的最小研究对象，就是这一个问题：**当一个合约调用另一个合约时，新的一层执行会继承什么、替换什么、丢掉什么。** 搞清这件事，后面读低级调用、代理、重入、trace 都不会再靠猜。

### 先把几个词钉牢

**msg.sender（消息发送者）**：当前这一层调用在 EVM 看来真正的直接调用者，对应 `CALLER` opcode。它存在是因为每层执行都必须知道「谁把这次请求递给了我」；工程后果是它不等于原始用户——只要中间隔了一个合约，`msg.sender` 就会变成那个合约，权限判断、积分归属、防刷逻辑都得按「直接调用者」来设计。

**msg.value（随调用转入的 ETH）**：当前这一帧调用附带的 wei 数量，对应 `CALLVALUE` opcode。它存在是因为 EVM 允许在同一次执行里向不同合约转价值，每一层都要单独记账；工程后果是它是「这一帧自己的账」，不会自动延续到下一层——下一跳 `CALL` 不显式带 value，对方的 `msg.value` 就是 0；而 `delegatecall` 会让实现代码看到调用方这一帧的 `msg.value`。

**调用上下文（Call Context）**：当前这一层执行所拥有的代码、storage、地址、发送者、金额、calldata 与静态标记的组合。它存在是因为 EVM 把「跑哪段代码」和「以谁的状态跑」拆开了；工程后果是读任何一行合约代码前，都得先确认它此刻运行在哪个上下文里，否则很容易把代理当实现、把中间合约当用户。

**委托调用（Delegatecall）**：一种低级调用：从目标地址取代码来执行，但保留当前帧的 `address(this)`、storage、`msg.sender` 和 `msg.value`。它存在是为了让「复用别人的代码」和「状态留在自己这里」同时成立，代理升级和库合约都靠它；工程后果是代码归属与状态归属被拆开了——看到 `delegatecall`，必须检查目标是否可信、storage 布局是否兼容、`msg.sender` 保留后是否会被滥用。

**调用帧（Call Frame）**：EVM 每进入一次调用就压入的一层执行记录，包含程序计数器、栈、内存、剩余 gas 和上述上下文。它存在是因为 EVM 的调用是嵌套的：调用方暂停，等被调用方返回或回滚后再继续；工程后果是 trace 里的 `depth` 就是帧的层数，回滚只撤销某一帧及其子帧的状态修改，而调用方可以接住失败继续执行。

### 先建立一个最小模型

```text
用户 EOA (0xUser)
   │  交易：Router.deposit{value: 1 ETH}()
   ▼
┌──────────────────────────── Frame #1：Router ────────────────────────────┐
│ code          = Router 的 runtime code                                   │
│ storage       = Router 的 storage                                        │
│ address(this) = Router       msg.sender = 0xUser     msg.value = 1 ETH   │
└───────────────────────────────┬──────────────────────────────────────────┘
                                │ CALL(value = 1 ETH, data = deposit())
                                ▼
┌──────────────────────────── Frame #2：Vault ─────────────────────────────┐
│ code          = Vault 的 runtime code                                    │
│ storage       = Vault 的 storage                                         │
│ address(this) = Vault        msg.sender = Router     msg.value = 1 ETH   │
└──────────────────────────────────────────────────────────────────────────┘

对比：如果 Router 用 DELEGATECALL 去执行 Vault 的同一段代码
┌──────────────────────────── Frame #2'：Vault 的代码 ─────────────────────┐
│ code          = Vault 的 runtime code                                    │
│ storage       = Router 的 storage            ← 状态视角没有换            │
│ address(this) = Router       msg.sender = 0xUser     msg.value = 1 ETH   │
└──────────────────────────────────────────────────────────────────────────┘
```

这张图只记一句话：**`CALL` 换房间也换道具，`DELEGATECALL` 只换剧本不换房间。** 每发生一次外部调用，EVM 就新建一个帧，把 code、storage、`address(this)`、`msg.sender`、`msg.value` 按调用类型重新填一遍。调用方的帧停在原地，等结果回来后再继续；如果子帧回滚，撤销的是子帧里的状态修改，不是整个调用方的执行。

### 一个具体的例子

```solidity
contract Router {
    function deposit(address vault) external payable {
        IVault(vault).deposit{value: msg.value}();   // 显式转发 ETH
    }
}

contract Vault {
    mapping(address => uint256) public credit;

    function deposit() external payable {
        credit[msg.sender] += msg.value;            // 记在「直接调用者」名下
    }
}
```

用户调用 `Router.deposit(vault)` 并附带 1 ETH 时，Vault 这一帧里 `msg.sender` 是 Router，不是用户，于是 `credit[msg.sender]` 记到了 Router 名下。如果 Router 写成 `IVault(vault).deposit()`、不转发 value，Vault 的 `msg.value` 就是 0，用户的 1 ETH 留在 Router 里。想记到用户名下，Vault 得提供 `depositFor(address user)` 并由 Router 把原始用户传进去；如果 Router 改成用 `delegatecall` 执行 Vault 的 `deposit()`，`msg.sender` 又变回用户，但改的是 Router 的 storage——同一段 Vault 代码，两种调用方式给出两个完全不同的结果。

## 为什么重要

调用上下文不是「更底层的小知识」，它直接决定你排障时往哪看、设计权限时怎么收口、读 trace 时能不能读懂。

### 它决定排障先看哪一层

- 交易 revert 但日志看不出原因：trace 的 `depth` 和 `CALL` / `DELEGATECALL` 边界会告诉你是哪一跳失败。
- 积分、余额记到了奇怪的地址：多半是 `msg.sender` 在中间层被路由器替换了。
- 明明传了 ETH，对方却认为收到 0：`msg.value` 没有显式转发，或者在 `delegatecall` 里看到了调用方那一帧的金额。
- 代理升级后「数据错位」：逻辑代码没问题，是 storage 的归属和布局没对齐。

### 它会改写权限设计

权限检查写 `require(msg.sender == owner)` 时，你要同时问：有没有可信的中间合约替用户调用？如果有，那中间合约是不是 owner？它在转发时有没有把用户身份一并传下去？这就是 ERC-2771 这类「可信转发器」模式要解决的问题，也是很多「看起来有权限，实际上谁都能借道调用」漏洞的根源。另一个极端是用 `tx.origin` 做鉴权——`tx.origin` 永远是原始 EOA，攻击者只要诱导用户调用自己的合约，再由攻击合约去调你的合约，`tx.origin` 就通过了，所以它不能用作授权依据。

### 它决定代理和升级是否安全

代理模式能成立，完全依赖 `delegatecall` 的上下文规则：用户调代理 → 代理 `delegatecall` 实现 → 跑的是实现代码，用的是代理的 storage、代理的地址、用户的 `msg.sender`。由此推出一连串工程约束：实现合约的 constructor 不会在升级时执行，要用 initializer；实现合约不能依赖 `address(this)` 是它自己；存储布局必须和代理对齐；`delegatecall` 目标不能由用户随意指定。

### 它让 `msg.value` 的会计逻辑暴露风险

`msg.value` 是「这一帧收到多少钱」，不是「每个子调用各收到多少钱」。在循环里转发 `msg.value`、在 multicall 里多次使用 `msg.value`、在 `delegatecall` 后仍然按 `msg.value` 记账，都会导致同一笔钱被重复计数，或者第二跳因为余额不足而 revert。

### 它改变你读 trace 的方式

没有上下文概念的人看 trace，只看到一串 `PUSH`、`CALL`、`SSTORE`；有上下文概念的人看 trace，会先找调用树：这一跳从谁到谁、用的 `CALL` 还是 `DELEGATECALL`、depth 是多少、哪一步把控制权交了出去、哪一步改写了 storage。后面卷六讲重入和 `delegatecall` 风险、卷九读代理源码，都会反复回到这张调用树。

## 核心机制

下面按「帧怎么产生 → 身份和金额怎么走 → 三种调用怎么选 → opcode 和 trace 怎么看 → 控制权交出去之后会怎样」的顺序拆开。

### 1. 一次外部调用就是压入一个新帧

EVM 是一台栈式机器，但它不是线性跑完一个函数再跑下一个，而是嵌套执行：当前帧遇到 `CALL`、`DELEGATECALL`、`STATICCALL`、`CREATE` 这类会产生子调用的指令时，会先把当前帧挂起，为新调用建立一个帧，等子帧返回后把结果放回当前帧，再继续往下跑。

`CALL` 指令从栈上取走七个参数：

```text
CALL(gas, to, value, argsOffset, argsSize, retOffset, retSize)
     │
     └─► 新帧：
           code          = to 地址上的 runtime code
           storage       = to 地址的 storage
           address(this) = to
           msg.sender    = 当前合约地址
           msg.value     = value
           calldata      = 当前内存 [argsOffset, argsOffset + argsSize)
```

如果 `to` 上没有代码，`CALL` 依然会成功返回 1，只是返回数据为空、什么也没执行（这个特性在下一章之前会反复咬人）。Solidity 里的 `other.foo(x)` 经过编译器处理后，本质上就是「把 `foo` 的选择器和参数编码进内存，再发一条 `CALL`」。

**工程含义**：你在 Solidity 里写的每一个跨合约调用，都会在 trace 里变成一层新的帧。看不懂高层行为时，先找帧的边界，再进到对应帧里看，比盯着源码猜快得多。

### 2. `msg.sender` 是直接调用者，不是原始用户

在没有中间合约时，交易由 EOA 签名发出，最外层帧的 `msg.sender` 就是这个 EOA。但只要 A 合约调用 B 合约，B 这一帧的 `msg.sender` 就变成 A 的地址；如果 A 用 `delegatecall` 执行 B 的代码，B 代码看到的 `msg.sender` 仍然是最初调用 A 的那个地址。`tx.origin` 则是另一个字段：它始终是发起整笔交易的 EOA，不随调用层级变化。

```solidity
contract Vault {
    address public owner;

    function emergencyWithdraw() external {
        require(msg.sender == owner, "not owner");
        // ...
    }
}
```

假设 `owner` 是用户 EOA，而调用路径是「用户 → Router → Vault」。Vault 里 `msg.sender` 是 Router，检查会失败；如果 `owner` 被设成了 Router，那么任何能驱动 Router 调到 `emergencyWithdraw` 的用户都会通过检查。`tx.origin == owner` 看似能认出原始用户，但它会被钓鱼合约利用，不能当授权条件。

**工程含义**：写权限检查时先画调用链，确认「直接调用者」是谁。需要跨层传递用户身份时，用显式的参数或可信转发器（校验转发器地址 + 追加原始 sender），不要依赖 `msg.sender` 自动保持为原始用户。

### 3. `msg.value` 属于当前帧，不会自动跟随

每一帧都有自己的 `callvalue`。`CALL` 带 `value` 参数时，EVM 从当前合约余额里扣掉这笔钱转给目标，目标帧的 `msg.value` 就是它；`CALL` 不带 value，目标帧的 `msg.value` 就是 0。`STATICCALL` 没有 value 参数，目标帧的 `msg.value` 恒为 0。`DELEGATECALL` 也没有 value 参数，而且不会改变当前帧的 `msg.value`——也就是说，实现代码读到的是代理这一帧收到的金额。

这带来两类常见问题：

```solidity
// 问题一：循环里反复转发同一个 msg.value
function batchPay(address[] calldata targets) external payable {
    for (uint256 i = 0; i < targets.length; i++) {
        IPayable(targets[i]).pay{value: msg.value}();
    }
}

// 问题二：multicall 里每个子调用都看到同一份 msg.value
function multicall(bytes[] calldata data) external payable {
    for (uint256 i = 0; i < data.length; i++) {
        (bool ok, ) = address(this).delegatecall(data[i]);
        require(ok, "subcall failed");
    }
}
```

第一段代码在 `targets.length > 1` 时，第二跳会因为合约余额不够而 revert（除非合约里恰好还剩钱）；第二段代码里，如果某个子函数用 `msg.value` 记账，多调几次就能把同一笔钱重复记成多份。正确做法是只在最外层确认一次 `msg.value`，循环里按明确的金额分配，或者用 `msg.value` 只做一次性的校验。

**工程含义**：把 `msg.value` 当成「函数参数」而不是「全局变量」。凡是 payable 函数里出现循环、批量转发、`delegatecall` 或 `address(this).call`，都要单独核对一次：这 1 ETH 到底被算了几次、被转给了谁。

### 4. 三种调用方式决定「谁的代码、谁的状态、谁的身份」

这是本章最该记住的一张表：

| 调用方式 | 执行的代码 | storage / `address(this)` | `msg.sender` | `msg.value` | 能否改状态 | 典型用途 |
|---|---|---|---|---|---|---|
| `CALL` | 目标地址的代码 | 目标地址 | 当前合约 | 由 value 参数决定 | 能 | 普通合约间调用、转 ETH |
| `DELEGATECALL` | 目标地址的代码 | **当前合约** | **保持当前帧不变** | **保持当前帧不变** | 能 | 代理、库合约 |
| `STATICCALL` | 目标地址的代码 | 目标地址 | 当前合约 | 恒为 0 | 不能，改状态即 revert | 只读查询、`view` 调用 |

三者调用语法都是低级调用形式：`target.call{value: v}(data)`、`target.delegatecall(data)`、`target.staticcall(data)`。看一个简化到只剩骨架的代理：

```solidity
// 简化版代理：只展示 delegatecall 的上下文效果，实际实现还要处理返回值与错误冒泡
fallback() external payable {
    address impl = implementation;                    // 从某个 slot 读到的实现地址
    (bool ok, ) = impl.delegatecall(msg.data);        // 代码是 impl 的，状态是代理的
    require(ok, "delegatecall failed");
}
```

用户调用代理的 `balanceOf(user)`：代理的 `fallback` 命中，`delegatecall` 进入实现的 `balanceOf`；这一帧里 `address(this)` 是代理、storage 是代理的、`msg.sender` 是用户。实现代码里如果写了 `address(this).balance` 或读取 storage，读到的都是代理的。库合约也是同理：`library` 的 `public` / `external` 函数在被链接调用时走 `delegatecall`，`internal` 函数则是直接内联进调用方字节码，不产生新帧。

**工程含义**：看到 `delegatecall`，先确认「代码是谁的」和「状态是谁的」；看到 `address(this)`，先确认当前是在代理里还是实现里；看到 `view` 函数被外部调用，理解编译器会用 `STATICCALL` 保证它改不了状态。

### 5. Opcode 按作用分类，trace 才读得动

不需要背完整 opcode 表，但要把它们分成几类，看到 trace 时才知道当前在干什么：

| 类别 | 代表指令 | 在 trace 里意味着什么 |
|---|---|---|
| 栈与算术 | `PUSH`、`POP`、`DUP`、`SWAP`、`ADD`、`MUL` | 正在算数或整理操作数 |
| 内存与 calldata | `MLOAD`、`MSTORE`、`CALLDATALOAD`、`CALLDATACOPY` | 正在读输入或准备调用数据 |
| 存储 | `SLOAD`、`SSTORE` | 正在读写持久化状态，`SSTORE` 往往很贵 |
| 环境与上下文 | `CALLER`、`CALLVALUE`、`ADDRESS`、`ORIGIN`、`GAS`、`CHAINID` | 正在读取当前帧的身份、金额或链信息 |
| 控制流 | `JUMP`、`JUMPI`、`JUMPDEST`、`RETURN`、`REVERT`、`STOP` | 正在分支、返回或失败退出 |
| 调用与创建 | `CALL`、`DELEGATECALL`、`STATICCALL`、`CREATE`、`CREATE2` | 正在跨上下文边界 |
| 日志 | `LOG0` 到 `LOG4` | 正在写事件日志 |

Solidity 里的 `msg.sender`、`msg.value`、`address(this)` 这些成员，最终就是 `CALLER`、`CALLVALUE`、`ADDRESS` 这几条指令。看一小段内联汇编就能对上：

```solidity
function whoAmI() external payable returns (address self, address caller_, uint256 value) {
    assembly {
        self := address()       // ADDRESS  opcode：当前执行地址
        caller_ := caller()     // CALLER   opcode：直接调用者
        value := callvalue()    // CALLVALUE opcode：本帧附带的 wei
    }
}
```

如果当前帧是代理用 `delegatecall` 进入的实现代码，这三个 opcode 返回的分别是代理地址、原始调用者、代理这一帧收到的金额——和 Solidity 成员完全一致。

**工程含义**：读 trace 时不要从第一条指令顺着抄，先按「调用边界、存储读写、revert 位置」三类事件扫一遍；需要确认身份和金额时，在对应帧里找 `CALLER`、`CALLVALUE`、`ADDRESS`，比在源码里猜更可靠。

### 6. 控制权交出去之后，上下文里的状态可能已经变了

一次外部调用不只切换了上下文，还把控制权交给了对方。对方可以在返回之前再次调用你，或者调用你信任的其他合约；等你回到自己的帧继续执行时，你以为没变的状态可能已经变了。重入漏洞的本质不是「EVM 有 bug」，而是「你在上下文切换前就假设了切换后世界不变」。

```solidity
mapping(address => uint256) public balance;

function withdraw() external {
    uint256 amount = balance[msg.sender];
    require(amount > 0, "empty");
    (bool ok, ) = msg.sender.call{value: amount}("");   // 控制权交出去
    require(ok, "send failed");
    balance[msg.sender] = 0;                            // 太晚：对方已在回调里再次 withdraw
}
```

如果 `msg.sender` 是一个合约，它的 `receive` 可以再次调用 `withdraw`。这时 `balance[msg.sender]` 还没被清零，第二笔提现照样通过。把清零挪到外部调用之前（先检查、再改状态、最后交互），这个循环就断了。另一方面，如果子调用 revert 了而调用方用低级调用接住，调用方自己已经完成的状态修改会保留，只有子帧的状态被撤销——回滚的边界是「帧」，不是「整笔交易」。

**工程含义**：任何外部调用前，先把「调用返回后还需要依赖的状态」改完或缓存好；同时明确失败边界：是让整笔交易 revert，还是接住失败继续走。这两件事都要求你知道当前帧是谁、子帧是谁。

## 工程判断

以后只要遇到跨合约调用、代理、权限或 trace，先按下面这套问题过一遍。

### 遇到外部调用，先问五句

1. **当前帧是谁的？** 执行的是谁的 code、读写的是谁的 storage、`address(this)` 是谁？
2. **`msg.sender` 是谁？** 是原始用户、中间合约，还是 `delegatecall` 保留下来的调用方？权限检查是否考虑了中间层？
3. **`msg.value` 记在哪一层？** 有没有显式转发？循环、multicall、`delegatecall` 里是否被重复使用？
4. **控制权什么时候交出去？** 交出前状态是否已经更新？对方是否能回调当前合约？
5. **失败会落到哪一层？** 子调用 revert 后，当前帧是继续、转发错误，还是整体回滚？

### 一张场景对照表

| 场景 | 代码 | storage | `msg.sender` | `msg.value` |
|---|---|---|---|---|
| 用户直接调 Vault | Vault | Vault | 用户 | 交易附带值 |
| 用户 → Router → Vault（`CALL` 转 value） | Vault | Vault | Router | Router 转发的值 |
| 用户 → Router → Vault（`CALL` 不转 value） | Vault | Vault | Router | 0 |
| 用户 → 代理 → 实现（`DELEGATECALL`） | 实现 | 代理 | 用户 | 用户给代理的值 |
| 合约调用库的 `public` 函数 | 库 | 调用方 | 调用方 | 调用方当前帧的值 |
| `view` 调用（`STATICCALL`） | 目标 | 目标（只读） | 调用方 | 0 |

### 三个危险信号

- 权限检查里出现 `tx.origin`：基本可以判定为有钓鱼风险，除非你非常清楚自己在做什么。
- payable 函数里出现循环转发 `msg.value`，或 `multicall` 内部用 `msg.value` 记账：同一笔钱会被重复计算。
- 外部调用之后才更新余额 / 状态，或 `delegatecall` 目标是用户可控地址：前者给重入留门，后者等于把当前合约的 storage 交给别人改。

### 最后：一个自检问题

读完这一章，你可以用这个问题检查自己是否真正抓住了「上下文」：

> **同样一段 `Vault.deposit()` 代码，分别被用户直接 `CALL`、被 Router `CALL`、被代理 `DELEGATECALL` 时，`msg.sender`、`msg.value`、`address(this)` 和改写的 storage 各是谁？**

能不看资料把三种情况都写对，你就已经握住了代理、重入和低级调用共同的底层线索。
