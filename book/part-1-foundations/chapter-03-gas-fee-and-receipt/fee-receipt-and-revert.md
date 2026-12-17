# 费用、回执与失败语义

## 先理解什么

很多前端开发第一次接触链上费用时，脑子里往往只有一句模糊印象：「发交易要付手续费，失败了应该不扣钱吧？」再往后看区块浏览器，又会看到一堆字段：`gas limit`、`gas used`、`base fee`、`priority fee`、`status`、`logs`、`revert reason`。它们散落在不同页面里，很难拼成一幅完整的图。

先用你熟悉的前端场景对照一下：调用一个付费 API，你看到的是一个价格；请求失败，通常不会扣费；错误信息里一般会有一个明确的 `message`。链上交易完全不按这个剧本走。

首先，你签名时看到的费用不是「最终价格」，而是「你愿意接受的规则和上限」。最终花多少，要等交易打进区块、执行完毕才知道。其次，交易失败时，业务状态确实会回滚，但你已经消耗的计算和存储资源不会退费；甚至在很多情况下，失败的交易比成功的交易还要贵。再次，交易失败的原因不只有一个入口：可能在钱包里就被你点了拒绝，可能被 RPC 节点在广播前直接拒绝，可能被打包进区块后执行回滚，也可能执行成功了但业务结果不是你以为的那样。

这一章的最小研究对象，是把一笔交易拆成三段来看：

- **执行前**：你给这次执行准备了什么资源预算和价格规则。
- **执行中**：EVM 是按什么条件判断成功或失败，失败时到底撤销了什么。
- **执行后**：receipt 留下了哪些事实，又能支撑你做哪些判断、不能支撑哪些判断。

### 先把几个词钉牢

**Gas 上限（Gas Limit）**：是你愿意为这次执行预留的最大 gas 数量，也就是一笔交易最多能消耗多少计算和存储资源。它存在，是为了防止一段代码无限循环或异常昂贵，拖垮整个网络，同时让用户对自己的支出有硬上限。工程上这意味着 gas limit 过低会让本来正确的逻辑中途耗尽 gas 而失败；设得更高只是给执行留空间，未用完的部分不会向你收费。

**基础费（Base Fee）**：是当前区块对每单位 gas 要求的底价，由协议根据上一个区块的拥堵程度自动调整，并且会被销毁，不进任何人的口袋。它存在，是为了让区块空间的价格随供需自动调节，而不需要人工拍脑袋定价。工程上这意味着你的交易要能被收录，`maxFeePerGas` 至少要能覆盖当时的 base fee；base fee 上涨过快时，即使你愿意给小费，交易也可能暂时不具备被打包的资格。

**优先费（Priority Fee）**：是你额外愿意付给打包者的每单位 gas 小费，用来让交易在同样合格的交易里更有竞争力。它存在，是因为打包者要在有限区块空间里挑选交易，需要经济激励。工程上这意味着网络拥堵时，基础费决定「能不能上车」，优先费决定「排得多靠前」；加速一笔卡住的交易，通常就是在同 nonce 下提高优先费或提高总价上限。

**回执（Receipt）**：是交易被打包执行之后留下的一份结果摘要，记录 `status`、`gasUsed`、`effectiveGasPrice`、区块位置、logs 等字段。它存在，是因为前端、索引器和钱包需要一个统一的地方判断「这笔交易到底有没有上链、成功了没有、花了多少」。工程上这意味着 receipt 是执行结果的官方凭证，但它只负责摘要，不负责解释业务；`status` 失败不会自动告诉你哪一行 revert 了。

**回滚（Revert）**：是 EVM 执行过程中触发的失败语义：本次执行里发生的状态修改和日志全部撤销，但已经消耗的 gas 照常扣除。它存在，是为了让合约能「要么全部生效，要么全部不生效」，避免留下做到一半的脏状态。工程上这意味着回滚不是「什么都没发生」：发送者的 nonce 会增加，gas 会被扣掉，链上会留下一条 `status = 0` 的交易记录，只是你不想让它发生的业务状态变化被还原了。

### 先建立一个最小模型

先把一笔交易从「报价」到「结算」的链条画出来：

```text
发送前（你签名的字段）
  gasLimit × maxFeePerGas      ← 最坏情况下你允许冻结的余额上限
  maxPriorityFeePerGas         ← 给打包者的小费上限
        │
        ▼
区块打包
  本区块 baseFeePerGas         ← 协议定的底价，会被销毁
  实际单价 = min(maxFeePerGas, baseFeePerGas + maxPriorityFeePerGas)
        │
        ▼
EVM 执行
  ├─ 成功：状态修改生效，发出日志
  └─ 回滚：状态修改和日志全部撤销，已用 gas 不退
        │
        ▼
Receipt（结案报告）
  status、gasUsed、effectiveGasPrice、blockNumber、logs
  实际花费 = gasUsed × effectiveGasPrice
```

这张图记住两件事就够了：`maxFeePerGas` 与 `gasLimit` 的组合决定你「最多可能花多少」；`gasUsed` 与 `effectiveGasPrice` 的乘积决定你「实际花了多少」。两者之间通常差得很远，前端有责任把「上限」和「预计」分开讲清楚。

### 一个具体的例子：一笔 swap 的账是怎么算出来的

假设当前区块的 `baseFeePerGas` 是 20 gwei，你设置的 `maxPriorityFeePerGas` 是 2 gwei，`maxFeePerGas` 是 30 gwei，钱包给出的 `gasLimit` 是 150,000。交易执行后实际使用了 100,000 gas：

```ts
const hash = await walletClient.writeContract({
  account,
  address: routerAddress,
  abi: routerAbi,
  functionName: "swapExactTokensForTokens",
  args: [amountIn, amountOutMin, path, account.address, deadline],
});

const receipt = await publicClient.waitForTransactionReceipt({ hash });

if (receipt.status === "reverted") {
  console.log("执行回滚：状态没变，但 gas 已经消耗");
} else {
  const paid = receipt.gasUsed * receipt.effectiveGasPrice;
  console.log("实际花费（wei）：", paid);
}
```

按图算一遍：`effectiveGasPrice = min(30, 20 + 2) = 22 gwei`；实际花费是 `100,000 × 22 gwei = 0.0022 ETH`。但钱包在发送前通常需要保证你的余额至少能覆盖最坏情况：`150,000 × 30 gwei = 0.0045 ETH`，再加上交易里附带转出的代币或 ETH。最后实际扣掉的仍然是 0.0022 ETH，多冻结的部分不会真的花掉。

如果这笔交易执行到一半被发现滑点不满足而 `revert`，你得到的是一条 `status = 0` 的 receipt：代币没有换走，池子状态没有被改动，但上面那 100,000 gas 对应的费用仍然会被扣掉；具体在哪一行失败，receipt 本身不会告诉你，需要去看 revert 数据或交易 trace。

## 为什么重要

费用、回执和回滚不是「区块浏览器上的几个标签」，它们会直接改变你做前端、做排障、做合约阅读时的判断方式。

### 它决定你能不能给用户讲清楚「要花多少钱」

不懂这套模型的前端，只会把钱包返回的一个「estimated fee」直接展示给用户。问题是这个数字可能是按 `gasLimit × maxFeePerGas` 算出的最坏上限，也可能是按当前 base fee 估的典型值，不同钱包口径还不一样。用户看到 0.0045 ETH 被吓一跳，实际只花了 0.0022 ETH；或者看到 0.002 ETH，结果网络一堵，实际花了 0.006 ETH。把「最多可能」和「预计实际」分开，是链上产品最基本的诚实。

### 它决定你怎么解释失败

「交易失败了」在链上至少有四层含义：用户拒绝签名、节点在广播前拒绝、交易上链后执行回滚、交易上链成功但业务结果不符合预期。不做这层区分，用户会把所有问题都理解成「这个网站坏了」，你也会把 `status = 0` 和「余额不足」「nonce 太低」混在一起查。真正能指导修复的，是知道失败停在哪一层、有没有 receipt、gas 是否被扣。

### 它决定你怎么看 gas 消耗与失败成本

`gasUsed` 接近 `gasLimit` 往往意味着执行耗尽了 gas，而不是逻辑主动 revert；`status = 0` 且 `gasUsed` 很小，可能是执行刚开始就碰到条件不满足。把这两个字段放在一起看，能很快区分「gas 设少了」和「合约条件不满足」。同样，失败交易照样扣费，意味着你不能在前端随便让用户「先发一笔试试」；失败是有真实成本的。

### 它决定你读合约源码的方式

合约里的 `require`、`revert`、自定义错误（custom error）、`assert` 不是同一种表达。`require` 是面向调用者的前置条件失败，通常会带上原因；`revert CustomError()` 是更省 gas、可被 ABI 解码的结构化失败；`assert` 更接近「不变量被破坏」，正常情况下不应该发生。读源码时把这些失败路径和 receipt 里的状态、revert 数据对应起来，你才能判断一笔交易为什么会失败、失败是否可预期。

### 它决定你理解日志和回执的边界

logs 只会在执行成功时保留下来；一旦交易回滚，前面已经 `emit` 的日志也会被一起撤销，不会出现在 receipt 里。很多前端以为「先监听事件，失败了也会有日志」——不会。除此之外，receipt 只证明「这笔交易在某个区块里被执行过」，不证明它已经不可逆；确认数和重组是第 5 章要接着讲的事。

## 核心机制

### 1. Gas Limit 是预算上限，gasUsed 才是结算金额

发送交易时设置的 `gasLimit`，本质上是给这次执行准备的「最多能烧多少 gas」的额度。它包含两部分：一笔固定起步价（普通转账约 21,000 gas，合约调用还要加上 calldata 的字节费用），再加上执行字节码时每条指令、每次读写 storage 的开销。

执行结束后，真正消耗的是 `gasUsed`：

- 如果执行顺利结束，没用完的 gas 会退回，不需要为剩余部分付费。
- 如果执行中途因为 gas 不够而耗尽（out of gas），交易会失败；如果是最外层执行耗尽，基本会把这笔交易设定的 gas limit 烧完。
- 如果执行主动 `revert`，剩余 gas 会退回，但已经执行掉的部分照样收费。

这也是一个非常常见的误解来源：用户看到 gas limit 是 150,000，就以为要付 150,000 的钱；实际上可能只用了 60,000。反过来，如果前端手动把 gas limit 压得太低——比如为了「省手续费」把 estimate 的结果原样当上限，状态在打包前稍微变化，执行路径多写了一个 storage 槽位，就可能在你以为一切正常时 out of gas。

**工程含义**：不要把 gas limit 当报价，它只是防止无限消耗的安全阀。正常流程应该以 `estimateGas` 的结果为基线，再留合理余量（例如 10%～30%，视操作复杂度而定）；排查失败时，把 `gasUsed` 和 `gasLimit` 对比，如果两者非常接近，先怀疑 gas 不足，而不是合约逻辑写错。

### 2. EIP-1559：基础费、优先费和价格上限

现代以太坊主网交易（Type 2）把 gas 价格拆成了三个字段，理解它们的关键是记住一条公式：

```text
effectiveGasPrice = min(maxFeePerGas, baseFeePerGas + maxPriorityFeePerGas)
实际费用 = gasUsed × effectiveGasPrice
```

逐个看：

- `baseFeePerGas` 由协议按上一个区块的 gas 使用率自动调整，每单位 gas 的基础费会被直接销毁。
- `maxPriorityFeePerGas` 是你愿意给打包者的每单位 gas 小费，是「竞争排位」的部分。
- `maxFeePerGas` 是你愿意支付的每单位 gas 总价上限，包含基础费和小费。

如果当前 base fee 是 20 gwei，你设 `maxPriorityFeePerGas = 2 gwei`、`maxFeePerGas = 30 gwei`，那么有效单价是 `min(30, 22) = 22 gwei`。如果区块突然拥堵，base fee 涨到 29 gwei，有效单价会变成 `min(30, 31) = 30 gwei`，你的小费只剩 1 gwei。如果 base fee 涨到 35 gwei，超过了你的 `maxFeePerGas`，这笔交易就暂时不能被收录，要等 base fee 回落或重新发一笔更高上限的交易。

需要补充的是，在部分 L2 上（比如 OP Stack、Arbitrum 等），费用除了执行 gas 之外还会有一项 L1 数据费，公式和主网不完全一样。读 receipt 时要以那条链的规则为准，不能把所有链都套成主网公式。

**工程含义**：前端展示费用时，最好同时给出两个数：「预计花费」按当前 base fee 加合理小费估算；「最高可能」按 `gasLimit × maxFeePerGas` 计算。设置上限时，`maxFeePerGas` 不要恰好贴着当前 base fee，否则网络稍微波动就会卡住；`maxPriorityFeePerGas` 决定拥堵时的竞争力。两者都需要在「不至于多冻结」和「不至于一直 pending」之间取平衡。

### 3. Receipt 是结案报告，不是失败原因说明书

交易被打包后，节点会返回一份 receipt。原始 JSON-RPC 里它长这样（节选）：

```json
{
  "transactionHash": "0x...",
  "blockNumber": "0x1234",
  "from": "0x...",
  "to": "0x...",
  "status": "0x1",
  "gasUsed": "0x186a0",
  "effectiveGasPrice": "0x51f4d5c00",
  "logs": []
}
```

最值得先看的字段是：

- `status`：`0x1` 表示执行成功，`0x0` 表示执行回滚。`viem` 会把它格式化成 `success` 或 `reverted`。
- `gasUsed`：实际消耗的 gas。
- `effectiveGasPrice`：这笔交易实际结算的每单位 gas 价格。
- `blockNumber` / `blockHash`：交易落在哪个区块里。
- `logs`：执行成功时产生的日志记录。
- `contractAddress`：部署合约的交易里，新合约的地址。

receipt 能回答的是「这笔交易有没有被区块收录、执行结果是成功还是失败、用了多少 gas、落在哪个块」。它不能回答的是「为什么失败」「业务上是否达成了用户意图」「这个结果还会不会被重组」。`status = 0` 只是一个结果标记；要定位原因，需要看 revert 数据，或者在 trace 里逐层看是哪一步 `REVERT` 了。

另一个常见误读是「status = 1 就代表业务成功」。假设合约内部调用了一个外部协议，用低级调用吞掉了对方的失败并返回 false，或者业务上需要同时满足两个条件但合约只检查了其中一个，那么 receipt 仍然会是 success，但你的业务预期并没有达成。receipt 只证明执行没有回滚，不证明执行符合你的业务目标。

**工程含义**：前端处理 receipt 时，第一步看 `status` 和 `logs`，第二步回到合约状态或业务返回值确认最终结果。不要把 `status = 1` 直接等同于「用户的操作已经生效」；也不要在 `status = 0` 时只提示「交易失败」，有条件的话应解码 revert 信息或引导用户查看 trace。

### 4. Revert 回滚状态，但不回滚已经消耗的资源

`revert` 是 EVM 明确表达的「这次执行失败」语义。它的边界比很多人想的更清晰，也更反直觉。

**会回滚的**：

- 本次交易执行过程中改写的合约 storage；
- 执行过程中发出的日志（哪怕前面已经 `emit` 过，也会被丢弃）；
- 执行过程中发生的 ETH 或代币转账；
- 内部调用链上已经完成的状态修改。

**不会回滚的**：

- 发送者账户的 nonce 仍然会加一——因为交易确实被区块执行过了；
- 已经消耗的 gas 仍然要付；
- 这笔交易会留在区块里，留下一条 `status = 0` 的记录。

在 Solidity 里，触发失败的常见方式有三种：

```solidity
require(amount <= balance, "insufficient balance"); // 前置条件不满足
revert InsufficientBalance(amount, balance);       // 自定义错误，更省 gas
assert(totalSupply >= burned);                     // 不变量被破坏，通常是 bug
```

`require` 和 `revert` 都会带上失败数据；自定义错误（custom error）的失败数据是 4 字节选择器加参数，比字符串更省 gas，也更适合前端按 ABI 解码。`assert` 触发的是 Panic 类型错误，通常代表代码逻辑出现了不该出现的情况。

还要注意「内部失败被捕获」的情况：如果外层合约用 `try/catch` 捕获了内层调用失败，或者用低级 `call` 检查返回值后继续执行，那么内层调用虽然回滚了，整笔交易仍然可能成功。这时你看到的是 `status = 1`，但某一段执行其实已经失败了，而且那一段消耗的 gas 不会凭空消失。

**工程含义**：排查失败交易时，先判断是「整笔回滚」还是「内部调用失败被捕获」。整笔回滚看 `status = 0` 和 trace；被捕获的内部失败看事件、返回值和合约分支。设计合约时，`require`、自定义错误和 `assert` 要各用其位，不能把本该对外解释的条件失败写成 `assert`。

### 5. 有些失败根本没有 receipt：先分清失败发生在哪一层

用户说「交易失败」时，不要立刻打开 `waitForTransactionReceipt`。在真正的链上执行之前，失败可能已经发生了好几次：

| 失败层 | 典型现象 | 有没有 receipt | nonce 是否消耗 | 是否扣 gas |
|---|---|---|---|---|
| 钱包内拒绝 | 用户点「取消」，或钱包拦截 | 没有 | 不消耗 | 不扣 |
| 广播前被 RPC 拒绝 | `nonce too low`、`insufficient funds`、`intrinsic gas too low`、`max fee per gas less than block base fee` 等 | 没有 | 不消耗 | 不扣 |
| 交易被丢弃 | 长时间 pending 后从池子里消失，或同 nonce 被替换 | 没有 | 不消耗（旧交易） | 不扣 |
| 已打包但执行回滚 | receipt `status = 0`，区块里有这笔交易 | 有 | 已消耗 | 已扣 |
| 执行成功但业务不符 | receipt `status = 1`，但状态、余额或事件不是预期 | 有 | 已消耗 | 已扣 |

这张表的意义在于：同样是「失败」，处理方式完全不同。钱包拒绝要引导用户重新确认；RPC 拒绝要读懂错误并修复参数或 nonce；pending 过久要考虑加速或替换；执行回滚要查合约条件、拉 trace、解码 revert 数据；业务不符则要重新核对 ABI 参数、事件和状态读取。

其中「广播前被 RPC 拒绝」经常被前端忽略。比如 gas 上限设得低于交易的 intrinsic gas（一笔普通 ETH 转账至少需要 21,000），或者余额不足以覆盖 `value + gasLimit × maxFeePerGas`，交易连交易池都进不去，更不会有 receipt。此时如果前端还在傻等 `waitForTransactionReceipt`，用户看到的就是一个永远转圈的界面。

**工程含义**：前端的错误处理要按层拆分：签名前校验、广播时捕获 RPC 错误、广播后等待 receipt、拿到 receipt 后校验业务状态。每一层的错误文案应该不同，不能把所有异常都塞进一个「交易失败，请重试」。重试也要分清楚：被 RPC 拒绝的参数重试一百次也还是失败；已经上链回滚的交易重试则可能需要先改条件或加授权。

### 6. 从费用估算到失败排查：把字段串成一条链

当你面对一笔具体交易时，可以按下面的顺序把字段串起来：

1. **发送前**：看 `estimateGas` 给出的量级、当前 `baseFeePerGas`、自己的 `maxFeePerGas` 和 `maxPriorityFeePerGas` 是否合理。如果 `maxFeePerGas` 低于当前 base fee，交易大概率会被节点拒绝或长时间不被打包。
2. **拿到哈希后**：确认哈希来自钱包广播，不是本地构造；记录 `chainId`、账户、nonce 和交易哈希，恢复页面时还能继续追踪。
3. **拿到 receipt 后**：先看 `status`，再看 `gasUsed` 和 `gasLimit` 的关系，再看 `logs` 是否符合预期。如果 `status = reverted`，先判断是 gas 不足还是合约条件失败。
4. **需要继续定位时**：用 `debug_traceTransaction`、区块浏览器的 trace 视图，或者 Foundry 的 fork 复现来找到具体 revert 的调用帧和 revert 数据。revert 数据如果是 `0x08c379a0...`，说明是 `Error(string)`；以 `0x4e487b71` 开头的是 `Panic(uint256)`；其余 4 字节选择器通常是自定义错误，要用对应 ABI 解码。

```ts
// 发送前：用估算结果留余量，而不是把估算值当铁板钉钉
const gas = await publicClient.estimateContractGas({ ...request, account });
const gasLimit = (gas * 12n) / 10n; // 约 20% 余量

// 发送后：receipt 只给结果，不给原因
const receipt = await publicClient.waitForTransactionReceipt({ hash });
if (receipt.status === "reverted") {
  // 不要停在这里；继续拿 trace / revert 数据定位哪条 require 失败
}
```

**工程含义**：费用、receipt、revert 不是三个孤立主题，而是同一笔交易在「发送前—执行中—执行后」三个时刻的不同视图。把字段按时间顺序串起来，你在排查时就不会迷路：是在报价阶段就错了，是在广播阶段被拒了，还是执行阶段真的回滚了。

## 工程判断

以后遇到费用或失败相关的问题，可以拿下面这套框架直接套用。

### 遇到「交易失败」，先问这五句

1. **有没有拿到交易哈希？** 没有哈希，失败大概率发生在钱包签名或 RPC 广播之前。
2. **有没有 receipt？** 没有 receipt，说明交易没有被区块收录（或被丢弃）；有 receipt 才谈得上执行成功或回滚。
3. **`status` 是什么？** `reverted` 说明执行回滚，`success` 说明执行完成，但不等于业务一定达成。
4. **`gasUsed` 和 `gasLimit` 接近吗？** 非常接近，优先怀疑 gas 不足（out of gas）；差很多，更像是合约条件主动 revert。
5. **revert 数据或 trace 说了什么？** 拿到具体函数、条件和调用帧，才能判断是用户输入、授权、余额、滑点，还是合约自身状态。

### 给用户展示费用时的清单

- **区分「最高可能」与「预计」**：最高可能按 `gasLimit × maxFeePerGas`；预计按当前 base fee 加合理 tip 估算。
- **解释未用完会退回**：不要让用户误以为 gas limit 就是实际扣款。
- **失败也要收费**：尤其是回滚交易，提前说明，避免用户以为可以无限免费试错。
- **不要假装知道原因**：receipt 只给结果；能解码 revert 就展示结构化原因，不能解码就给出可执行的下一步（检查授权、余额、滑点、稍后重试）。
- **等待期间给确定感**：展示哈希、所在链、当前阶段；pending 时提供查看区块浏览器的入口，而不是只转圈。

### 合约与应用设计上的几个判断

| 场景 | 更合适的做法 | 原因 |
|---|---|---|
| 前置条件不满足 | `require` 或自定义错误 | 失败原因清晰，调用方可以解码 |
| 面向高级前端的失败提示 | 自定义错误（custom error） | 比长字符串省 gas，参数结构化 |
| 理论不会发生的内部不变量 | `assert` | 表示 bug，而不是普通用户错误 |
| 外部调用可能失败 | 显式检查返回值或 `try/catch` | 避免内部失败被吞掉后外层仍「成功」 |
| gas 估算很紧 | 留 10%～30% 余量 | 真实执行路径可能因状态变化而更贵 |
| 交易 pending 太久 | 先查 nonce 和手续费，再决定加速/取消 | 盲目重发会产生重复 nonce 或重复业务 |

### 三个常见误区

**误区一：失败就是什么都没发生。** 状态回滚是真的，但 nonce 增加、gas 扣除、区块里留下失败记录也是真的。失败有成本，也有痕迹。

**误区二：receipt 的 `status = 1` 等于业务成功。** 它只说明执行没有回滚；业务是否正确，要结合合约状态、事件和返回值确认。

**误区三：gas limit 就是实际手续费。** gas limit 是上限，实际花费是 `gasUsed × effectiveGasPrice`；未使用的 gas 会退回。反过来，gas limit 过低会让正常逻辑 out of gas。

### 收束

Gas fee 是你执行前的资源和价格承诺，receipt 是执行后的结果摘要，revert 是执行失败的语义表达。把这三者放回同一条时间线，你就能回答用户最关心也最容易被含糊过去的三个问题：这笔交易最多可能花多少、实际花了多少、失败到底发生在哪一层、接下来该怎么办。
