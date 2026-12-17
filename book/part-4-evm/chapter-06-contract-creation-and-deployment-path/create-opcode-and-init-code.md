# CREATE、init code 与 runtime code 到底怎样协作

> **时效注记（2026-12）**：正文里的 24 KiB（EIP-170）与 48 KiB（EIP-3860）是当前主网（Osaka）的上限。计划中的 Glamsterdam 会用 **EIP-7954** 把运行时代码上限提高到 **64 KiB**、initcode 提高到 **128 KiB**；Solidity 0.8.39 起用 `--evm-version amsterdam` 会按新上限提示，但默认仍按 Osaka 的旧上限。主网尚未激活前，部署仍受 24 KiB 限制。详见 [2026 版时效注记](/appendix/version-notes)。


## 先理解什么

写前端时，你对「部署」的直觉大概是：`npm run build` 产出一个 bundle，上传到服务器或 CDN，之后用户访问某个 URL 就能拿到这版应用。部署是「把产物放到一个位置」，位置固定，内容可替换；构建产物和运行中的代码几乎是一回事。

EVM 的部署不是「把代码放到地址上」，而是**发起一笔交易，让 EVM 执行一段创建代码，再把这段创建代码返回的结果存成新地址上的运行时代码**。这里有三个和前端直觉明显不同的地方：

- **部署本身就是一次执行**：创建交易有一个 `to` 为空的特殊目标，EVM 执行交易 `data` 里的字节码；执行完后，它把 `RETURN` 的字节写进新地址的 code。部署失败不是「上传中断」，而是这次执行 revert。
- **部署代码和运行代码是两段不同的字节码**：你发出去的创建字节码里包含构造逻辑和一段被嵌入的运行时代码；部署完成后，链上只留下运行时代码。`constructor` 属于前者，不会留在后者里。
- **地址不是随便分配的**：新合约地址由「创建者地址 + nonce」或「创建者地址 + salt + init code 哈希」确定性算出。你可以在部署前就预测地址，也可以让同一份 init code 永远落在同一个地址。

这一章的最小研究对象就是**一次合约创建从发起到落地的完整路径**：交易怎么发、init code 怎么跑、constructor 扮演什么角色、runtime code 怎么产生、地址怎么算、失败时留下什么。把这层想通，factory、代理、CREATE2 确定性部署、部署失败排障都会顺着清晰起来。

### 先把几个词钉牢

**CREATE（创建指令）**：EVM 用来创建新合约实例的指令（opcode）。它从栈上取 value、init code 的内存偏移和长度，先为创建者算出新地址并递增 nonce，再在新地址的上下文里执行 init code，最后把返回的字节存成运行时代码。它存在是因为合约也需要在链上创建别的合约；工程后果是「部署」在 EVM 里是一个和 `CALL` 同级的边界动作：失败不一定让调用方 revert，而是返回地址 0，必须自己检查。

**初始化代码（Init Code）**：合约创建阶段被执行的字节码，包含 constructor 逻辑和一段嵌在末尾的运行时代码。它存在是因为部署时需要做一次性初始化（写初始 storage、校验参数、计算 immutable），并最终产出要长期保存的 runtime；工程后果是它只在部署时跑一次，部署失败时它的状态修改全部回滚，你在区块浏览器里看到的「创建输入数据」就是它加上构造参数。

**运行时代码（Runtime Code）**：部署完成后长期存放在合约地址上、之后每次调用真正执行的字节码。它存在是因为合约要被反复调用；工程后果是它的大小受 EIP-170 限制（约 24 KB），`code.length` / `codehash` / 区块浏览器验证看的都是它，而 constructor 和 init code 不在其中。

**构造函数（Constructor）**：Solidity 里在部署阶段执行一次的初始化函数，编译进 init code，不属于运行时分发器。它存在是为了让合约在第一次被调用前建立合法的初始状态；工程后果是它不能在上线后被调用、没写 `initializer` 的代理不会执行它、它内部的 `SSTORE` 按正常规则收费、它能接收 ETH（`payable`），而且调用它时新地址的 `code.length` 还是 0。

**CREATE2（确定性创建指令）**：EIP-1014 引入的创建指令，地址由「创建者地址 + 32 字节 salt + init code 哈希」算出，不依赖 nonce。它存在是为了让地址在部署前就可确定、可预测，并且同一份 init code 可以在不同链或不同时间落到同一地址；工程后果是它支撑了 counterfactual 钱包、最小代理克隆、跨链同地址部署，也带来了「地址被抢跑部署」和「同地址不能重复部署」的约束。

### 先建立一个最小模型

```text
部署交易（to = 空，data = creation bytecode + 构造参数）
   │
   ▼
EVM 为新地址创建账户（nonce = 1，code 暂空，storage 为空）
   │
   ▼
执行 init code
   ├─ constructor 逻辑：读构造参数、校验、写初始 storage、计算 immutable
   ├─ 把末尾嵌入的 runtime code 用 CODECOPY 拷到内存
   └─ RETURN(offset, size) ──► 这段返回字节被写入新地址的 code
   │
   ▼
新合约正式存在：
   地址 = hash(创建者, nonce) 或 hash(0xff, 创建者, salt, keccak256(init code))
   code = runtime code
   storage = constructor 写入的状态
   │
   ▼
之后的每一次调用：只执行 runtime code，不再经过 init code / constructor
```

创建阶段和运行阶段是两套执行环境：**init code 是安装程序，runtime code 是安装完留在机器上的程序**。安装程序可以写文件、检查环境、把程序本体铺好，然后退出；退出后它自己并不留在机器上。

### 一个具体的例子

用工厂合约部署一个带构造参数、走 CREATE2 的子合约：

```solidity
contract Box {
    address public immutable owner;
    uint256 public value;

    constructor(address owner_) payable {
        owner = owner_;
        value = msg.value;
    }
}

contract Factory {
    function deploy(bytes32 salt, address owner_) external payable returns (address addr) {
        bytes memory initCode = abi.encodePacked(
            type(Box).creationCode,
            abi.encode(owner_)            // 构造参数追加在创建字节码末尾
        );
        assembly {
            addr := create2(callvalue(), add(initCode, 32), mload(initCode), salt)
        }
        require(addr != address(0), "deploy failed");
    }
}
```

把 `initCode` 拆开看：前半段是 `type(Box).creationCode`，也就是编译产物里的创建字节码（包含 constructor 和嵌入的 Box 运行时代码）；末尾 32 字节是 `abi.encode(owner_)`。`create2` 执行这段字节码，constructor 通过 `CODECOPY` 从自己的 code 末尾读出 `owner_`，写入 immutable 和 `value`，最后把 Box 的 runtime code 返回出去。部署完成后，地址上只留 Box 的 runtime code；`owner_` 被写进了 runtime code 里的 immutable 位置，所以同源码、不同 owner 的两个 Box，运行时代码和 `codehash` 都不同。

## 为什么重要

合约创建是「部署脚本」「factory」「代理」「CREATE2」这些日常工具共同的地基。不理解它，很多现象只能靠记。

### 它决定部署失败时你怎么排查

「部署交易 revert 了」可能是 constructor 里的 `require` 失败、参数编码错、某个依赖地址是 0、gas 不够、init code 超过 EIP-3860 上限，或者 runtime code 超过 EIP-170 的 24 KB。知道部署是一次 init code 执行，你就会去 trace 里看 constructor 执行到哪一步、`RETURN` 出来的字节有多长、gas 花在构造逻辑还是代码存入上。

### 它决定地址预测和确定性部署是否可靠

普通 CREATE 的地址取决于创建者的 nonce，而 nonce 会被每一次创建消耗——哪怕某次创建在 init code 里失败，nonce 也前进了。所以「算好第 N 个部署地址」只要中间有一次失败或顺序变化，后面全变。CREATE2 把 nonce 从公式里拿掉，换成 salt 和 init code 哈希：只要创建者、salt、init code 三者不变，地址就不变。这正是 counterfactual wallet（先往一个还没有代码的地址转钱，之后再部署）和跨链同地址部署的基础。

### 它决定 proxy、factory、clone 的读法

代理模式下，实现合约和代理合约各自经历一次创建：实现的 constructor 只初始化实现自己的 storage；代理的 constructor 只初始化代理自己的 storage。之后代理用 `delegatecall` 跑实现代码，实现的 constructor 不会重跑，所以需要 initializer。最小代理（EIP-1167 clone）则是「部署一个只有 45 字节的转发 runtime」：它同样由 init code 生成，只是 runtime 固定且极小，地址常用 CREATE2 算出来。

### 它决定你能否读懂部署交易和验证页面

区块浏览器的「Contract Creation」交易里，`Input Data` 是创建字节码加构造参数；验证源码时比较的是部署出来的 runtime code（加上元数据）；`forge inspect` 里的 `bytecode` 和 `deployedBytecode` 分别对应两层。分不清它们，就很容易在「为什么链上代码和我编译的不一样」「构造参数在哪」上卡住。

## 核心机制

下面沿着创建生命周期的顺序展开：交易怎么发起、两段代码怎么分工、constructor 在什么环境里跑、地址怎么算、失败会怎样、factory 和代理怎么复用这条路径。

### 1. 部署交易不是调用已有地址，而是请求创建新地址

普通交易的 `to` 是一个已有地址，EVM 执行那个地址上的 runtime code；合约创建交易的 `to` 为空（前端里就是 `to: undefined` / `to: null`），`data` 放的是创建字节码。EVM 收到后会走一条不同的路径：

- 从 `sender` 和当前 nonce 推导新合约地址，并递增创建者的 nonce；
- 为新地址建立账户，写入初始 nonce（按 EIP-161，合约账户初始 nonce 为 1）；
- 在新地址的上下文里执行 `data` 里的 init code，此时 `msg.sender` 是创建者，`msg.value` 是创建交易附带的值，`address(this)` 是新地址；
- 把 init code 正常结束时 `RETURN` 的字节写进新地址的 code；
- 如果 init code revert 或 gas 耗尽，整个创建失败，新地址的状态不保留，但 gas 照扣、创建者的 nonce 已前进。

Solidity 里 `new Box(owner)` 编译后就是发一条 `CREATE`（带 `salt` 时是 `CREATE2`）；工厂合约用 `CREATE` / `CREATE2` 创建的合约，地址由工厂合约而不是 EOA 推导。

**工程含义**：部署脚本里的「发交易」和普通调用在数据格式上就不同：`to` 为空、`data` 是创建字节码加参数。看部署交易时，先把这两部分分开，再谈别的。

### 2. Init code 与 runtime code 是两段代码

编译器输出创建字节码时，通常把它组织成「constructor 的初始化逻辑 + 嵌入的 runtime code」。部署时执行的是整段 init code；初始化逻辑最后用 `CODECOPY` 从自身 code 的某段偏移拷贝出 runtime code 到内存，再 `RETURN`；EVM 拿这段返回值作为新地址的 code。

有一个容易被忽略的细节：**constructor 的参数不在 calldata 里**。创建交易的 calldata（`CALLDATASIZE`）是空的；构造参数是 ABI 编码后追加在创建字节码末尾的，constructor 从自己的 code 末尾把参数读出来。所以部署交易的 `data` 长度 = 创建字节码长度 + 构造参数编码长度；你在 Etherscan 上看到的创建输入，最后几十个字节往往就是参数。

还有两个容易混淆的「元数据」：

- runtime code 末尾由 solc 追加的 CBOR 元数据，属于运行时代码的一部分，参与 `codehash` 和 `code.length`；
- `immutable` 变量在编译时留了占位，部署时由 init code 把实际值写进 runtime code 对应位置。所以 immutable 不在 storage 里，但会改变运行时代码的字节。

**工程含义**：排查「runtime code 超限」要看 `deployedBytecode` 的长度；排查「部署 data 太大」要看创建字节码加构造参数；排查「两个同源码合约 codehash 不同」要想到 immutable 和元数据。

### 3. Constructor 的本质是部署期的初始化执行

`constructor` 看起来像一个只跑一次的函数，但更准确地说，它是 init code 里的一段逻辑，运行在新合约的上下文里：

- `address(this)` 是新合约地址，`msg.sender` 是创建者（EOA 或工厂合约），`msg.value` 是创建时附带的 ETH；
- 它读写的是新地址的 storage；写进去的值会保留，但每次 `SSTORE` 照常付 gas；
- 此时新地址的 `code.length` 还是 0——runtime code 还没被写入。这个事实在安全章节会变成一个经典绕过点：构造中的合约调用别人时，对方看到 `msg.sender.code.length == 0`；
- 它可以 `payable` 接收初始资金，也可以拒绝（非 payable 时附带 value 会 revert）；
- 继承链上的 constructor 按「最基础合约在前」的顺序执行；
- constructor 不进入运行时的分发器，没有选择器，部署后不能再次调用。

```solidity
contract Base {
    uint256 public id;
    constructor(uint256 id_) { id = id_ + 1; }   // 编译进 init code
}

contract Child is Base {
    address public immutable deployer;
    constructor(uint256 id_) Base(id_) {
        deployer = msg.sender;                   // 写进 runtime code 的 immutable
    }
}
```

部署完成后，`Child` 的 runtime code 里没有任何 constructor 入口，只有普通函数的分发器；`id` 在 storage 里，`deployer` 在 runtime code 里。

**工程含义**：不要把 constructor 当成「上线后也能调用的 init 函数」。代理合约的 runtime 是代理自己的，实现的 constructor 不会在代理的上下文里执行；初始化逻辑要单独写成可被代理调用的 `initialize()`，并做好「只能调一次」的保护。

### 4. 地址推导：CREATE 看 nonce，CREATE2 看 salt 和 init code

普通 `CREATE` 的地址公式是：

```text
address = keccak256(rlp([creator, creatorNonce]))[12:]
```

即把创建者地址和创建时的 nonce 做 RLP 编码、Keccak-256 哈希，取最后 20 字节。这里的 nonce 是「此次创建时」的 nonce（对于 EOA 发出的创建交易，就是交易 nonce）。因为 nonce 每次都递增，同一个创建者连续创建的地址是确定的，但不可跨 nonce 复用；一次失败的创建也会消耗 nonce，所以「刚才部署失败，重试的地址变了」是正常行为。

`CREATE2` 的地址公式是：

```text
address = keccak256(0xff ++ creator ++ salt ++ keccak256(initCode))[12:]
```

其中 `0xff` 是单字节前缀，`creator` 是 20 字节地址，`salt` 是 32 字节，`keccak256(initCode)` 是整个 init code（含构造参数）的哈希。只要三者不变，地址就不变，与 nonce 无关。对应的约束是：如果目标地址已经有代码，或 nonce 非零，`CREATE2` 会直接失败（EIP-684 的碰撞规则）；因此同一个 `(creator, salt, initCode)` 只能成功部署一次。想在同一地址「删掉再部署」在 EIP-6780 之后基本行不通了——`SELFDESTRUCT` 不再删除长期合约的代码，第 8 章会讲到这一点在现代 Ethereum 里的边界。

```solidity
// 用 CREATE2 预测地址：不部署也能算出
bytes32 initHash = keccak256(abi.encodePacked(type(Box).creationCode, abi.encode(owner_)));
address predicted = address(uint160(uint256(keccak256(
    abi.encodePacked(bytes1(0xff), address(factory), salt, initHash)
))));
```

**工程含义**：需要「先转钱、后部署」「跨链同地址」「用户可验证的部署地址」时用 CREATE2；普通部署用 CREATE 即可。用 CREATE2 时把 init code 和构造参数整体当成地址的一部分——改一个参数，地址就变。

### 5. 部署失败、gas 与大小限制

部署既然是执行，就会失败。常见失败点按阶段分：

| 阶段 | 典型失败 | 结果 |
|---|---|---|
| 交易/指令层 | gas 不足、nonce 不对、余额不够附带 value | 交易通常不会被打包、不改状态；已进 EVM 后失败则 gas 照扣 |
| init code 执行 | constructor `require` / `revert`、算术溢出、参数错误 | 新地址不保留，创建者 nonce 已前进，gas 照扣 |
| 运行时返回 | 运行时代码超过 EIP-170 的 24576 字节 | 创建失败（返回 0 / 交易 revert） |
| 大小与计价 | init code 超过 EIP-3860 的 49152 字节上限；代码存入按约 200 gas/字节收费 | 超过上限直接失败；存入费计入部署成本 |

把 `CREATE` 当作低级调用看：init code revert 时，`CREATE` 不会自动让调用方 revert，而是把地址 0 压到栈上，并把 revert data 放进返回数据缓冲区；所以用内联汇编或工厂部署时，一定要 `require(addr != address(0))`，需要的话再把 revert data 冒泡出去。`new Box()` 这种高层写法会在返回地址为 0 时自动 revert，`try new Box() ... catch` 也能接住创建失败。

部署成本主要由三块组成：创建交易的 calldata（或 `CREATE` 的内存数据）、init code 的执行（包括 constructor 里写 storage 的 `SSTORE` 和内存拷贝）、运行时代码的存入费用（每字节约 200 gas）。所以 constructor 里写很多 storage 往往比部署代码本身还贵。

**工程含义**：部署失败先按阶段定位：是交易没进 EVM，还是 constructor revert，还是返回的 runtime 超限。重试前要意识到 nonce 已经变化，CREATE2 的地址则不受失败影响（只要 salt 和 init code 不变，下一次仍会尝试同一地址）。

### 6. Factory、proxy 与 clone 都在复用这条创建路径

factory 合约部署子合约时，发起 `CREATE` / `CREATE2` 的是 factory 的地址，不是用户的地址。这会改变地址推导的输入（creator 是 factory）和子合约里看到的 `msg.sender`（是 factory）。读事件日志时，子合约的创建者也是 factory。

代理体系里会有两次甚至更多次创建：

- **实现合约**：自己的一次创建，constructor 初始化实现自己的 storage（通常只设置一些不可变配置）；
- **代理合约**：自己的另一次创建，constructor 设置实现地址、管理员等；它的 runtime 很小，收到调用后用 `delegatecall` 执行实现的 runtime；
- **clone（EIP-1167 最小代理）**：每个克隆都是一次创建，init code 只返回一段固定的 45 字节 runtime，里面内嵌实现地址；部署便宜、地址可用 CREATE2 预测。

读这些系统时，抓住三个问题就不容易迷路：**谁发起创建？创建阶段执行的是谁的 init code？以后用户调用的是挂在哪个地址上的 runtime？** 用这三问去看 OpenZeppelin 的 `Clones`、`ERC1967Proxy` 或 Uniswap 的 factory，会比逐行读代码更快建立结构感。

**工程含义**：factory 和 proxy 的复杂度不在语法，而在「创建时的上下文」和「调用时的上下文」不同。部署时是谁的 storage、谁的 `msg.sender`、谁的 runtime 最终留下，理清这三项，大部分部署模式都能还原成一次普通的创建路径。

## 工程判断

遇到部署、factory 或地址预测问题，按下面的框架逐层确认。

### 部署问题五问

1. **现在讨论的是哪段代码？** init code / 创建字节码，还是 runtime code？构造参数追加在哪里？
2. **这次创建是谁发起的？** EOA 直接发交易，还是 factory 用 `CREATE` / `CREATE2`？创建者不同，地址和 `msg.sender` 都不同。
3. **地址怎么来的？** CREATE 看创建者 + nonce（失败也会消耗 nonce）；CREATE2 看创建者 + salt + init code 哈希；目标地址上是否已有代码或 nonce？
4. **部署失败卡在哪一阶段？** 交易本身、constructor 逻辑、runtime 大小（24 KB）、init code 大小（48 KB），还是 gas？
5. **部署后谁会跑这段代码？** 直接调用者面对的是这份 runtime，还是代理的 runtime + `delegatecall`？constructor 有没有在代理的 storage 上跑过？

### 一张排查对照表

| 现象 | 先查什么 | 工具 / 方法 |
|---|---|---|
| 部署交易 revert，没有明显原因 | constructor 里的 require、构造参数编码、依赖地址为 0 | trace 看 init code 最后停在哪条指令 |
| 部署地址和预期不一致 | 创建者是谁、nonce 是否被之前的失败/其他交易消耗 | 用实际创建者 + 当前 nonce 重算；`cast compute-address` 类工具 |
| CREATE2 部署失败 | 地址是否已有 code 或 nonce；init code 是否因参数变化导致哈希变化 | 重新计算地址；检查目标地址状态 |
| 代理解码不到业务函数 | 代理自己的 runtime 只有转发和管理函数；是否用实现 ABI | 读 EIP-1967 实现槽；对比实现 ABI |
| 部署后 immutable 值不对 / codehash 不同 | immutable 是在部署时写进 runtime 的；构造参数是否传对 | 对比不同参数实例的 `deployedBytecode` |
| 升级代理后初始化没生效 | 实现 constructor 不会随升级执行；需要 initializer | 检查初始化函数与初始化保护 |

### 设计部署方案时的四个检查

- **需要可预测地址吗？** 需要就用 CREATE2，并把 init code（含构造参数）视为固定输入；不需要就别为了「看起来高级」增加 salt 管理成本。
- **目标地址会被抢跑吗？** CREATE2 地址公开可算，如果 init code 里允许任何人调用初始化，攻击者可能先部署并初始化；要让首次初始化只有合法调用者能做。
- **升级还是重部署？** 升级代理把「部署新逻辑」和「改代理指向」分开；实现合约构造函数管不到代理状态，初始化必须显式设计。
- **部署成本是否可控？** 把 constructor 里的 storage 写入、runtime 大小、初始化数据长度都算进部署预算；大合约考虑拆模块或克隆。

### 最后：一个自检问题

读完这一章，你可以用这个问题检查自己是否真的把「创建」和「调用」分开了：

> **一个 factory 用 CREATE2 部署一个带 owner 参数的 Box：请说出部署交易的 data 里有什么、Box 的 constructor 在哪段代码里执行、`msg.sender` 和 `address(this)` 分别是谁、地址由哪些输入决定、部署完成后地址上留下的是哪段字节码。**

能把这条链路完整讲下来，你再看到 factory、proxy、clone 和确定性部署时，就只是在看同一条路径的不同组合。
