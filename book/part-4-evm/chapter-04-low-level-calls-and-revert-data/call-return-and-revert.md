# Call、返回值与回滚语义

## 先理解什么

写前端时，你调用一个接口通常是这样的：

```ts
const res = await fetch("/api/transfer", { method: "POST", body });
if (!res.ok) throw new Error(await res.text());
const data = await res.json();
```

成功就拿到解析好的 JSON，失败就抛异常；`try/catch` 能接住，错误信息里至少有状态码和文本。你默认「调用失败」会以异常的形式自动传到上层，也默认「对方是个服务」这件事是成立的。

Solidity 的高级接口调用看起来很像这种同步函数：

```solidity
token.transfer(to, amount);
```

失败就 revert，像抛异常；成功就继续往下跑。但这层语法糖把太多东西藏起来了。一旦你下到低级调用（`call` / `delegatecall` / `staticcall`），或者要写代理、路由器、适配层，摆在面前的是一组更原始的事实：

- 调用不会自动抛异常，而是返回一个 `bool`；你不检查，它就悄悄失败。
- 调用一个没有代码的地址，EVM 会认为「成功」。
- 成功只代表「这一帧没有 revert」，不代表业务成功（ERC20 可以返回 `false`）。
- 失败时可以带回一段原始字节，里面可能是 `Error(string)`、`Panic(uint256)`、自定义错误，或者干脆是空的。
- 失败时子调用里改过的状态会全部撤销，但已经花掉的 gas 不会退。

这一章的最小研究对象，就是**调用边界上往返的那几样东西**：成功标记、返回数据、回滚数据、状态回滚和错误传播。搞清它们，你才能判断一次外部调用到底是「成了」「失败了但被兜住」还是「失败了却被吞掉」。

### 先把几个词钉牢

**低级调用（Low-level Call）**：绕过 Solidity 的接口类型检查与 ABI 解码，直接向地址发起调用的写法，例如 `target.call{value: v, gas: g}(data)`。它存在是因为有些场景必须自己控制调用数据、附加金额、gas 或返回数据的处理；工程后果是灵活性归你，责任也归你——成功标记、返回长度、失败传播、目标是否有代码，全都要自己处理。

**返回数据（Return Data）**：被调用方正常结束（`RETURN` 或 `STOP`）时写回给调用方的原始字节，EVM 用 `RETURNDATASIZE` / `RETURNDATACOPY` 让它可见。它存在是因为调用边界必须能传回结果；工程后果是它只是字节，格式靠 ABI 约定——空字节、长度不够、类型不符都要在解码前检查，否则 `abi.decode` 会直接 revert。

**回滚数据（Revert Data）**：被调用方以 `REVERT` 结束时带回的原始字节，编码方式与返回数据相同，只是带着失败语义。它存在是为了让失败不止有「是/否」，还能携带原因；工程后果是它是排障和跨合约错误处理的核心信息，但在低级调用里默认不会自动往上传，需要你显式冒泡或解码。

**错误冒泡（Error Bubbling）**：把子调用失败时的原始回滚数据原样向外层继续 `revert` 的行为。它存在是因为多层调用里，最外层最需要知道最内层真正的失败原因；工程后果是代理、路由器和通用执行器必须做这件事，否则上层只能看到一句笼统的「调用失败」。

**静态调用（Staticcall）**：带「只读标记」的调用：在它的执行及其所有子调用里，任何修改状态的指令（`SSTORE`、`LOG`、`CREATE`、带 value 的 `CALL`、`SELFDESTRUCT` 等）都会导致 revert。它存在是为了从 EVM 层保证只读；工程后果是 `view` / `pure` 外部调用走的就是它，只读约束会沿调用链传播，别指望在 `staticcall` 里偷偷写状态。

### 先建立一个最小模型

```text
调用方（Frame A）
  │  准备 calldata（selector + 参数）
  │
  ├─ CALL / DELEGATECALL / STATICCALL ──────────────► 被调用方（Frame B）
  │                                                        │
  │                         ┌──────────────────────────────┴────────────────┐
  │                         ▼                                               ▼
  │                  正常结束（RETURN / STOP）                    异常结束（REVERT / 异常停机）
  │                  success = 1                                   success = 0
  │                  returndata = 返回字节                         returndata = revert 字节（可能为空）
  │                  B 的状态修改保留                               B 及其子调用的状态修改全部撤销
  │                         │                                               │
  │                         └───────────────────┬───────────────────────────┘
  ▼                                             ▼
调用方继续执行：拿到 (success, returndata)，自行决定
  ① require(success)           → 失败时用新错误覆盖原始原因
  ② 原样 revert(returndata)    → 错误冒泡，外层看到真实原因
  ③ 解码并处理 / try-catch     → 接住失败，继续走别的逻辑
  ④ 什么都不做                 → 失败被吞掉（最常见的事故来源）
```

这张图最重要的两个分离：**成功标记与业务结果分离**，**状态回滚与 gas 消耗分离**。EVM 只管执行语义，不管你的业务语义；而回滚只撤销状态，不退已经烧掉的 gas。

### 一个具体的例子

```solidity
function safeTransfer(address token, address to, uint256 amount) internal {
    (bool ok, bytes memory data) = token.call(
        abi.encodeWithSelector(IERC20.transfer.selector, to, amount)
    );
    if (!ok) {
        assembly {
            revert(add(data, 32), mload(data))   // 把原始 revert data 原样冒泡
        }
    }
    require(data.length == 0 || abi.decode(data, (bool)), "transfer failed");
}
```

这 10 行把本章三件事串起来了：`token.call(...)` 返回 `ok` 和原始 `data`；`!ok` 时用 `revert(add(data, 32), mload(data))` 把子调用的回滚数据原样抛给上层；`ok` 为真时仍要检查业务返回值——有些 ERC20 不返回任何字节（`data.length == 0`，视为成功），有些返回 32 字节的 `false`，这两种都不能混为一谈。

## 为什么重要

低级调用的返回值与回滚语义，是代理、路由器、批量执行器、跨链桥适配层绕不开的东西。理解得准不准，直接体现在下面几类工程结果上。

### 它决定「失败」会不会被看见

`(bool ok, ) = target.call(data);` 之后不检查 `ok`，是真实项目里反复出现的事故源。典型例子是一笔转账调用其实 revert 了，但外层合约继续执行并给用户记了「已支付」；或者批量调用里某一项失败，整批却返回成功。EVM 不会替你把 `false` 变成异常。

### 它决定排障时能看到多少信息

高层调用失败时，Solidity 会把回滚数据原样带回，你还能看到自定义错误；但一旦经过低级调用，如果你写的是 `require(ok, "failed")`，原始的 `InsufficientBalance()` 或 `Panic(0x11)` 就被替换成了一句模糊的字符串。错误冒泡不是「写得更优雅」，而是决定你在区块浏览器、trace 和告警里有没有足够的诊断信息。

### 它决定代币和外部合约的兼容性

真实世界的 ERC20 并不整齐：有的返回 `bool`，有的什么都不返回，有的用 `false` 而不是 revert 表示失败。只认 `bool` 的高层接口会在「无返回值代币」上解码失败；只看 `ok` 不看返回值会把失败当成功。低级调用加显式的长度与返回值检查，是 SafeERC20 这类库存在的原因。

### 它决定静态约束和状态安全

`staticcall` 的只读限制会沿着调用链传播，这既是 `view` 调用的安全保障，也是某些「读接口里套了写操作」突然失败的原因。反过来，`delegatecall` 进入的代码拥有当前合约的全部写权限，返回值与回滚数据却按被调用代码的语义走，这类边界是代理审计的重点。

### 它决定 gas 风险的上限

一次失败的低级调用不会退 gas；更隐蔽的是「返回炸弹」：对方返回一段极大的字节，若你把它整段拷进内存，内存扩展和拷贝的 gas 可能直接把调用方拖到 OOG。理解返回数据是拷贝到调用方内存的，你才会在有不可信调用对象时给返回数据设上限。

## 核心机制

下面从「结果长什么样」出发，依次看三种低级调用、返回数据的搬运、回滚数据的编码、错误的传播方式，以及回滚的边界。

### 1. 低级调用返回的是协议结果，不是业务结论

低级调用给调用方的第一样东西是 `success` 布尔值，第二样是原始字节。`success == true` 的含义只有一个：EVM 执行完了这一帧，没有发生 revert 或异常停机。它不保证：

- 目标地址上有代码（调用 EOA 或空地址也会成功返回 `true`）；
- 对方真的完成了业务语义（ERC20 可以返回 `false`）；
- 返回数据符合你的预期（可能是空的、短的、格式错的）。

```solidity
address empty = address(0x1111);  // 没有代码的地址
(bool ok, bytes memory data) = empty.call(abi.encodeWithSelector(IERC20.transfer.selector, to, 1));
// ok == true，data.length == 0，但实际上什么也没发生
```

对比之下，Solidity 高级调用（`IERC20(token).transfer(to, 1)`）会由编译器在调用前后插入检查：先确认目标有代码（用 `EXTCODESIZE` 类比），再把返回数据按 ABI 解码，不符合就 revert。低级调用把这些「护栏」全拆掉了。

**工程含义**：低级调用之后，至少要做三件事里的必要项：检查 `ok`；在需要时确认目标有代码；按业务接口检查并解码返回数据。不要把 `ok` 直接当成「业务成功」。

### 2. `call`、`delegatecall`、`staticcall` 的能力和限制不同

三种低级调用格式相近，语义差别很大：

| 能力 | `CALL` | `DELEGATECALL` | `STATICCALL` |
|---|---|---|---|
| 指定 `value` 转 ETH | 可以 | 不可以 | 不可以 |
| 执行的代码 | 目标地址的代码 | 目标地址的代码 | 目标地址的代码 |
| storage / `address(this)` | 目标地址 | **当前合约** | 目标地址 |
| `msg.sender` | 当前合约 | 保持当前帧 | 当前合约 |
| 被调用方看到的 `msg.value` | 你转的值 | 保持当前帧 | 0 |
| 能否修改状态 | 能 | 能 | **不能**，触发即 revert |

`staticcall` 的只读标记会传播：A 用 `staticcall` 调 B，B 再用 `delegatecall` 或 `call` 调 C，C 仍然处在静态上下文里，一写状态就 revert。这正是 Solidity 编译器给 `view` / `pure` 外部调用生成 `STATICCALL` 的原因，也意味着一个接口标成 `view` 却内部调了会写状态的函数时，调用会失败。

**工程含义**：查询用 `staticcall`，普通交互用 `call`，代理和库用 `delegatecall`。看到 `delegatecall` 时要记住它继承了当前帧的 `msg.value` 和 `msg.sender`，所以代理收到的 ETH 和用户身份会原封不动地出现在实现代码里。

### 3. 返回数据先进入返回数据缓冲区，再被你拷贝

EVM 在每个调用帧里维护一个「最近一次子调用的返回数据」缓冲区。子调用结束时，它的返回字节被放进这个缓冲区；调用方用 `RETURNDATASIZE` 查长度，用 `RETURNDATACOPY` 拷到自己的内存里。Solidity 的 `(bool ok, bytes memory data)` 会自动完成「分配内存 + 拷贝 + 包装成 bytes」。

拿到 `bytes` 之后才轮到 ABI 解码：

```solidity
(bool ok, bytes memory data) = oracle.staticcall(
    abi.encodeWithSelector(IOracle.latest.selector)
);
require(ok && data.length >= 32, "bad return");
uint256 price = abi.decode(data, (uint256));
```

这段代码里两个检查都不能省：`ok` 保证调用没失败；`data.length >= 32` 保证解码不会因为数据太短而 revert。Solidity 的 `abi.decode` 对长度不够、偏移越界、布尔值非法等情况都会直接 revert，所以不要对不可信来源的返回数据「先解了再说」。

还有一个容易被忽略的成本：拷贝返回数据要按大小付内存扩展和拷贝 gas。如果对方是恶意的或不可信的，它可以返回一段极大的字节，让调用方在拷贝时耗尽 gas——这就是「返回炸弹」。处理不可信调用时，可以先用汇编读 `returndatasize()`，只拷你需要的前几个字，或者在调用方一侧给返回大小设上限。

**工程含义**：返回数据是「原始字节 + 你的解码」。先检查 `ok` 和长度，再解码；对不可信目标，别无条件把全部返回数据拷进内存。

### 4. 回滚数据有约定格式，也有「什么都没有」的情况

`REVERT` 可以带任意字节，Solidity 生态里常见三种：

| 来源 | 选择器 / 结构 | 典型场景 |
|---|---|---|
| `Error(string)` | `0x08c379a0` + ABI 编码的字符串 | `require(cond, "reason")`、`revert("reason")` |
| `Panic(uint256)` | `0x4e487b71` + 32 字节错误码 | 算术溢出（`0x11`）、除零（`0x12`）、数组越界（`0x32`）、`assert` 失败（`0x01`） |
| 自定义错误（Custom Error） | 错误签名 Keccak 哈希的前 4 字节 + ABI 编码的参数 | `error InsufficientBalance(uint256 have, uint256 need); revert InsufficientBalance(...)` |
| 空数据 | 长度为 0 | `revert()`、部署失败、某些预编译或外部合约的异常停机 |

自定义错误比字符串便宜：不需要在运行时拼接和存储字符串，而且参数是结构化的，前端和测试能直接按 ABI 解码。`Panic` 和空数据则经常出现在「没写 `require` 字符串」或「gas 耗尽」的场景里——这时候能看的就是错误码或 trace，而不是原因文本。

`try/catch` 可以把外部调用的失败分成几类接住：

```solidity
try IToken(token).transfer(to, amount) returns (bool ok) {
    require(ok, "transfer returned false");
} catch Error(string memory reason) {
    revert(reason);                       // 按字符串原因重新抛出
} catch (bytes memory lowLevelData) {
    assembly { revert(add(lowLevelData, 32), mload(lowLevelData)) }
}
```

注意 `try/catch` 只作用于外部调用和合约创建；同一个合约内部函数 revert 是抓不住的，返回数据解码失败也不是子调用的回滚，需要自己在调用前检查长度。

**工程含义**：保留原始回滚数据，比重新拼一句 `"transfer failed"` 更有价值。接住失败时，按 `Error`、`Panic`、自定义错误、空数据分别处理，前端和排障工具才能还原现场。

### 5. 失败不会自动冒泡，冒泡要自己写

在低级调用里，子调用失败只是返回 `ok == false`，调用方会继续往下执行。想让它变成「整笔交易失败」，你必须显式 revert。这里有三种常见写法，效果完全不同：

```solidity
// 写法 A：吞掉失败，继续执行（危险）
(bool ok, ) = target.call(data);
// 这里不检查 ok，后续照常执行

// 写法 B：失败但丢掉原因
require(ok, "call failed");

// 写法 C：原样冒泡子调用的 revert data
if (!ok) {
    assembly {
        revert(add(data, 32), mload(data))
    }
}
```

`require(ok, "call failed")` 不是错的，但它把原本可能是 `InsufficientBalance(10, 20)` 的信息压成了一句字符串。代理、路由器、批量执行器这类「中间层」应该用写法 C；只有在你明确要改变错误语义（比如把底层错误映射成面向用户的统一错误）时，才用写法 B。

如果调用目标没有代码，`ok` 会是 `true`，冒泡逻辑也不会触发。所以中间层在「必须调到合约」的场景里，还应在调用前确认目标有代码，或者调用后检查返回长度是否满足接口。

**工程含义**：每一处低级调用都要明确选择：失败是中断整笔交易、向上冒泡、还是被接住继续。没有选择，就等于选了「吞掉」。

### 6. 回滚有边界：状态按帧撤销，gas 照扣

回滚不是「时间倒流」。发生 revert 时，EVM 撤销当前帧及其所有子帧里的状态修改：storage 写入、余额转移、日志、新合约创建、临时存储等都会回到这一帧开始前的样子。但有两件事不会撤销：

- **已经消耗的 gas**：执行过的指令、访问过的槽、扩展过的内存都照价收费。
- **调用方在子调用之前完成、且没有被回滚的修改**：如果子调用失败被调用方接住，调用方自己的状态修改仍然保留；只有调用方之后也 revert，才会把调用方这一层一起撤掉。

```solidity
mapping(address => uint256) public stage;

function step(address target) external {
    stage[msg.sender] = 1;                     // 调用方状态
    (bool ok, ) = target.call("");             // 子调用失败
    if (!ok) return;                           // 接住：stage 仍然是 1
    // 若这里 revert，stage 的修改会和子调用一起被撤销
}
```

gas 还有一层细节：EVM 转发给子调用的 gas 最多是当前剩余 gas 的 63/64（EIP-150），调用方会保留约 1/64 作为失败后的处理空间。如果不显式指定 `gas` 参数，对方即使故意耗尽转过去的 gas 再 revert，调用方通常还剩一点 gas 可以收尾；如果指定了过大的 gas，仍要算清楚总共能烧多少。

**工程含义**：写「失败了就继续」的分支前，先确认调用方已经写入的状态是否真的应该保留；不要把「子调用失败」当成「整笔交易白做」，也不要把「revert」当成「gas 退还」。预算 gas 时，要把失败路径的消耗也算进去。

## 工程判断

看到任何外部调用，不管高层还是低级，都可以按下面这套检查过一遍。

### 低级调用的四查清单

1. **调用类型选对了吗？** 普通交互 `call`、代理/库 `delegatecall`、只读 `staticcall`；有没有在只读路径里意外触发状态写入？
2. **`success` 检查了吗？** 没检查的调用，失败后代码会继续跑；对「必须调到合约」的场景，还检查了目标有代码吗？
3. **返回数据检查了吗？** 长度够不够？返回值是 `true` / `false` / 空？`abi.decode` 之前有没有长度保护？对不可信目标有没有限制拷贝量？
4. **失败怎么处理？** 吞掉、换成笼统字符串、原样冒泡，还是 `try/catch` 后分支处理？有没有把最内层的错误信息保留下来？

### 不同场景的处理表

| 场景 | 推荐写法 | 关键原因 |
|---|---|---|
| 调用标准或非标准 ERC20 | 低级 `call` + 检查 `ok` + 接受 0 或 32 字节返回 + `false` 视为失败 | 兼容无返回值代币和返回 `false` 的代币 |
| 代理 / 路由器转发 | `delegatecall` / `call` 后成功返回原数据，失败原样 `revert` | 保留上层调用语义和真实错误 |
| 只读查询 | `staticcall` + 检查 `ok` 和长度 + 解码 | 防状态修改，防解码时 panic |
| 可选的外部调用 | `try/catch` 或低级调用后分支 | 允许局部失败，不拖垮整笔交易 |
| 给合约转 ETH | `call{value: v}("")` + 先改状态再调用 + 检查 `ok` | 避免 2300 gas 限制导致智能钱包收款失败，避免重入 |
| 把 ETH 转给未知地址 | 同样用 `call`，但不要依赖 `transfer` / `send` 的固定 gas | `transfer` / `send` 只给 2300 gas，接收方稍复杂就失败 |

### 三个常见误区

- **「调用没 revert 就说明成功了。」** 调用空地址成功、代币返回 `false` 也算成功标记，业务是否完成要自己判断。
- **「失败就失败了，反正状态都回滚。」** 状态是回滚了，gas 不退；而且如果失败在子帧、调用方接住了，调用方自己的状态还在。
- **「返回数据按接口写就能解。」** 外部合约不受你的接口约束；长度、格式、返回炸弹都要在边界上防。

### 最后：一个自检问题

读完这一章，你可以用这个问题检查自己是否真的掌握了调用边界：

> **一个路由器用 `call` 调目标合约，目标 revert 并带回 `InsufficientBalance(10, 20)`，但路由器写成 `require(ok, "failed")`。前端最终会看到什么？把这段代码改成原样冒泡，需要改哪几行？**

能把「原始失败信息在哪一段被丢掉、怎样用 `returndata` 接回来」讲清楚，你在代理、适配层和安全审计里就不会再被调用边界绊倒。
