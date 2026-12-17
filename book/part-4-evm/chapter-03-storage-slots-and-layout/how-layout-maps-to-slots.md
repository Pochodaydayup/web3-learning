# 状态布局怎样映射到 Slot

## 先理解什么

写前端时，你描述一份状态几乎不需要考虑「它放在哪」：

```ts
type Vault = {
  owner: string;
  paused: boolean;
  balances: Map<string, bigint>;
};
```

字段靠名字访问，`JSON.stringify` 会把名字一起带上；对象在内存里怎么排布、Map 的桶怎么分配，是运行时替你处理的事。你把字段顺序换一下、加一个字段，旧数据不会因此读错。

EVM 的 storage 完全不是这种模型。它没有字段名，没有 JSON，也没有「按名字查找」这回事。**一个合约的 storage 就是一张从 0 开始的巨大表：key 是 32 字节的槽号，value 是 32 字节的内容。** 你的变量名只存在于源码和编译器里；上了链，只剩「哪个槽的哪几个字节」。

于是前端直觉在这里会失效：

- 你在源码里把两个字段调换顺序，编译能过，但链上旧数据会读到错误的字段。
- 你以为 `mapping` 里存着一张表，其实声明它的那个槽是空的，值被散列到别的位置。
- 你以为 `string` 只占一个槽，其实短字符串直接塞进槽里，长字符串在别处另开空间。
- 你给合约加了一个字段，重新部署实现合约，代理里的旧数据不会跟着搬家。

这一章的最小研究对象是一张**布局表（Layout）**：编译器如何把「变量名 + 类型」翻译成「槽号 + 字节偏移」，以及复杂类型如何通过哈希算出真正的位置。你不需要手算所有公式，但要能看懂这张表，并知道它在升级、调试和 gas 上意味着什么。

### 先把几个词钉牢

**槽（Slot）**：EVM storage 中一个 32 字节（256 位）的存储单元，用 0 到 2²⁵⁶−1 的编号寻址。它存在是因为 EVM 把所有持久化状态统一成「固定宽度的键值对」，读写指令 `SLOAD` / `SSTORE` 都以槽为单位；工程后果是状态的最小读写粒度是 32 字节，多个小变量要么共享一个槽（打包），要么各占一个槽，这直接影响存储成本和布局风险。

**布局（Layout）**：编译器为某个合约生成的一张映射表：每个状态变量落在哪个槽、从第几个字节开始、占多少字节。它存在是因为链上只有槽号没有变量名；工程后果是布局一旦部署就成为外部契约——升级时改顺序、改类型、改继承关系，都相当于把旧数据重新解释了一遍。

**打包（Packing）**：把多个不足 32 字节的变量按声明顺序塞进同一个槽的规则。它存在是为了节省槽位和 `SSTORE` / `SLOAD` 次数；工程后果是合理的打包能省钱，但也会让「变量顺序」变得敏感，并且对某个小字段赋值时编译器往往要读出整个槽、改几位再写回。

**偏移（Offset）**：变量在所属槽内的起始字节位置，从 0 开始计。它存在是因为一个槽里可能住着多个变量；工程后果是用底层工具读 storage 时，要同时给出「槽号 + 槽内偏移」才能取对值，偏移算错一位就会读到相邻变量的字节。

**Keccak 派生寻址（Keccak-derived Addressing）**：`mapping`、动态数组等无法在编译期确定数量的结构，用 Keccak-256 哈希算出实际存储位置的方式。它存在是为了让任意 key 都能在一个 32 字节槽里被定位，而不必为每个 key 预留连续空间；工程后果是这些位置不能靠「槽号加一」去猜，必须按 Solidity 规定的公式计算，且 `mapping` 天然无法枚举。

### 先建立一个最小模型

```text
合约的 storage（每个合约各一份，2²⁵⁶ 个槽，每槽 32 字节）

slot 0   [ totalSupply ........................................ 32 bytes ]
slot 1   [ owner 20 bytes | paused 1 | nonce 8 | 空 3 bytes ]  ← 打包
slot 2   [ a 16 bytes | b 16 bytes ]                            ← 打包
slot 3   [ 空 ]  ← mapping 的「锚点」，不存值
             └─ balance[alice] 的值在：
                keccak256(abi.encode(alice, uint256(3)))
slot 4   [ list.length ]  ← 动态数组的长度
             └─ list[0] 在 keccak256(abi.encode(uint256(4))) + 0
slot 5   [ name 的短字符串或长字符串元数据 ]
```

读这张图只要抓住两类位置：**线性区**（编译器从 slot 0 开始顺序分配的值类型、struct、定长数组）和**哈希区**（`mapping` 和动态数组的元素，位置由公式算出）。Solidity 的规则就是「先按声明与继承顺序线性铺开，遇到复杂结构再套哈希公式」。

### 一个具体的例子

```solidity
contract Example {
    uint256 public totalSupply;                   // slot 0
    address public owner;                         // slot 1, offset 0（20 字节）
    bool public paused;                           // slot 1, offset 20（1 字节）
    uint64 public nonce;                          // slot 1, offset 21（8 字节）
    uint128 public a;                             // slot 2, offset 0（16 字节）
    uint128 public b;                             // slot 2, offset 16（16 字节）
    mapping(address => uint256) public balance;   // 锚点 slot 3，本身不存值
    uint256[] public list;                        // slot 4，存 length
    string public name;                           // slot 5，短串直接存，长串存元数据
    uint256 public constant FEE = 30;             // 不占 slot
    address public immutable factory;             // 不占 slot，写进 runtime code
}
```

假设要查 `balance[alice]`：

1. 找到 `balance` 的声明槽号：`3`。
2. 把 `alice` 和 `3` 都按 32 字节对齐，计算 `keccak256(abi.encode(alice, uint256(3)))`。
3. 结果的 32 字节就是存放该余额的槽号，直接用 `SLOAD` 读它。

如果用 Foundry 的 `cast`，这一步就是 `cast index address <alice> 3`；想直接看链上某个槽的内容，用 `cast storage <合约地址> <槽号>`。注意 `abi.encode` 会把 `address` 补成 32 字节；如果图省事写成 `keccak256(abi.encodePacked(alice, uint256(3)))`，`alice` 只占 20 字节，算出来的槽完全不对。

## 为什么重要

布局不是「知道了显得专业」的东西，它直接决定你能不能读懂链上数据、能不能安全升级、能不能判断 gas 优化是否真的省了钱。

### 它决定了你怎样查链上数据

前端调 `balanceOf(alice)` 走的是 ABI 调用，合约帮你算好了位置。可一旦你要直接读 storage——排查某个代理的初始化状态、对比升级前后的数据、写脚本改测试状态——就必须自己算 slot。不知道 `mapping` 的锚点槽和 Keccak 公式，你只能对着一个全零的槽发呆。

### 它决定了升级会不会把旧数据弄乱

可升级合约的状态全在代理的 storage 里。新实现合约如果插了一个字段、把 `uint128` 改成了 `uint256`、调整了继承顺序，就意味着它用新的布局去解释旧数据。Solc、OpenZeppelin Upgrades 和 Slither 都会检查这类问题，但前提是你知道「布局是契约」。预留槽（storage gap）、EIP-1967 固定槽、命名空间存储（ERC-7201）都是为避免布局冲突而生的工程手段。

### 它决定 gas 判断是否靠谱

两个合约功能完全一样，一个把 5 个 `uint64` 打包进 1 个槽，另一个让它们各占 5 个槽，首次写入的成本可能差出数倍。反过来，如果你只改打包槽里的某一个字段，编译器可能要读出整个槽、做掩码、再写回，而把一个字段单独放一个槽也未必就贵——因为同一笔交易里重复访问同一个槽通常是「热」的。懂布局，才能判断「打包」在具体访问模式下是赚还是亏。

### 它改变你读协议源码的方式

读 Uniswap、Aave 这类协议时，你会看到 `struct ReserveData`、`mapping(address => UserConfiguration)` 这样的结构。UserConfiguration 常常把多个开关和阈值打包进一个 `uint256`，用位运算读写。第一次看会觉得很玄；知道 packing 和 offset 之后，你会明白那是在有意压槽位、省 gas，并且知道修改它时为什么必须小心翼翼。

## 核心机制

下面按「storage 长什么样 → 编译器怎么排 → 小变量怎么打包 → 复合结构怎么铺 → 哈希怎么寻址 → 布局为什么是升级契约」的顺序展开。

### 1. Storage 是一张扁平的 256 位键值表

不管你的 Solidity 里写了多少 struct、mapping、数组，EVM 只认两件事：槽号和 32 字节的值。合约之间 storage 相互隔离：A 的 slot 0 和 B 的 slot 0 是两个不同的位置，因为位置由「合约地址 + 槽号」共同决定。

```text
某合约地址下的 storage：
  0x00...00  → 0x0000000000000000000000000000000000000000000000000000000000000064
  0x00...01  → 0x000000000000000000000000f39fd6e51aad88f6f4ce6ab8827279cfffb92266
  ...
```

EVM 的 `SLOAD` 一次读一个槽（32 字节），`SSTORE` 一次写一个槽。哪怕你只想把 `bool paused` 从 `false` 改成 `true`，底层也是「先拿到这个槽的旧值，改掉对应那一位，再把整个 32 字节写回」。

**工程含义**：链上不存在「字段」这个概念，只有槽和字节。所有关于「字段顺序」「类型宽度」「升级兼容」的规则，都是在这张扁平的键值表上人为建立的约定。

### 2. 编译器按声明顺序和继承顺序分配槽

Solidity 的默认规则很直白：状态变量从 slot 0 开始，按声明顺序依次占槽；能放进当前槽剩余空间的小变量就继续放，放不下就新开一个槽；`mapping`、动态数组、struct 等复杂结构有各自的开槽规则。有继承时，先按 C3 线性化顺序从「最基础」的合约开始，再轮到派生合约。

```solidity
contract A {
    uint256 public a;   // slot 0
}

contract B is A {
    uint256 public b;   // slot 1
}

contract C is A, B {
    uint256 public c;   // slot 2
}
```

（这里只演示单链继承；多继承时线性化顺序会影响槽位，改动 `is A, B` 的书写顺序可能改变布局，所以升级合约不要改继承关系。）

有两个常见例外：`constant` 在编译期内联，完全不占槽；`immutable` 在构造时写入 runtime code，也不占 storage 槽。它们看起来像状态变量，其实不参与布局表。

**工程含义**：记住「基础合约在前、派生合约在后、声明顺序即槽位顺序」。升级合约时，只允许在最后追加新变量；不要删变量、不要调换顺序、不要收窄或加宽已有变量类型、不要调整继承顺序。

### 3. Packing 把多个小变量塞进同一个槽

一个槽 32 字节。`uint8`、`bool`、`address` 这类小于 32 字节的类型如果相邻声明，编译器会按声明顺序把它们依次装进同一个槽，直到装不下为止。

```solidity
contract Packed {
    uint128 public a;    // slot 0, offset 0  （16 字节）
    uint128 public b;    // slot 0, offset 16 （16 字节）
    uint64  public c;    // slot 1, offset 0  （8 字节）
    uint64  public d;    // slot 1, offset 8  （8 字节）
    bool    public e;    // slot 1, offset 16 （1 字节）
}
```

`uint256` 或 `bytes32` 这种占满 32 字节的类型，总是独占一个槽，并且会打断打包。比如：

```solidity
contract BadPack {
    uint128 public a;   // slot 0, offset 0
    uint256 public x;   // slot 1（放不进 slot 0，独占）
    uint128 public b;   // slot 2, offset 0（也放不进 slot 1）
}
```

`a` 和 `b` 本来可以共享一个槽，中间夹了一个 `uint256` 就变成 3 个槽。把 `x` 挪到最后，`a` 和 `b` 就能挤在 slot 0。

打包的收益是少了槽位和状态访问次数，代价是写小字段需要读—改—写整个槽（编译器会生成掩码和移位操作），以及布局更脆弱：把一个 `uint64` 扩成 `uint128`，可能把同槽后一个变量挤出去，进而影响后面所有槽位。

**工程含义**：把同时读写的开关、时间戳、地址和金额凑在一起打包是常见优化；但升级合约里不要把未来可能变大的字段和别的字段塞在一个槽里。判断是否值得打包，要看真实访问模式，而不是只数「占了几个槽」。

### 4. Struct 和定长数组从基槽开始连续铺开

struct 在 storage 里总是从新槽开始，内部成员再按 Packing 规则排列。定长数组同理：从新槽起连续占用，小元素可以打包。把它们放进 `mapping` 时，需要先算出该条目的基槽，再按成员偏移读写。

```solidity
struct Position {
    uint128 amount;   // 基槽 + 0，offset 0
    uint128 debt;     // 基槽 + 0，offset 16
    address owner;    // 基槽 + 1，offset 0
}

contract Positions {
    mapping(address => Position) public positions;  // 锚点 slot 0
}
```

`positions[alice]` 的基槽是 `keccak256(abi.encode(alice, uint256(0)))`。于是：

- `positions[alice].amount` 在「基槽」的低 16 字节；
- `positions[alice].debt` 在「基槽」的高 16 字节；
- `positions[alice].owner` 在「基槽 + 1」的低 20 字节。

**工程含义**：读一个 `mapping(address => Struct)` 时，只有第一层需要算哈希，之后同一条目的字段就是连续的 `基槽 + n`。也因为 struct 内部是连续排布，给它中间插字段、改字段类型，会连带影响同一 struct 内后面的字段，升级审查要把它当成布局变更看待。

### 5. Mapping 和动态数组用 Keccak 派生位置

`mapping` 的声明槽本身不存任何数据，它只是一个「锚点」。对于值类型的 key，真实位置是：

```text
slot = keccak256(abi.encode(key, uint256(anchorSlot)))
```

嵌套 mapping 则把上一层算出的槽当作下一层的锚点继续哈希。动态数组不同：声明槽存的是长度 `length`，元素位置是：

```text
第 i 个元素（32 字节元素类型）在 keccak256(abi.encode(uint256(anchorSlot))) + i
```

如果元素小于 32 字节（比如 `uint8[]`），元素会按每 32 字节打包存放，位置还要再按宽度折算。`string` / `bytes` 也有专门规则：长度小于 32 字节的短值直接存在声明槽里，并把长度编码进最低字节；长值在声明槽里存「长度 × 2 + 1」，真正内容放在 `keccak256(anchorSlot)` 开始的位置。

```solidity
contract Collections {
    mapping(address => uint256) public balance;      // 锚点 slot 0
    mapping(address => mapping(address => uint256)) public allowance; // 锚点 slot 1
    uint256[] public history;                        // slot 2：存 length
}
```

- `balance[alice]` = `keccak256(abi.encode(alice, uint256(0)))`
- `allowance[alice][spender]` = `keccak256(abi.encode(spender, keccak256(abi.encode(alice, uint256(1)))))`
- `history[0]` = `keccak256(abi.encode(uint256(2)))`，`history[1]` 就是它加 1

**工程含义**：`mapping` 的优势是任意 key 都能 O(1) 定位，代价是**不能枚举**——链上没有任何地方保存 key 列表。需要「列出所有持仓人」时，必须额外维护一个数组或事件索引。另外，哈希位置和线性槽在密码学上几乎不可能撞车，但手写 assembly 往固定槽写数据时要非常小心，别和编译器分配的槽重叠。

### 6. 布局是升级与调试的契约

一旦合约部署，布局就固定了。之后的新代码如果想继续使用旧数据，就必须声明出完全一致的前缀。可升级代理把这件事推到极致：代理自己也有 storage，它需要保存实现地址，又不能和业务变量的槽冲突，于是用了哈希出来的固定槽：

```text
EIP-1967 实现地址槽 = keccak256("eip1967.proxy.implementation") - 1
                    = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc
```

这个槽在概率上远离编译器从 0 开始分配的线性区，也远离业务 `mapping` 的哈希区。新一些的标准（ERC-7201）则用 `keccak256(abi.encode(uint256(keccak256("namespace")) - 1)) & ~bytes32(uint256(0xff))` 给每组变量划一个命名空间基槽，解决多模块升级时的布局冲突。

实际排查时，`forge inspect Example storageLayout` 会直接给出每个变量的槽、偏移和类型；`vm.load(address, bytes32(slot))` 能在测试里读任意槽；`cast storage` 能在链上读。看到「升级后余额变成 0」「owner 变成了奇怪地址」时，第一反应应该是拿新旧布局对比，而不是怀疑编译器。

**工程含义**：把布局当成 API。普通合约遵守「只追加」；可升级合约再叠加「预留 gap / 固定槽 / 命名空间」；读协议时先看它的布局表，再去看状态更新函数。

## 工程判断

设计或排查状态时，可以把下面这套问题当清单。

### 设计状态时的五个问题

1. **这个值真的需要进 storage 吗？** 能由别的状态推导、只给链下看的数据，优先考虑不存或用 event。
2. **这个结构未来会扩展吗？** 会扩展的合约，变量只追加；升级合约预留 gap，或用命名空间存储。
3. **哪些字段总是一起读写？** 一起读写的开关、时间戳、小额数值适合打包；未来可能变大的类型不要和别的字段挤一个槽。
4. **这个 mapping 需要枚举吗？** 需要就额外存一份 key 数组；不需要就接受它只能按 key 点查。
5. **谁可能写同一个槽？** 代理的保留槽、库合约的 storage、内联汇编的固定槽，都要确认不和业务变量重叠。

### 一张排查对照表

| 现象 | 先查什么 | 常用工具 |
|---|---|---|
| 升级后数据错位或归零 | 新旧布局是否只在末尾追加；类型宽度、顺序、继承顺序是否变了 | `forge inspect <C> storageLayout`、OpenZeppelin Upgrades |
| 读 `mapping` 得到 0 | 锚点槽号对不对；是否误用了 `abi.encodePacked`；嵌套 mapping 顺序是否反了 | `cast index`、`cast abi-encode` |
| 读 `string` / `bytes` 看不懂 | 区分短值内联和长值哈希存放；最低字节是长度编码 | `cast storage`、`vm.load` |
| 打包后 gas 没降 | 字段是否被大类型打断；是否每次只改一个小字段却要读写整槽 | `storageLayout` + gas 报告 |
| 代理升级覆盖了变量 | 代理自身的槽是否与业务槽冲突；是否用了 EIP-1967 / ERC-7201 | 布局对比、Slither |

### 常见误区

- **「`mapping` 声明在 slot 3，所以第一个值在 slot 3。」** 不对。slot 3 只是锚点，值是 `keccak256(abi.encode(key, 3))`。
- **「`string` 一定占一个槽。」** 短字符串确实内联在一个槽里，长字符串的槽里存的是长度和指针，内容在哈希位置。
- **「`constant` 和 `immutable` 也占槽。」** 都不占。`constant` 编译期内联，`immutable` 写进 runtime code。
- **「只要功能兼容，升级就没问题。」** 状态兼容是独立的一关，布局变了，功能再兼容也会读错旧数据。
- **「用 `abi.encodePacked` 算 mapping 槽更省事。」** Solidity 规定用 `abi.encode` 把 key 和槽号都补齐到 32 字节；`encodePacked` 会改变字节长度，结果必错。

### 最后：一个自检问题

读完这一章，你可以用这个问题检查自己是否真的把「源码变量」和「链上槽位」连起来了：

> **一个合约里依次声明了 `uint128 a; uint256 x; uint128 b; mapping(address => uint256) m;`，请说出每个变量占哪些槽、`m[alice]` 在哪个槽，以及为什么把 `x` 挪到最后能省一个槽。**

能不看资料把槽号和偏移都写对，你就已经能在升级审查和链上排障里稳稳地使用布局这层视角了。
