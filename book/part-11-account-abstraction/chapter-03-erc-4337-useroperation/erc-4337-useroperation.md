# ERC-4337：UserOperation 与 EntryPoint

上一章我们看到，EIP-7702 从协议层给 EOA 接上了可编程代码。但如果你的产品想从零开始做一个智能账户，不想依赖协议升级，也不想让用户先迁移地址，怎么办？

ERC-4337 的回答是：**账户用合约实现，用户操作用一种叫 UserOperation 的「伪交易」描述，由链下的 Bundler 打包，再通过链上的 EntryPoint 合约校验和执行。** 它没有改动共识层，却搭出了一整套「智能账户的交通系统」。

## 先理解什么

### 先把几个词钉牢

**UserOperation**：不是协议层的交易，而是 ERC-4337 定义的一种结构。它描述「哪个智能账户、nonce 是多少、要调用什么、gas 预算多少、谁付钱、签名是什么」。工程含义：**它是用户意图的载体，不能直接塞进区块，需要被翻译成一笔真正的交易。**

**EntryPoint**：一个链上单例合约，是所有 UserOperation 的统一入口。它负责调用账户的验证函数、执行调用列表、和 Paymaster 结算，并给 Bundler 付补偿。工程含义：**智能账户通常只信任 EntryPoint（以及自己）来调用它的验证和执行入口。**

**Bundler**：链下角色，类似「专门处理 UserOperation 的打包者」。它从 RPC 接收 UserOperation，先模拟校验、再放进自己的 mempool，挑一批打包成普通交易发给 EntryPoint。工程含义：**Bundler 可以先垫付 L1 gas，也可以选择拒绝或延迟你的操作；它不是可信中介，但不能伪造你的签名。**

**Paymaster**：愿意替用户付 gas 的合约（也可以收 ERC-20 再替用户结算）。它需要在 EntryPoint 里有存款，并在验证阶段说明自己愿意为这笔操作付多少钱。工程含义：**「谁付钱」从固定规则变成了可编程策略，也变成了新的攻击面。**

**SmartAccount 与 Factory**：SmartAccount 是实现了验证与执行接口的合约账户；Factory 用来在首次操作时部署账户。很多智能账户地址在部署前就已经由 CREATE2 确定了，所以可以「先收币、后部署」。工程含义：**一个智能账户可能是反事实地址（还没部署但已有地址和余额）。**

**Aggregator**：可选的签名聚合器。当账户的验证结果指向某个 Aggregator 时，EntryPoint 会把一批操作的签名交给它统一验证，适合 BLS 等多签名聚合方案。工程含义：**它让多个账户的签名可以合在一起验证，但不是每个账户都必须用。**

**userOpHash**：UserOperation 的哈希，通常是用户签名的对象，并绑定 EntryPoint 地址与链 ID。工程含义：**它不等于 tx hash，而是你向 Bundler 查询进度的第一把钥匙。**

### 先建立一个最小模型

把 ERC-4337 的整条链路画出来：

```text
① 钱包 / dApp
   构造 UserOperation（sender、nonce、callData、gas、paymaster、签名……）
   对 userOpHash 签名 → 调用 Bundler 的 eth_sendUserOperation

② Bundler（链下）
   · 模拟验证：签名、nonce、预付 gas、Paymaster 是否愿意付
   · 模拟执行：callData 跑起来会不会 revert
   · 进入自己的 mempool，按手续费与策略挑选
   · 打包成普通交易：EntryPoint.handleOps(userOps, beneficiary)

③ EntryPoint（链上）
   对每个 UserOperation：
   a. 如果账户尚未部署：用 factory 部署账户（创建流程）
   b. 调账户 validateUserOp(...)：验签、检查 nonce、预付 gas
   c. 如果指定 Paymaster：调 validatePaymasterUserOp(...)
   d. 调账户执行 callData（可能是一批调用）
   e. 如果指定 Paymaster：调 postOp(...) 做结算
   f. 事件：UserOperationEvent（success、userOpHash、actualGasCost……）

④ Bundler 拿到交易回执
   通过 eth_getUserOperationReceipt 返回 UserOperation 的回执
```

请记住两个关键点：

- **链上只认 EntryPoint**：真正让账户执行动作的，不是钱包、不是 Bundler，而是 EntryPoint 对账户的调用。
- **链下先模拟、链上再执行**：Bundler 在提交前会模拟一遍，所以你在前端看到的很多错误，其实在 Bundler 的模拟阶段就被拒绝了。

### 一个具体的例子

Alice 第一次使用一个智能账户 `0xAcc...`（地址已经由 Factory 用 CREATE2 算好，但还没部署）。她要在 DEX 上授权 USDC 并兑换，gas 由应用方的 Paymaster 赞助。

她点下按钮后，钱包构造的 UserOperation 大概长这样：

| 字段 | 值 | 说明 |
|---|---|---|
| `sender` | `0xAcc...` | 智能账户地址（尚未部署） |
| `nonce` | `0` | 账户层面的 nonce，由 EntryPoint 维护 |
| `factory` / `factoryData` | Factory 地址 / 初始化参数 | 首次操作时部署账户 |
| `callData` | `executeBatch([approve, swap])` | 一次做完授权和兑换 |
| gas 参数 | 验证、执行、预验证的 gas 限额与费率 | 决定 Bundler 愿不愿意打包 |
| `paymaster` 等字段 | 应用方 Paymaster | 由它承担 gas |
| `signature` | Alice 对 userOpHash 的签名 | 证明她同意这次操作 |

接下来发生的事：

1. 钱包把 UserOperation 发给 Bundler。
2. Bundler 先模拟：用 Factory 部署那一次会不会成功、`validateUserOp` 验签是否通过、Paymaster 存款够不够、`callData` 执行会不会 revert。
3. 模拟通过后，Bundler 把它放进 mempool，并在合适的时机发起一笔普通交易调用 `EntryPoint.handleOps`。
4. EntryPoint 先通过 Factory 部署 `0xAcc...`，再调用它的 `validateUserOp`；账户确认签名、nonce、并预付 gas。
5. EntryPoint 调用 Paymaster 的验证逻辑，确认它愿意为这笔操作付款。
6. EntryPoint 执行 `executeBatch`：授权 USDC、调用 DEX 完成兑换。
7. EntryPoint 调用 Paymaster 的 `postOp` 结算实际 gas，向 Bundler 的收益地址支付补偿，并发出 `UserOperationEvent`。
8. 钱包轮询 `eth_getUserOperationReceipt`，拿到成功状态和真正的交易哈希。

对于 Alice，她只看到「一次确认、兑换完成、没花 ETH」。但背后经过了**构造、模拟、打包、验证、执行、结算**六个阶段。理解这条链路，你才知道出了问题该查哪一段。

## 为什么重要

### 它让「合约账户」第一次真正可用

合约账户本身并不新鲜，难的是：用户怎样方便地发起操作？gas 谁付？操作失败了怎么知道？ERC-4337 把这些工程问题标准化了：UserOperation 统一描述操作，EntryPoint 统一做校验和执行，Bundler 统一做收集和打包，Paymaster 统一做代付。正是这套标准，让「智能账户」从概念变成了可以产品化的东西。

### 它改变了前端的错误处理与状态机

在普通交易里，你关心的是 `sendTransaction` → `txHash` → `receipt`。在 ERC-4337 里，你至少要区分：

- Bundler 拒绝（还没上链）：签名不对、nonce 不对、gas 估算不足、Paymaster 拒绝赞助；
- 上链了但验证失败：EntryPoint 返回的错误码通常以 `AA` 开头，例如与 prefund、签名、nonce、Paymaster 存款相关的错误（具体编号随版本略有差异）；
- 上链了但执行失败：`callData` 里某一笔调用 revert，`UserOperationEvent` 的 success 为 false。

如果你把这三类都显示成「交易失败」，用户和客服都无从下手。

### 它暴露了新的安全边界

- **账户只信任 EntryPoint**，所以账户的验证和执行函数必须严格检查 `msg.sender`；
- **Bundler 的模拟不等于链上一定成功**，所以模拟规则、状态访问限制很重要；
- **Paymaster 的钱是公共池子**，如果赞助策略不严，就会被别人拿来付自己的操作；
- **Factory 部署的账户**，初始化必须原子完成，否则可能被别人抢先初始化。

## 核心机制

### 1. UserOperation：一笔「伪交易」的结构

不同版本的 UserOperation 字段布局不同，但核心信息稳定：谁发、第几次、做什么、gas 给多少、谁付钱、谁签的字。以 EntryPoint v0.7 的打包结构 `PackedUserOperation` 为例（字段随版本演进，接入时以对应版本的接口定义为准）：

```solidity
struct PackedUserOperation {
    address sender;            // 智能账户地址
    uint256 nonce;             // 账户 nonce（由 EntryPoint 校验）
    bytes initCode;            // 首次部署账户所需的 factory 与参数（打包形式）
    bytes callData;            // 账户要执行的调用
    bytes32 accountGasLimits;  // 验证 gas 与执行 gas 的限额（打包）
    uint256 preVerificationGas;// 预验证阶段的 gas 补偿
    bytes32 gasFees;           // 最大优先费与最大基础费（打包）
    bytes paymasterAndData;    // Paymaster 地址及其数据（若使用）
    bytes signature;           // 账户要求的签名
}
```

几个容易混的点：

- **签名对象是 userOpHash**：它通常把 UserOperation 的内容、EntryPoint 地址和链 ID 一起哈希，所以同一份操作不能换一个 EntryPoint 或换一条链重放。
- **nonce 是账户层语义**：它不是 EOA 的协议 nonce，而是由 EntryPoint 帮账户维护的 nonce。较新版本支持按 key 分段的 nonce，用于并发或按模块管理，具体以版本为准。
- **gas 被拆成多段**：验证阶段的 gas、执行阶段的 gas、预验证 gas、Paymaster 的验证与 `postOp` gas。Bundler 要靠这些限额决定是否接收，以及防止某一步无限消耗。

### 2. EntryPoint：唯一入口与结算中心

EntryPoint 做的事情可以概括为「**校验 → 执行 → 收钱**」。它的核心接口通常包括：

- `handleOps(UserOperation[] ops, address payable beneficiary)`：处理一批操作，把补偿付给 `beneficiary`（通常是 Bundler 的地址）。
- `handleAggregatedOps(...)`：带聚合签名的版本。
- `getNonce(sender, key)`：查询账户当前 nonce。
- 存款管理：实体（账户或 Paymaster）可以在 EntryPoint 里存 ETH，用于预付 gas 或支付结算。

它对账户的调用主要有两个：

- `validateUserOp(userOp, userOpHash, missingAccountFunds)`：账户验证签名、nonce，并把需要预付的 gas 存入 EntryPoint。返回值 `validationData` 可以表示签名失败、`validUntil`、`validAfter`，以及可选的 Aggregator 地址。
- 执行账户的 `callData`：这一步通常由账户的 `execute` / `executeBatch` 等函数完成，**必须限制只有 EntryPoint 或授权入口可以调用**。

EntryPoint 本身没有「账户的所有权」，它只是按规则搬运和结算。所以智能账户在选择 EntryPoint 时有安全风险：如果你信任的 EntryPoint 有漏洞，账户资产就危险。主流的账户实现会绑定某几个经过审计的 EntryPoint 版本。

### 3. Bundler：模拟、验证、执行

Bundler 是 ERC-4337 里最像「基础设施」的部分。它的工作分为三段：

**（1）模拟与估算**

- 钱包通常先调用 `eth_estimateUserOperationGas`，Bundler 会运行一次模拟，返回各段 gas 限额的建议值。
- 模拟包含验证阶段（签名、nonce、prefund、Paymaster 是否愿意付）和执行阶段（callData 是否 revert）。
- 如果模拟阶段失败，Bundler 直接拒绝，不会上链。

**（2）进入 mempool 与挑选**

- 通过模拟的 UserOperation 进入 Bundler 自己的 mempool（ERC-4337 的 alt mempool）。
- Bundler 会按手续费、实体声誉、op 大小、是否可能挤占资源等因素排序和限流。
- 为了让自己模拟的结果尽量接近链上结果，ERC-4337 对验证阶段能访问哪些存储、能使用哪些操作码做了限制（具体规则随版本变化）。

**（3）打包上链与收钱**

- Bundler 用自己的 EOA 发一笔普通交易，调用 `EntryPoint.handleOps(ops, beneficiary)`。
- 交易成功后，EntryPoint 从账户或 Paymaster 的存款里扣除实际 gas 成本并付给 `beneficiary`；Bundler 赚的是其中的优先费部分。
- 交易失败或部分操作失败，Bundler 仍要承担 L1 gas 成本，所以它必须严格模拟、及时剔除不赚钱或高风险的操作。

Bundler 的信任边界要记清楚：**它不能伪造签名，但它可以决定不打包你的操作，也可以看到你未上链的操作内容。** 它不是一个去中心化的协议角色，而是一类可以竞争的链下服务。

### 4. Paymaster：Gas 抽象的落点

Paymaster 让「用户操作」和「用户自己付 gas」解耦。它的典型流程是：

```text
用户 UserOperation 指定 paymaster 地址和数据
        │
        ▼
EntryPoint 调用 validatePaymasterUserOp(userOp, userOpHash, maxCost)
   → 返回 context 与 validationData
   → 同时检查 Paymaster 在 EntryPoint 的存款是否足够
        │
        ▼
账户执行 callData
        │
        ▼
EntryPoint 调用 postOp(mode, context, actualGasCost, actualUserOpFeePerGas)
   → 结算实际费用（例如从用户处扣 ERC-20，或记账）
```

Paymaster 的常见用法：

- **赞助**：应用方为符合条件（比如只调用自家合约、只兑换自家代币）的操作付 gas；
- **ERC-20 付 gas**：用户用 USDC 等代币支付，Paymaster 收取代币并承担 ETH 成本；
- **活动与增长**：新用户前几笔操作免 gas。

Paymaster 的安全压力非常大：它的存款是共享的，任何人都可能尝试构造操作来消耗它。验证函数必须检查「谁在什么条件下可以用、最多用多少、gas 上限多少」，`postOp` 里的外部调用还要防重入和回滚风险。第 7 章会专门讲 Paymaster 滥用与重入。

### 5. Factory、SmartAccount 与 Aggregator

**Factory 与反事实账户**

智能账户不必在用户注册时立即部署。常见做法是：

1. Factory 根据 `(owner, salt)` 用 CREATE2 算出一个确定地址；
2. 用户先往这个地址收币，或直接发起第一笔操作；
3. 第一笔 UserOperation 带上 Factory 地址与初始化参数；
4. EntryPoint 在验证阶段先调用 Factory 部署账户，再调用 `validateUserOp`。

这里有两个工程点：**账户地址必须在部署前后一致**；**初始化必须和首次验证在同一笔交易里完成**，否则攻击者可能抢先初始化这个地址。

**Aggregator**

当账户希望使用更复杂的签名方案（例如多个签名聚合为一个证明）时，`validateUserOp` 的返回值可以带上一个 Aggregator 地址。EntryPoint 会用 `handleAggregatedOps` 把一批 UserOperation 交给 Aggregator 的 `validateSignatures` 统一验证。普通 ECDSA 或 Passkey 账户通常不需要它。

### 6. 版本演进：v0.6、v0.7、v0.8 要怎么看

ERC-4337 的实现一直在演进，阅读资料时最容易踩的坑就是「拿旧版本的字段去套新版本的代码」。你可以先建立一个粗粒度地图：

| 版本 | 可以怎样理解 | 接入时的注意事项 |
|---|---|---|
| v0.6 | 早期被广泛采用的一版，很多教程和工具从它开始 | 字段与打包方式与后续不同，别混用 ABI |
| v0.7 | 引入打包结构、gas 计量与 nonce 管理等方面的改进 | 读 `PackedUserOperation` 与 EntryPoint 接口以这一版为准 |
| v0.8 | 继续演进，并增加对 EIP-7702 委托账户的支持 | 具体字段与支持情况以参考仓库的发布说明为准 |

「v0.7 引入了 PackedUserOperation」「v0.8 增加了 7702 支持」是帮助记忆的粗略坐标，**细节一定要回到 eth-infinitism/account-abstraction 仓库和你实际使用的 EntryPoint 版本核对**。另外，每个 EntryPoint 主版本通常部署在不同地址，前端的 `eth_supportedEntryPoints`、SDK 配置和合约里绑定的地址必须一致，否则会出现「签名验得过但地址没代码」之类的怪问题。

## 工程判断

### 判断一：出问题先定位在哪一层

| 现象 | 可能停在哪一层 | 先查什么 |
|---|---|---|
| 钱包弹出后马上报错 | 钱包 / SDK 构造 | 参数、ABI、链 ID、EntryPoint 版本 |
| Bundler 直接拒绝，没有 tx hash | 模拟阶段 | 签名、nonce、gas 估算、Paymaster 是否愿意付 |
| 错误码是 `AA21` 一类 | 验证阶段 | prefund、账户余额、Paymaster 存款 |
| 错误码是 `AA24` / `AA25` 一类 | 验证阶段 | 签名是否对 userOpHash、nonce 是否过期 |
| 错误码是 `AA31` / `AA33` 一类 | Paymaster 验证 | 存款、策略、`validatePaymasterUserOp` 是否 revert |
| 上链成功但操作失败 | 执行阶段 | `callData` 内哪一笔 revert，看 trace |
| 一直查不到回执 | Bundler / mempool | 是否被丢弃、是否还在等待、换 Bundler 试试 |
| receipt 拿到了但前端没更新 | 前端消费 | 轮询的是 userOpHash 还是 txHash，事件是否解析 |

### 判断二：选 ERC-4337、EIP-7702 还是 EIP-5792

| 你的问题 | 更适合先看 |
|---|---|
| 从零做新用户智能账户，需要模块化、代付、批量 | ERC-4337 |
| 老用户不愿换地址，想原地获得可编程能力 | EIP-7702（可叠加 4337） |
| 只需要让钱包一次发多笔调用，且钱包已经支持 | EIP-5792 |
| 想要代付但不想引入 Bundler | 可以看钱包/7702 路线是否支持，或 4337 + Paymaster |

### 判断三：接入 ERC-4337 的检查清单

- [ ] 账户、SDK、Paymaster 与 Bundler 使用的是同一个 EntryPoint 版本和地址。
- [ ] 已确认目标链上 EntryPoint、Factory 与 Paymaster 都已部署且有足够存款。
- [ ] 账户未部署时，第一笔操作的 `factory` / 初始化参数能正确算出同一地址。
- [ ] 账户的 `validateUserOp` 和 `execute` 都严格限制调用者（EntryPoint、自身或授权模块）。
- [ ] 前端同时跟踪 userOpHash 与最终 tx hash，轮询有超时与重试。
- [ ] 对 Bundler 拒绝、验证失败、执行失败三种情况有不同提示。
- [ ] Paymaster 策略在链上校验，而不是只靠前端限制。
- [ ] 签名内容对用户可读：至少能看出「这次操作会调用哪些合约、谁付 gas」。

### 判断四：三个常见误区

- **误区一：UserOperation 就是交易。** 它只是链下结构，最终仍由 Bundler 发一笔普通交易调用 EntryPoint。
- **误区二：Bundler 是可信的。** 它可以拒绝、延迟或观察你的操作；它不能伪造你的签名，但不代表它不会作恶。
- **误区三：EntryPoint 是「官方钱包」。** 它只是一个被账户信任的入口合约，本身不托管你的资产；资产始终在账户合约里。

总结一下：**ERC-4337 用 UserOperation 描述意图，用 EntryPoint 校验结算，用 Bundler 打包，用 Paymaster 付钱，用 Factory 部署账户。** 下一章我们钻进账户内部，看这些验证规则、模块和权限是怎样被组织起来的。
