# 手写第一个电路：Circom 与 Noir 入门

## 先理解什么

前端工程师第一次写 ZK 电路，最常见的误解是：把电路当成一段「运行后返回结果」的代码。

普通函数是：你给它 `a=3、b=11`，它算出 `c=33` 并返回。**电路不是这样工作的**。电路更像一张「必须同时满足的检查清单」：先定义一些变量（信号）`a、b、c`，再声明约束 `c = a × b`；谁想证明这件事，就要找出满足所有约束的一组值（witness），交给证明系统生成证明；验证者只检查「确实存在一组值满足约束，而且公开输入对得上」。

拿前端表单校验做类比能帮你起步，但要立刻看到边界：

- 普通校验可以写 `if/else`、循环、动态数组、字符串；电路只有有限域上的加减乘除和等式约束；
- 普通代码只关心运行结果；电路要区分**公开输入**和**私有 witness**；
- 普通代码写错是算错结果；电路漏写一条约束，攻击者就可能生成**假证明**，骗过验证合约。

这一章的目标是亲手跑通一次流程：

```text
写 .circom / .nr 文件 → 编译 → 准备输入 JSON → 生成 witness → 生成证明 → 验证
```

走完这一遍，第 4 章讲的 R1CS、witness、证明系统，会从「听过」变成「摸过」。

### 先把几个词钉牢

**电路（Circuit）**：一组信号和约束，定义了一个关系。它存在是因为证明系统只理解有限域上的代数关系；工程含义是「业务规则必须先翻译成数学约束」。

**信号（Signal）**：电路里的变量，包括输入、输出和中间值。Circom 用 `signal input / output` 声明；信号只赋值一次，不要把它当可变变量。

**约束（Constraint）**：必须成立的代数等式，例如 `c === a * b`、`x * (x - 1) === 0`。工程含义：**你只约束了你写出来的东西**，没写约束的变量可以任意赋值。

**witness（见证）**：满足全部约束的一组完整赋值，包含私有输入和中间信号。它由证明者生成，不会出现在 proof 里；工程含义：witness 生成器负责算值，安全性由约束系统保证。

**公开输入（Public Inputs）**：验证者和链上合约都能看到的值，比如 Merkle 根、接收者地址、nullifier。工程含义：**公开输入必须由合约或电路校验来源**，否则攻击者可以随便填。

**约束不足（Underconstrained）**：电路漏写约束，导致恶意证明者可以构造假 witness。工程后果是能生成「合法」假证明，这是 ZK 应用最危险的 bug 类别之一。

**Circom / Noir**：Circom 输出 R1CS 与 witness 生成器，配合 snarkjs 做 Groth16/PLONK；Noir 语法接近 Rust，由 Nargo 编译，使用 ACIR，可接不同后端。工具版本迭代快，以官方文档为准。

### 先建立一个最小模型

看最简单的乘法关系：「我知道 `a` 和 `b`，使 `a × b = c`」。

```text
公开输入：  c = 33
私有输入：  a = 3, b = 11
约束：      c === a * b
witness：   { a: 3, b: 11, c: 33 }
```

区分三件事：

1. **计算（witness generation）**：给定 `a、b` 算出 `c`；
2. **约束（constraint）**：规定 `c` 必须等于 `a × b`；
3. **证明（proof）**：证明者用 witness 生成 `π`，验证者用公开输入 `c` 验证存在满足约束的 `a、b`。

Circom 里对应的写法：

| 写法 | 做什么 | 是否添加约束 |
|---|---|---|
| `<--` | 计算右侧并赋值给左侧信号 | 否 |
| `===` | 断言左右相等 | 是 |
| `<==` | 计算并赋值，同时断言相等 | 是 |

**最经典的坑就是只写 `<--` 忘了 `===`**：电路可能照常生成 witness、通过测试，但恶意证明者可以绕开约束随便改值。

### 一个具体的例子

用伪代码看一遍完整工作流：

```text
1. 写 multiply.circom：私有 a、b，公开 c，约束 c === a * b。
2. 编译：得到 R1CS 约束系统和 WASM witness 生成器。
3. 准备 input.json：{ "a": "3", "b": "11" }。
4. 生成 witness：{ a: 3, b: 11, c: 33 }。
5. 生成证明：prover 用 witness 与 proving key 生成 proof.json、public.json。
6. 验证：verifier 用 verification_key.json、public.json、proof.json 验证，得到 OK。
```

换成真实场景：白名单合约存着 `root = Poseidon(Poseidon(s0,s1), Poseidon(s2,s3))`，用户要证明「我的地址 `s2` 在白名单里」：

- 公开输入：`root`（合约里已有）、`recipient`、`nullifier`；
- 私有输入：叶子 `s2`、兄弟哈希、路径方向；
- 约束：从叶子沿路径算出的根等于 `root`，路径方向是 0/1，nullifier 按规则算出；
- 链上验证：证明通过后检查 `root == 合约存的白名单根`，并记录 nullifier 未使用。

空投、混币、匿名凭证的核心结构，基本都长这样。

## 为什么重要

### 大多数 ZK 应用的 bug 不在数学，在电路

密码学库通常由少数专家和成熟代码实现；应用层真正写的是电路。最常见的错误不是「椭圆曲线算错了」，而是：

- 忘了写约束：`out <-- a * b` 却没有 `out === a * b`；
- 范围没限制：用域元素表示整数，却没约束它小于某个上界；
- 布尔变量没限制：`pathIndices[i]` 没约束只能 0/1；
- 公开输入没绑定：合约没有校验 `root`、`recipient`、`amount`、`nullifier` 的来源；
- 哈希不一致：链下用 Poseidon 建树，电路或合约却用了另一种编码。

这些 bug 的共同点是：**诚实用户测试不出来，恶意用户却可以造出证明。** 所以写电路要像写安全合约的边界检查。

### 它把前端和链下证明连在了一起

- witness 生成可以跑在浏览器（WASM）或客户端（Rust/移动端），前端要收集私有输入并构造 `input.json`；
- 证明生成可能需要 WASM、原生二进制或远端 prover 服务，前端要处理延迟、失败重试与证明大小；
- 公开输入的编码顺序必须在前端、合约、电路三处完全一致；
- 隐私应用（如 Semaphore、混币器）的用户体验瓶颈，往往就是「浏览器里生成证明要多久」。

### 它是评估 ZK 项目的抓手

以后看到一个 ZK 项目，直接问：电路开源吗？用什么工具链？有没有审计报告？怎么测试约束不足？可信设置怎么做的？这些说不上来，大概率只是把 ZK 当营销词。

## 核心机制

### 1. 电路、约束与 witness：和普通程序最大的三个不同

**不同一：只有有限域运算。** 电路中的数都是模素数 `p` 的域元素（比如 BN254 标量域约 254 位），加减乘都按模 `p` 计算。没有浮点数、字符串；比较、位运算、哈希、椭圆曲线都要用域运算编码。

**不同二：没有「随便的」控制流。** 普通程序可以按秘密走不同分支；电路的约束固定，依赖秘密的条件通常要「两条路径都算，再做条件选择」，例如 `out = condition ? a : b` 写成 `out = b + condition * (a - b)`，并约束 `condition ∈ {0, 1}`。循环边界、数组长度一般要编译期固定。

**不同三：约束和计算分开。** 电路描述「合法赋值必须满足什么」，witness 生成器负责「把合法赋值算出来」。两者必须严格对齐：约束少了，恶意证明者可伪造；约束错了，诚实证明者过不了；witness 生成器错了，只是可用性 bug，安全性仍看约束系统。

### 2. Circom：从模板到 R1CS 与 witness 生成器

最小乘法电路：

```text
pragma circom 2.0.0;

template Multiplier() {
    signal input a;
    signal input b;
    signal output c;

    c <== a * b; // 计算并添加约束 c === a * b
}

component main = Multiplier();
```

- `template` 是可复用的电路模板；`signal input` 默认私有，`signal output` 默认为公开信号；
- `component main = Multiplier();` 指定入口。若要把输入声明为公开，可用 `component main {public [a, b]} = Multiplier();`；
- `<==` 同时做 witness 计算和约束；也可以 `c <-- a * b; c === a * b;`，但绝不能只写 `<--`。

**完整工作流（snarkjs + Groth16）：**

```bash
circom multiplier.circom --r1cs --wasm --sym
# input.json：{ "a": "3", "b": "11" }（数值用字符串，避免 JSON 精度问题）
node multiplier_js/generate_witness.js multiplier_js/multiplier.wasm input.json witness.wtns
# 演示用 Powers of Tau；生产必须用可信公共仪式或改用 PLONK + 已有 SRS
snarkjs powersoftau new bn128 12 pot12_0000.ptau -v
snarkjs powersoftau contribute pot12_0000.ptau pot12_0001.ptau --name="demo" -v
snarkjs powersoftau prepare phase2 pot12_0001.ptau pot12_final.ptau -v
snarkjs groth16 setup multiplier.r1cs pot12_final.ptau multiplier_0000.zkey
snarkjs zkey contribute multiplier_0000.zkey multiplier_0001.zkey --name="demo" -v
snarkjs zkey export verificationkey multiplier_0001.zkey verification_key.json
snarkjs groth16 prove multiplier_0001.zkey witness.wtns proof.json public.json
snarkjs groth16 verify verification_key.json public.json proof.json
```

最后一步输出 `OK`，`public.json` 里会出现 `["33"]`。也可以用 `snarkjs groth16 fullprove input.json multiplier.wasm multiplier_0001.zkey proof.json public.json` 一步完成 witness 与证明（参数以当前 snarkjs 版本为准）。

工程提醒：

- **不要用单人 ceremony 保护真实资产**：演示可以本地跑，生产要么用公开可信的 Powers of Tau + 多方贡献，要么用无需电路专属仪式的方案；
- `--wasm` 生成的 witness 生成器可以跑在浏览器里，但大电路会慢；
- `snarkjs r1cs info` 看约束数/信号数，`snarkjs r1cs print` 检查具体约束，排查漏约束。

### 3. Noir：更接近 Rust 的电路语言

最小乘法例子：

```text
fn main(a: Field, b: Field, product: pub Field) {
    assert(a * b == product);
}

#[test]
fn test_multiply() {
    assert(3 * 11 == 33);
}
```

- 输入默认私有，`pub` 标记公开输入；上面 `a、b` 私有，`product` 公开；
- `assert(...)` 会变成约束：不满足的 witness 无法生成有效证明；
- `Field` 是有限域元素，按域取模，不是无限精度整数；需要范围语义时用 `u8 / u32 / u64` 或显式约束（当前版本文档为准）；
- 同一文件里可以写 `#[test]`，用 `nargo test` 运行。

**工作流（Nargo）：**

```bash
nargo new multiply      # 编辑 src/main.nr 与 Prover.toml
nargo test              # 运行 #[test]
nargo execute           # 读取 Prover.toml，生成 witness
```

`Prover.toml` 为所有输入提供值（含公开输入），例如 `a = "3"`、`b = "11"`、`product = "33"`。之后的证明与验证通常用 Barretenberg（`bb`）或 Nargo 的 prove/verify 命令完成。Noir 与 Nargo 在 2025–2026 年迭代很快，**命令和语法以你安装版本对应的官方文档为准**，不要照搬旧博客。

### 4. 用电路做 Merkle 成员证明：把第 1 章的树搬进电路

把「我知道叶子在树里」写成 2 层 Merkle 电路。为让电路高效，用 SNARK 友好的 `Poseidon`（circomlib 提供）。注意：**Poseidon 与 `keccak256` 是不同哈希**，链上存根、链下建树、电路计算必须使用完全一致的哈希和编码。

```text
pragma circom 2.0.0;
include "circomlib/circuits/poseidon.circom";

template MerkleProof2() {
    signal input leaf;
    signal input pathElements[2];
    signal input pathIndices[2]; // 0: 当前节点在左，1: 在右
    signal output root;

    signal level[3];
    level[0] <== leaf;

    component left[2];
    component right[2];

    for (var i = 0; i < 2; i++) {
        // 关键约束：路径方向只能是 0 或 1
        pathIndices[i] * (pathIndices[i] - 1) === 0;

        left[i] = Poseidon(2);
        right[i] = Poseidon(2);
        left[i].inputs[0] <== level[i];
        left[i].inputs[1] <== pathElements[i];
        right[i].inputs[0] <== pathElements[i];
        right[i].inputs[1] <== level[i];

        // 用线性组合根据方向选择左/右结果
        level[i + 1] <== left[i].out + pathIndices[i] * (right[i].out - left[i].out);
    }

    root <== level[2];
}

component main = MerkleProof2();
```

关键点：

- `pathIndices[i] * (pathIndices[i] - 1) === 0` 强制方向是 0 或 1。**删掉这一行**，恶意证明者可以取其他域元素，虽然仍能算出 `level`，但已经不对应真实的左右选择，属于约束不足；
- `left.out + idx * (right.out - left.out)` 在 `idx=0` 时取左、`idx=1` 时取右，是电路里写条件选择的常见方式；
- 真实应用通常把**已知 root 作为公开输入**传进来，约束 `computedRoot === expectedRoot`，再由合约检查 `expectedRoot` 等于存储的根；否则攻击者可以自建一棵树得到任意 `root`；
- 建树时用 circomlibjs 的 Poseidon 实现并保持相同编码，前端、合约、电路三方必须统一。

### 5. 常见陷阱：约束不足、溢出、可信输入

#### 陷阱一：约束不足（underconstrained）

最典型的是 `<--` 漏掉 `===`：

```text
template Bad() {
    signal input a;
    signal input b;
    signal output out;
    out <-- a * b;    // 只算 witness，没有约束！
}
```

诚实输入下它会输出正确的乘积，但约束系统里 `out` 是自由变量，恶意证明者可以随意改它。正确写法是 `out <== a * b;` 或再加 `out === a * b;`。其他常见漏约束：

- 声称 `x` 是 8 位整数，却没有位分解和布尔约束；
- 声称两数不等，却没有引入逆元约束；
- 数组下标 `arr[idx]` 没约束 `idx < arr.length`；
- witness 生成器里写了条件分支，约束里却漏了对应分支。

#### 陷阱二：有限域溢出与算术语义

电路里所有数都模素数 `p`。想证明 `a + b = c` 且 `a、b` 是 64 位整数，和可能超过 64 位；如果没约束范围，`a` 可以取一个很大的域元素让等式在模 `p` 下成立、语义却完全不对。修正办法：明确每个信号的位宽，用位分解 + 布尔约束表达范围；注意负数用 `p - x` 表示；除法是乘以逆元，要约束分母非零；256 位数据（哈希、地址）要拆成高位/低位表示。

#### 陷阱三：可信输入（public input 未绑定）

「可信输入」不是指输入是真的，而是**电路和合约默认相信了某个公开输入，却没验证它的来源**：

- 电路接受任意 `root`，合约也不检查它等于白名单根 → 攻击者自建树、自证成员；
- 提款电路没有把 `recipient` 约束进公开输入 → 中继者把收款人换成自己；
- 混币电路没有把 `nullifier` 绑定到叶子秘密，或链上不记录已用 nullifier → 同一笔存款反复提款；
- 年龄证明没有约束签发者公钥在信任列表内 → 任何人自己签一张「年龄 99」的凭证。

修复不在证明系统，而在应用层：明确公开输入，把输入与链上状态、合约存储、签名信任根绑定，并写负例测试。其他常见坑还包括：哈希不一致、域分隔缺失、依赖未审计的旧模板、可信设置泄露、witness 生成分支与约束不一致。

### 6. 测试与工作流：怎样知道自己没漏约束

写电路时，除了正例，必须主动扮演攻击者：

1. **为每条约束写负例**：故意构造不满足约束的 witness，确认证明或 witness 生成失败；
2. **检查约束数与内容**：`snarkjs r1cs info`、`snarkjs r1cs print`，约束数量异常少就回头查；
3. **静态分析**：用 circomspect 等工具检查未约束信号与常见模式（不能替代人工审计）；
4. **集成测试公开输入**：篡改 root、篡改 recipient、重复使用 nullifier 都应失败；
5. **Noir 测试**：用 `nargo test` 覆盖正常路径和边界值；
6. **固定依赖与审计**：记录 circom、snarkjs、circomlib、Noir、Nargo 版本；资金相关电路要独立审计。

## 工程判断

### 判断一：写电路前的六个问题

1. **我要证的命题是什么？** 用一句话写出公开输入、私有 witness 和关系。
2. **哪些值必须公开？** 公开输入供验证者或合约使用，但公开越多隐私越少；公开太少又绑定不了业务。
3. **每个信号都被约束了吗？** 特别是中间变量、布尔变量、范围变量、数组下标。
4. **数值范围对不对？** 域元素位宽、溢出、负数、除法、位分解是否覆盖最坏输入。
5. **公开输入从哪来？** 合约是否检查 root、recipient、amount、nullifier 的来源与唯一性？
6. **怎么部署与验证？** 用什么证明系统、是否可信设置、验证合约是否审计、witness 在哪生成？

### 判断二：三大类「假安全」对照表

| 假安全 | 典型症状 | 怎么发现 | 怎么修 |
|---|---|---|---|
| 约束不足 | 非诚实 witness 也能生成证明 | 负例测试、约束打印、静态分析 | 补 `===`、布尔/范围/下标约束 |
| 域溢出 | 小整数测试通过，大数输入语义错乱 | 边界值测试（0、p-1、2^64） | 显式位宽约束、拆高低位 |
| 可信输入未绑定 | 自造 root、改 recipient、重放 nullifier | 攻击者视角的集成测试 | 公开输入绑定合约状态与业务规则 |

### 判断三：Circom 还是 Noir？

| 维度 | Circom | Noir |
|---|---|---|
| 语法与上手 | 专用 DSL，模板/组件模型 | 接近 Rust，函数与断言更自然 |
| 生态与库 | circomlib、snarkjs 成熟，教程多 | 生态较新但增长快，工具持续演进 |
| 证明后端 | snarkjs 支持 Groth16/PLONK | ACIR + 后端（常见 Barretenberg 等） |
| 适合场景 | 成熟 Groth16/PLONK 链路与 Solidity 验证器 | 更现代语言、快速迭代、跨后端 |
| 注意点 | `<--` / `===` 易写错；Groth16 需仪式 | 版本迭代快，命令以当前文档为准 |

不要陷入「哪个语言更好」的争论。先把一个最小电路在任一工具里跑通、写完负例测试，再迁移到另一个工具，理解会稳固得多。

### 判断四：三个自检问题

1. `<--` 和 `<==` 的区别是什么？删掉 `pathIndices[i] * (pathIndices[i] - 1) === 0` 会让攻击者多出什么能力？
2. 为什么不能用 `Field` 直接表示任意 256 位整数并随意做加减？范围约束应该怎么加？
3. 如果一个 Merkle 电路把 `root` 作为输出而不在合约里核对，攻击者怎样伪造白名单？

能讲清这三个问题，并从零跑通一个带负例测试的电路，你就跨过了 ZK 应用开发的第一道门槛。下一章我们跳出电路，看 ZK 在隐私、身份、可验证计算和跨链中的真实应用，以及后量子迁移这条长期主线。
