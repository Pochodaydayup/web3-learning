# 从函数签名到运行时代码入口

> **时效注记（2026-12）**：运行时代码 24 KiB 上限目前仍适用于主网（Osaka）；Glamsterdam 计划以 EIP-7954 提高到 64 KiB（initcode 48 KiB → 128 KiB），尚未上主网。详见第 6 章与 [2026 版时效注记](/appendix/version-notes)。


## 先理解什么

写前端时，你调用合约函数的方式大概是这样的：

```ts
await walletClient.writeContract({
  address: token,
  abi: erc20Abi,
  functionName: "transfer",
  args: [to, amount],
});
```

你写的是函数名和参数，`viem` 或 `ethers` 根据 ABI 帮你把这次调用编码成一串 `0x...` 数据，再塞进交易的 `data` 字段。整个过程里，「函数名」看起来是链上能直接理解的东西——毕竟 RPC、区块浏览器、错误提示都在用名字。

但 EVM 上根本没有函数名。一个合约收到的只是一串字节；它不知道 `transfer` 是什么，也不知道 ABI 是什么。Solidity 编译器在生成运行时代码时，会把这串字节的**前 4 个字节**拿去和一张硬编码的比较表对照，命中就跳到对应的函数体，没命中就走 `fallback` 或直接 revert。这张比较表和它背后的跳转逻辑，就是**分发器（Dispatcher）**。

所以这里有几层直觉会失效：

- 函数名不在 EVM 的“知识”里，链上只认函数签名哈希出来的 4 个字节。
- ABI 不是链上数据，只是调用方和合约之间的一份约定；你换了 ABI 版本，链上合约不会知道。
- 你部署时发出去的字节码，和部署完成后地址上真正留下的字节码，是两段不同的东西。
- 同一个函数调用，可能在代理合约的 `fallback` 里被原样转发，最后才在实现合约的分发器里被命中。

这一章的最小研究对象是一条编译后的链路：**函数签名 → 选择器 → calldata → 运行时代码里的分发器 → 函数体**。你不需要成为字节码专家，但要能沿着这条链路，把一次调用从哪里来、怎么被路由、为什么失败讲清楚。

### 先把几个词钉牢

**选择器（Selector）**：函数签名字符串的 Keccak-256 哈希的前 4 个字节，例如 `transfer(address,uint256)` 的选择器是 `0xa9059cbb`。它存在是因为链上要用尽量短的固定长度标识来区分函数；工程后果是它是 calldata 的前 4 个字节，几乎所有的「为什么调到了这个函数 / 为什么没调到」问题，最后都要回到选择器是否正确。

**函数签名（Function Signature）**：函数名加参数类型的规范字符串，例如 `transfer(address,uint256)`，不含空格、不含返回值、不含参数名。它存在是因为它是选择器的唯一输入；工程后果是签名字符串写法必须严格规范——`uint` 要写成 `uint256`，struct 要写成 `(类型1,类型2)`，写错一个字符，算出来的选择器就完全不同。

**ABI 编码（ABI Encoding）**：把函数选择器和参数按固定规则排成字节的格式。它存在是因为 EVM 只传字节，调用方和被调用方需要一个统一的“打包和拆包”规范；工程后果是参数类型、顺序、动态类型的偏移量任何一处不一致，合约要么调错函数，要么解码出错误参数，要么直接 revert。

**字节码（Bytecode）**：EVM 实际执行的字节序列，是 Solidity 源码经过编译后的产物。它存在是因为 EVM 不认识 Solidity，只认识操作码；工程后果是同一个合约有两段字节码——部署时的创建字节码和链上长期存在的运行时代码，读代码、查 gas、核对验证结果时不能混为一谈。

**分发器（Dispatcher）**：运行时代码开头那段“读 selector、逐个比较、命中就跳转”的逻辑。它存在是因为一个合约地址要服务多个函数；工程后果是理解它就理解了函数入口、`fallback`、`receive` 和代理转发的汇合点，看 trace 或反编译结果时第一眼就能找到“这次调用落到了哪”。

### 先建立一个最小模型

```text
源码阶段                         编译产物阶段                      链上运行阶段
──────────                      ──────────────                    ──────────────

function transfer(              creation bytecode                 部署交易 data =
  address to, uint256 amount)     ├─ init code                   creation bytecode
        │                         │   ├─ 构造逻辑                       │
        │ 函数名 + 参数类型         │   └─ 把 runtime 拷进内存并 RETURN    ▼
        ▼                         └─ runtime bytecode              地址上存 runtime
"transfer(address,uint256)"            └─ 存入合约地址                  │
        │ Keccak-256                                                  ▼
        ▼                         调用方构造 calldata：            收到 calldata
取前 4 字节                       [4 字节 selector][参数 ABI 编码]       │
        ▼                                  │                         ▼
  0xa9059cbb ──────────────────────────────┘                  分发器：取前 4 字节
                                                                  │
                                        ┌─────────────────────────┼─────────────────────────┐
                                        ▼                         ▼                         ▼
                                  命中 selector              未命中且有空 fallback      未命中且无 fallback
                                  跳进对应函数体              进入 fallback               revert
```

这条链路里有两个容易混在一起的「入口」：**部署入口**（一次创建交易，init code 执行后产出 runtime）和**调用入口**（每次调用，runtime 里的分发器按 selector 分流）。搞清楚自己现在看的是哪一段字节码，是读懂所有后续材料的前提。

### 一个具体的例子

前端调用 `transfer(0x5B38Da6a701c568545dCfcB03FcB875f56beddC4, 100)` 时，交易的 `data` 会是这样：

```text
0xa9059cbb                                                       ← selector：4 字节
0000000000000000000000005b38da6a701c568545dcfcb03fcb875f56beddc4  ← to：左补零到 32 字节
0000000000000000000000000000000000000000000000000000000000000064  ← amount = 100（0x64）
```

合约收到这 68 个字节后，运行时代码开头大致做这些事：

```text
PUSH1 0x00
CALLDATALOAD        // 读 calldata 前 32 字节（不足部分补 0）
PUSH1 0xe0
SHR                 // 右移 224 位，取高 4 字节 → 0xa9059cbb
DUP1
PUSH4 0xa9059cbb
EQ                  // 等于 transfer 的选择器吗？
PUSH2 0x00a0
JUMPI               // 是：跳到 transfer 的函数体
...                 // 继续比较其他函数
PUSH1 0x00 DUP1 REVERT   // 都不匹配且没有 fallback：空数据 revert
```

现代 Solidity 编译器生成的分发器会做额外的安全检查（比如 calldata 长度、非 payable 函数的 `msg.value` 检查），但骨架就是上面这样：**取 4 字节、比较、跳转、否则失败**。

## 为什么重要

这层理解直接把「前端能调通」和「我知道它为什么能调通、为什么挂了」连了起来。

### 它决定你能不能定位「调用失败」的根因

钱包、脚本、区块浏览器调用失败，最常见的几类原因都在这条链路上：ABI 过期导致编码错误、签名字符串类型写错、调用了代理地址却用实现合约的 ABI、目标函数根本不接受 ETH（非 payable）、selector 命中不到走了 fallback 或 revert。知道分发器怎么工作，你会先去看 `data` 的前 4 个字节，而不是盲猜合约逻辑。

### 它决定你读代理和升级合约的方式

代理合约的 `fallback` 会把 `msg.data` 原样 `delegatecall` 给实现合约，实现合约的分发器再按同一个 selector 分流。理解这一点，你才知道为什么「代理合约的 ABI 应该用实现的 ABI」、为什么实现合约新增函数不需要改代理、为什么管理员函数和业务函数可能出现选择器冲突。透明代理、UUPS、Beacon Proxy 的差异，都要先在这层入口分发上讲清楚。

### 它决定你能不能读字节码和反编译结果

区块浏览器上的「Contract」页、Foundry 的 `cast code`、安全审计里的反编译输出，展示的都是运行时代码。你会看到一堆 `PUSH4`、`EQ`、`JUMPI`——如果不知道那是分发器，会觉得像天书；一旦知道，就能顺手提取出合约支持的所有函数选择器，再和源码、ABI 对照。

### 它决定你理解 gas 和 calldata 成本的方式

调用参数最终都会变成 calldata 字节，交易里的每个字节都要付费（零字节和非零字节单价不同，具体价格随升级调整）。参数用 `uint256` 还是 `uint8`、动态数组怎么编码、要不要把多个调用打包，都会改变 calldata 大小。理解 ABI 编码的头尾布局，才知道 gas 花在了哪。

### 它决定你能识别选择器碰撞与入口劫持风险

4 个字节只有 32 位，函数一多就有碰撞的可能；Solidity 编译器会在同一合约内检测冲突，但代理管理员函数与实现合约函数之间、不同合约之间的选择器冲突，需要工程师自己留意。著名的 Parity 多签事件就与 `delegatecall` 入口和函数选择器有关——入口层的设计失误，后果远大于普通逻辑 bug。

## 核心机制

下面按「签名 → 编码 → 字节码 → 分发器 → fallback/代理 → 工具映射」的顺序把链路走完。

### 1. 函数签名是链上唯一能识别的「名字」

Solidity 编译时，会选择器定义为「规范签名字符串的 Keccak-256 哈希取前 4 个字节」。规范签名由函数名和参数类型的规范写法拼成，规则可以概括为：

- 只写函数名和**参数类型**，不写参数名、不写 `memory` / `calldata`、不写 `payable`、不写返回值；
- 使用规范类型名：`uint` 写成 `uint256`，`int` 写成 `int256`，`byte` 写成 `bytes1`；
- 枚举按 `uint8`，合约类型按 `address`，struct 展开成 `(类型1,类型2)`；
- 数组写成 `T[]` 或 `T[固定长度]`。

```solidity
bytes4 s1 = bytes4(keccak256("transfer(address,uint256)"));  // 0xa9059cbb
bytes4 s2 = this.transfer.selector;                          // 同一个值
bytes4 s3 = IERC20.transfer.selector;                        // 接口上取，不必手写字符串
```

常见的坑是把 `uint` 写成签名里的 `uint`：`keccak256("transfer(address,uint)")` 算出来的不是 `0xa9059cbb`。重载函数（`foo(uint256)` 和 `foo(address)`）的选择器不同，所以能被区分；但函数名相同、参数类型也相同、只有返回值不同的两个函数无法在 Solidity 里共存——返回值根本不参与选择器计算。

4 字节意味着 2³² 种可能，函数足够多时理论上会碰撞（按生日悖论，大约几万个签名量级就有一定概率）。Solidity 编译器会对同一合约内继承来的函数做选择器冲突检查并报错；跨合约或代理/实现之间不会自动检查，需要人为规避。

**工程含义**：前端、脚本、低级调用里，能用 `.selector` 就用编译期生成的，不要手抄字符串；跨语言计算选择器时，务必用规范签名并验证（比如 `cast sig "transfer(address,uint256)"`）。

### 2. ABI 编码把参数排成规范字节

一次函数调用的 calldata = **4 字节选择器 + 参数的 ABI 编码**。参数编码采用「头尾布局」：

- 静态类型（`uint256`、`address`、`bool`、`bytes32` 等基础类型，以及由它们构成的定长数组、静态 struct）直接内联在“头部”，每个基础字占 32 字节；
- 动态类型（`string`、`bytes`、`T[]`、带动态成员的 struct 等）在头部先放一个 32 字节的**偏移量**（相对于参数区起点），真正的「长度 + 内容」放在尾部，内容按 32 字节补齐；
- `address` 左补零到 32 字节；`bool` 是 0 或 1；整数按大端补码补齐。

例如 `setName(string)` 传入 `"hi"`，calldata 的结构是：

```text
selector（4 字节） | 偏移量 0x20（32 字节） | 长度 2（32 字节） | "hi" 补齐到 32 字节
```

Solidity 提供了几个容易混淆的编码函数：

```solidity
abi.encode(a, b);                       // 纯参数 ABI 编码，不带 selector
abi.encodeWithSelector(sel, a, b);      // 4 字节 selector + 参数编码（构造 calldata 的正确方式）
abi.encodeWithSignature("f(uint256)", a); // 运行时算签名哈希，拼写错误只能在运行时发现
abi.encodeCall(IFoo.f, (a, b));         // 编译期检查类型和签名（0.8.11+）
abi.encodePacked(a, b);                 // 不是 ABI 编码！紧凑拼接，动态类型可能产生歧义
```

`abi.encodePacked` 常用于拼哈希原像或短字节串，但**不能**用来构造带动态参数的函数 calldata：`encodePacked("ab", "c")` 和 `encodePacked("a", "bc")` 结果相同，这对哈希和编码都是隐患。

**工程含义**：调试时把交易的 `data` 按「前 4 字节 + 后面每 32 字节一组」拆开看，通常一眼就能确认 selector 和静态参数对不对；动态参数则要看偏移量和长度是否落在合理范围。

### 3. 部署字节码与运行时代码是两段不同的字节

编译一个合约，你会得到至少两种字节码：

- **创建字节码（creation / deployment bytecode）**：部署交易 `data` 里带的那一段。它包含 init code（构造函数逻辑、状态初始化）以及被嵌在后面的运行时代码。部署时交易会把这整段字节码当作执行的 code；构造参数在部署时 ABI 编码后**追加在创建字节码末尾**，由 init code 从自身 code 里读出来。
- **运行时代码（runtime / deployed bytecode）**：init code 执行到最后，把运行时代码从自身 code 里 `CODECOPY` 到内存，再 `RETURN` 出去；EVM 把这段返回值存到新地址的 code 里。之后所有调用面对的都是它。

用 Foundry 对比最直观：

```bash
forge inspect Counter bytecode          # 创建字节码（含 constructor 逻辑和 runtime）
forge inspect Counter deployedBytecode  # 运行时代码（链上地址真正保存的那段）
cast code <合约地址>                     # 从链上读回来的也是运行时代码
```

运行时代码末尾通常还带一段 CBOR 编码的元数据（solc 版本、IPFS 或 bzzr 哈希等）。它参与 `code.length` 和 `codehash` 的计算，但不参与执行；不同编译设置、不同源码都会让它变化。还有一类特殊情况：`immutable` 变量在部署时会被写进运行时代码，因此同一份源码、不同 immutable 值的两个实例，运行时代码和 `codehash` 也会不同。

**工程含义**：核对区块浏览器上的验证结果、比较两个地址的代码哈希、排查 `code.length` 超限（运行时代码上限 24 KB，EIP-170）时，要明确自己在看创建字节码还是运行时代码；部署 `data` 太长，也可能是构造参数或 init code 本身超限。

### 4. 运行时的第一件事是分发：按 selector 跳转

任何一次进入合约的运行时代码，第一件正事都是读 calldata 的前 4 个字节，和所有函数的选择器逐一比较。现代编译器生成的骨架前面已经看过，这里补上几个工程细节：

- **读取方式**：`CALLDATALOAD` 从某个偏移读 32 字节，越界部分补 0；把读到的 32 字节右移 224 位（`SHR`，早期编译器用 `DIV` 等价实现）就得到高 4 字节。
- **calldata 太短**：`msg.data` 不足 4 字节时，现代 Solidity 分发器会先判断长度并跳到 fallback（或直接 revert），不会把补齐出来的 0 当成选择器去匹配。
- **都匹配不上**：如果合约定义了 `fallback()`，就进入它；否则 revert（现代编译器通常用空数据 revert）。
- **`msg.value` 检查**：非 `payable` 的函数入口会检查 `callvalue == 0`，带了 ETH 就直接 revert。这也是「明明函数存在，为什么一转账就失败」的常见原因。
- **空 calldata**：如果合约定义了 `receive()`，空 calldata 会进入 `receive`；没有 `receive` 时，空 calldata 也走 `fallback`（如果有）。

`fallback` 和 `receive` 的形态在 Solidity 里是固定的：

```solidity
receive() external payable { /* 空 calldata 时触发，必须 payable、无参数无返回值 */ }
fallback() external payable { /* selector 不匹配时触发；可以 non-payable，也可以带 bytes 参数和返回值 */ }
```

**工程含义**：合约收到 calldata 后不是「按函数名直达」，而是「先比较再跳转」。看 trace 时，分发器里大量 `PUSH4` + `EQ` + `JUMPI` 就是在做这件事；命中后跳转到的位置，就是对应函数体的入口。

### 5. Fallback 和代理把分发器延伸到了合约之外

代理合约自己不实现业务，它的运行时代码里通常只有一小段分发器和一堆管理函数（升级、管理员转移），其余所有调用都落进 `fallback`，然后把收到的 `msg.data` **原封不动**地 `delegatecall` 给实现合约：

```solidity
fallback() external payable {
    address impl = _implementation();              // 从 EIP-1967 槽读取
    assembly {
        calldatacopy(0, 0, calldatasize())
        let ok := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
        returndatacopy(0, 0, returndatasize())
        switch ok
        case 0 { revert(0, returndatasize()) }
        default { return(0, returndatasize()) }
    }
}
```

用户调代理的 `transfer(address,uint256)`：代理的分发器发现没有自己的函数匹配，走 `fallback`；`msg.data` 被原样转发给实现；实现的分发器读到同一个 selector，跳进实现的 `transfer`。整条链路上 selector 没有变，所以**用户侧应该用实现合约的 ABI 去调代理地址**。

这也解释了两个现象：

- **代理解析工具需要实现地址**：区块浏览器上的 Read/Write Contract、`cast call` 的 ABI 选择，如果只看代理字节码，只能看到代理自己的几个函数；必须解析实现地址（EIP-1967 槽）后使用实现的 ABI。
- **函数选择器冲突**：如果代理的管理函数和实现合约的某个业务函数碰巧用了同一个 selector，那么用户调用这个业务函数会被代理自己的分发器截走。透明代理通过「管理员调用才走管理函数」来规避，UUPS/Beacon 则改变升级入口的位置。

**工程含义**：遇到「函数在实现合约里有，但调代理就是不对」时，先检查三件事：代理有没有自己的同名 selector、ABI 是不是实现的 ABI、`fallback` 是否正确转发 calldata 和返回数据。

### 6. 在源码、ABI、字节码之间建立映射

日常排查时，这三层材料可以互相印证：

| 你想知道什么 | 看哪里 | 常用工具 |
|---|---|---|
| 函数的选择器 | 源码接口 / 签名 | `cast sig "transfer(address,uint256)"`、`IERC20.transfer.selector` |
| 选择器对应哪个函数 | 4 字节数据库 | `cast 4byte 0xa9059cbb` |
| 合约支持哪些函数 | ABI 或运行时代码 | `forge inspect Counter methods`、`cast selectors <bytecode>` |
| 链上地址实际跑的代码 | 运行时代码 | `cast code <addr>`、Etherscan 的 Contract 页 |
| 这次交易调的是哪个函数 | trace 的 calldata 前 4 字节 | `cast run <txhash>`、调试器 |
| 代理背后是谁 | 代理字节码 / 存储槽 | EIP-1967 槽、`cast storage`、区块浏览器类似实现提示 |

再看一段 Solidity：`msg.sig` 就是当前 calldata 的前 4 个字节。如果 `fallback` 想按选择器手动分流，可以这样写：

```solidity
fallback() external payable {
    if (msg.sig == this.deposit.selector) {
        _deposit();
    } else {
        revert("unknown selector");
    }
}
```

**工程含义**：不要只盯着一个答案。把源码签名、ABI 里的 `type` 字段、字节码里的 `PUSH4` 比较、trace 里的 calldata 对齐，基本没有定位不了的入口问题。

## 工程判断

以后遇到「调用没反应 / 调错函数 / 字节码看不懂」，按下面的顺序过一遍。

### 调用失败，先问四句

1. **签名写规范了吗？** 类型是不是 `uint256` 而不是 `uint`？struct 是不是展开成 tuple？重载的是哪一个？签名错一个字符，selector 就完全不同。
2. **calldata 的 selector 和参数编码对吗？** 把交易 `data` 的前 4 字节和 `cast sig` 对一下；把静态参数按 32 字节一组拆开看；动态参数看偏移量和长度。
3. **我调的是代理还是实现？ABI 配套吗？** 代理地址要配实现的 ABI；代理自己的函数和实现的函数用的是同一套 selector，冲突时会被代理截走。
4. **没命中时发生了什么？** 目标有没有 `fallback` / `receive`？函数是不是 payable？calldata 是不是少于 4 字节？是不是打到了没有代码的地址？

### 一张排查对照表

| 现象 | 常见原因 | 怎么验证 |
|---|---|---|
| 区块浏览器显示函数存在，但调用 revert | ABI 用了别的版本；目标没实现该 selector；`msg.value` 给到非 payable 函数 | 对比 `data` 前 4 字节与 `forge inspect ... methods` |
| 调代理报「function not found」或走 fallback 后失败 | ABI 用错了（用了代理自己的 ABI）；实现地址未初始化 | 读 EIP-1967 实现槽；用实现 ABI 重新编码 |
| 本地测试通过，链上调用失败 | calldata 编码不一致（例如 `encodePacked` 拼参数）；重载函数选错 | 打印并对比两侧 `msg.data` |
| 部署交易 gas 很高或失败 | 创建字节码 + 构造参数太大；runtime 超过 24 KB | 对比 `forge inspect ... bytecode` 与 `deployedBytecode` 大小 |
| 反编译结果全是 selector 比较 | 那是分发器，不是业务逻辑 | 找 `PUSH4` 后的 `EQ`/`JUMPI`，对照签名和函数体入口 |

### 读字节码时的三个提醒

- **先分清创建字节码还是运行时代码**：前者包含构造逻辑和参数追加，后者才是链上长期执行的那段。
- **先找分发器再看业务**：运行时代码开头的 selector 块能告诉你合约对外暴露了哪些入口；找不到的 selector 可能来自 fallback 或代理转发。
- **别忽略末尾元数据**：`code.length`、`codehash` 包含 CBOR 元数据；不同编译设置会让同一个源码的哈希不同，核对验证时要考虑这一点。

### 最后：一个自检问题

读完这一章，你可以用这个问题检查自己是否能把「名字」和「字节」对上：

> **给定 `transfer(address,uint256)` 和一笔 `data = 0xa9059cbb...` 的交易，你能说出 selector 是哪 4 个字节、参数怎么排、合约里哪段代码决定跳进 `transfer`、如果 selector 不匹配又发生了什么吗？**

能把这条链路从头讲通，你就拥有了读 ABI、读代理、读反编译结果和排查前端调用失败时共同的“入口视角”。
