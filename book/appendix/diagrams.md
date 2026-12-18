# 核心模型图示集

这份图示集把全书最核心的 12 个模型压缩成纯文本图，适合在面试前默画、写代码前快速定位，或者读完一章后用来检查自己能不能“一图讲清”。

> 使用说明：站点没有安装 Mermaid 渲染插件，所以所有图都用纯 UTF-8 文本字符绘制。中文字符宽度略有差异，不影响语义；先自己画一遍，再看图下方的解读和对应章节。

## 1. 交易生命周期八阶段

```text
用户点击
   ├─① 参数组织 ── 前端确定函数、参数、单位、目标地址
   ├─② ABI 编码 ── 选择器 + 参数 → calldata 写入交易对象
   ├─③ 钱包签名 ── Signer 对具体交易对象签名
   ├─④ 广播传播 ── RPC 节点校验后扩散到 mempool
   ├─⑤ 排队打包 ── 打包者按 fee 与策略挑进区块
   ├─⑥ EVM 执行 ── 执行字节码，读写 storage，发 logs
   ├─⑦ 产出结果 ── 新状态 + receipt + stateRoot
   └─⑧ 结果消费 ── 前端 / 索引器读收据与日志更新界面
```

解读：一笔交易横跨前端、钱包、节点网络、出块者、EVM 和链下数据层六个系统。签完名只代表你授权了这份交易对象，拿到 tx hash 只代表节点收下了它，不等于上链成功。第 ⑥ 步 revert 会回滚状态修改，但已消耗的 gas 不退。排障时先把现象定位到某一步，再决定查哪里。

对应章节：[卷一第 1 章 交易心智模型](/part-1-foundations/chapter-01-transaction-mental-model/)（[从点击到状态变更](/part-1-foundations/chapter-01-transaction-mental-model/from-click-to-state)）

## 2. EVM 四个数据区域与调用上下文

```text
                    交易 / 外部调用
                          │
                          ▼
┌────────────────── 调用帧 Frame ──────────────────┐
│ code / storage / address(this) / msg.sender       │
│ msg.value / calldata（只读） ⇒ 执行引擎（opcode）    │
│  Stack：256 位操作栈     Memory：本次调用草稿纸       │
│  Storage：永久档案柜     结束后 memory 消失           │
└───────────────────────────────────────────────────┘
  CALL：换代码也换 storage   DELEGATECALL：换代码留 storage
  子帧 revert：只回滚子帧状态；返回数据 / logs / 新帧
```

解读：Stack 服务当前计算且深度有限，Memory 只在一次调用内存在，Calldata 只读，Storage 是每个合约自己的持久键值表。每次外部调用都会新建一个调用帧；`CALL` 切换代码、storage 与 `msg.sender`，`DELEGATECALL` 只换代码而保留当前 storage、`address(this)`、`msg.sender` 和 `msg.value`。子帧回滚只撤销子帧的状态修改，调用方可以接住失败继续执行。重入、代理和 `delegatecall` 的问题都源于这套上下文切换。

对应章节：[卷四第 1 章 EVM 执行模型](/part-4-evm/chapter-01-evm-execution-model/) · [卷四第 2 章 调用上下文](/part-4-evm/chapter-02-call-context-and-opcodes/)（[调用上下文怎样改变语义](/part-4-evm/chapter-02-call-context-and-opcodes/call-context)）

## 3. value / memory / calldata / storage 在函数调用中的流动

```text
调用方（EOA 或合约）
   │ 交易 data（calldata）+ value
   ▼
Contract A
  ├─ calldata：参数只读输入
  ├─ memory / stack：本次调用的临时数据，结束后失效
  └─ storage：A 的长期状态
      │ CALL{value: v}(重新 ABI 编码后的 data)
      ▼
Contract B：msg.sender = A，msg.value = v（不自动跟随）
            calldata 是新编码的数据；memory、storage 都属于 B
```

解读：`msg.value` 属于当前调用帧，A 收到 1 ETH 后再调用 B 时如果不显式转发，B 看到的 `msg.value` 就是 0。memory 不会跨调用保留，合约之间传递的是 ABI 编码后的新 calldata。存储写入只落在当前上下文的 storage：普通调用写目标合约，`delegatecall` 写调用方自己的 storage。这也是为什么只读参数用 `calldata` 更省，而 `delegatecall` 必须严格对齐 storage 布局。

对应章节：[卷二第 1 章 Solidity 与状态基础](/part-2-solidity/chapter-01-solidity-state-foundations/) · [卷四第 1 章 STORAGE、MEMORY 与 CALLDATA](/part-4-evm/chapter-01-evm-execution-model/storage-memory-calldata)

## 4. Storage slot 布局与 packing

```text
slot 0  [ totalSupply ................................ 32 bytes ]
slot 1  [ owner 20B | paused 1B | nonce 8B | 空 3B ]  ← 打包
slot 2  [ a 16B | b 16B ]                             ← 打包
slot 3  [ mapping 锚点：本身不存值 ]
             └─ balance[alice] = keccak256(abi.encode(alice, 3))
slot 4  [ list.length ]
             └─ list[0] = keccak256(abi.encode(uint256(4))) + 0
slot 5  [ 短字符串内联存 / 长字符串存元数据 ]
slot 6  [ __gap[45] ... ]                             ← 升级预留

constant / immutable ── 不占 storage（immutable 写进 runtime code）
```

解读：EVM storage 是一张从 0 开始、每格 32 字节的扁平表，编译器按声明与继承顺序线性分配槽位。多个小于 32 字节的变量按顺序打包进同一槽，省的是槽位与冷访问次数；但单独修改其中一个小字段时，编译器通常要读整槽再写回。mapping 和动态数组的元素位置由 Keccak 哈希派生，所以 mapping 无法遍历。布局一旦部署就是外部契约，升级时插入字段、改类型或改继承顺序都会让旧数据被新代码误读。

对应章节：[卷四第 3 章 存储布局与 Slot](/part-4-evm/chapter-03-storage-slots-and-layout/)（[状态布局怎样映射到 Slot](/part-4-evm/chapter-03-storage-slots-and-layout/how-layout-maps-to-slots)） · [卷五第 2 章 Storage 布局与 Packing](/part-5-gas/chapter-02-storage-layout-and-packing/)

## 5. 一笔交易从签名到 receipt / stateRoot

```text
EOA 私钥 ──签名（摘要绑定 chainId、nonce、to、value、data、gas、fee）──▶ 已签名交易
                                                                   │ 广播
                                                                   ▼
节点校验（签名、nonce、余额、gas）──▶ Mempool ──▶ 打包者 ──▶ Block N ──▶ EVM 按顺序执行
                                                                   │
                                          ┌────────────────────────┴────────────┐
                                          ▼                                     ▼
                        成功：写入新状态，status = 1                  失败：回滚状态，status = 0
                        receipt 记录 status / gasUsed / logs           gas 照扣，日志不保留
                                          │                                     │
                                          └─────────────────┬───────────────────┘
                                                            ▼
                                     Receipts Root 写进区块头；State Root 承诺全局新状态
```

解读：交易对象在签名前必须完整组装，任何一个字段变化都会让签名失效。节点校验通过只代表交易进入 mempool，被打包后才进入执行。执行结果分成两份：receipt 记录这笔交易的状态、gas 和日志，state root 是所有账户新状态的全局承诺。receipt 被纳入 receipts root 并写进区块头，前端就能用 receipt 和日志确认“发生了什么”，用 state root 和块标签读取“现在状态是什么”。

对应章节：[卷七第 1 章 交易、区块与状态](/part-7-ethereum-internals/chapter-01-transaction-block-state/)（[交易、区块与状态闭环](/part-7-ethereum-internals/chapter-01-transaction-block-state/transaction-block-state)） · [卷七第 3 章 Trie 与 State Root](/part-7-ethereum-internals/chapter-03-trie-and-state-root/)

## 6. 最终性与 reorg 确认深度

```text
时间 ───────────────────────────────────────────────────▶ 最终性
块号   N    N+1  N+2  N+3  ...  N+12  ...  safe 检查点 ...  finalized
       │     │    │    │
       │     └────┴────┴── 后续区块累加，回滚概率下降
       └─ 竞争分叉：N ── A1 ── A2（原链）
                    └── B1 ── B2'（更重分支）
                               ▲
                         共同祖先前移，被替换交易回到 mempool
区块标签：latest = 链头，可能回滚；safe = 已 justification 的检查点；
          finalized = 已最终化，推翻需约 1/3 质押被罚没
```

解读：确认数是一条风险曲线，不是协议规定的开关；每多一个后续区块，回滚概率下降，但在最终化之前都只是概率判断。共识层每个 epoch 32 个 slot，通常约两个 epoch（约 13 分钟）达到最终性，届时安全性从概率变成可追责的经济安全。`finalized` 保证安全性，不保证活性：超过 1/3 验证者离线时可能停止最终化，但链仍可能出块。前端和索引器应按业务分级选择 `latest`、`safe` 与 `finalized`，并把 reorg 当作常态处理。

对应章节：[卷七第 2 章 Mempool、重组与最终性](/part-7-ethereum-internals/chapter-02-mempool-reorg-and-finality/)（[Mempool、重组与确认语义](/part-7-ethereum-internals/chapter-02-mempool-reorg-and-finality/mempool-finality)） · [卷七第 5 章 共识、验证者与最终性](/part-7-ethereum-internals/chapter-05-consensus-validators-and-finality/)

## 7. 恒定乘积 AMM 曲线与价格影响

```text
USDC
  ▲
  │● A（100 ETH，200,000 USDC）  当前价格 = 200,000 / 100 = 2,000
  │ ╲
  │   ╲  卖出 Δx = 10 ETH（扣 0.3% 手续费后参与定价）
  │     ╲
  │       ● B（110 ETH，约 181,868 USDC）  池内新价格 ≈ 1,653
  │         ╲__  曲线：x × y = k = 20,000,000
  └──────────────────────────────────────────▶ ETH

成交均价 ≈ 1,813 USDC / ETH；价格影响 ≈ 9.1%；手续费另计 ≈ 0.3%
```

解读：恒定乘积池没有订单簿，价格是储备比例的读数 `y / x`。一笔交易会沿曲线移动，所以“页面显示的池内价格”“预计成交均价”和“最少收到量”是三个不同的数。价格影响由这笔交易自己的规模造成，滑点还包含报价到上链之间池子被改变的部分，手续费则按比例留给 LP。大单不能靠调高滑点容忍度硬吃，应该拆单或走更深的聚合路由。

对应章节：[卷八第 2 章 AMM 与流动性池设计](/part-8-defi/chapter-02-amm-design/)（[池子定价与流动性直觉](/part-8-defi/chapter-02-amm-design/pool-pricing-and-liquidity)） · [卷九第 3 章 阅读 Uniswap V2](/part-9-protocol-reading/chapter-03-reading-uniswap-v2/)

## 8. 借贷健康因子与清算边界

```text
公式：HF = Σ(抵押数量 × 价格 × 清算阈值) / Σ(债务数量 × 价格)
示例：10 ETH，价格 2,000 USDC，清算阈值 80%，债务 12,000 USDC
      HF = (10 × 2,000 × 0.80) / 12,000 = 16,000 / 12,000 ≈ 1.33

  HF
 2.0 ┤  安全区
 1.33┤ ● 开仓
 1.0 ┼──────── 清算边界：HF < 1 可被清算 ────────
 0.8 ┤  危险区，清算人可部分清算并领取清算奖励
 0.0 └─────────────────────────────────────────▶
        1,200  1,400  1,500  1,800  2,000   ETH 价格（USDC）
清算价 = 债务 /（抵押数量 × 清算阈值）= 12,000 / 8 = 1,500 USDC
```

解读：健康因子把多笔抵押和多种债务压缩成一个所有参与者都能读懂的标量；分子用清算阈值而不是 LTV，因为协议不打算把抵押物按 100% 变现。ETH 价格下跌、债务利息累积、协议调低参数或预言机异常都会让 HF 下降。`HF < 1` 只是允许清算，不一定一次清完；部分清算比例不足时仓位可能在清算线附近来回摩擦。前端应同时展示可借额度、HF 和清算价，因为每个数字都直接来自状态与价格输入。

对应章节：[卷八第 3 章 借贷、抵押与清算](/part-8-defi/chapter-03-lending-collateral-and-liquidation/)（[健康度、抵押率与清算机制](/part-8-defi/chapter-03-lending-collateral-and-liquidation/health-factor-and-liquidation)） · [卷九第 4 章 Aave 借贷主线阅读法](/part-9-protocol-reading/chapter-04-reading-aave/)

## 9. Rollup 的交易发布 / 状态承诺 / 提款

```text
          ┌────────────── L2（执行层）──────────────┐
用户交易 ─▶│ Sequencer：排序 → L2 区块 → 更新 L2 状态  │
          └───────┬──────────────────┬──────────────┘
                  │ 数据发布（DA）    │ 状态承诺
                  │ calldata / blob  │ state root / batch root
                  ▼                  ▼
          ┌────────────── L1（结算层）──────────────┐
          │ Rollup 核心合约：锚定承诺、托管跨层资产     │
          │ 乐观：挑战窗口内可被 fraud proof 推翻     │
          │ zk  ：验证 validity proof 后接受新状态    │
          └──────────────────┬──────────────────────┘
                             ▼
提款 L2→L1：销毁 → 记录提款消息 → 生成证明 → 等挑战窗口或证明通过
             → L1 prove / finalize → 释放资产
存款 L1→L2：锁定资产 → 发出跨链消息 → L2 排序者读到后入账
```

解读：Rollup 不是“更快的链”，而是把执行留在 L2、把数据发布和状态承诺锚回 L1，并由 L1 合约托管跨层资产。乐观 Rollup 先接受状态承诺，留出典型 7 天的挑战窗口；zk Rollup 提交有效性证明，等待主要在证明生成与验证。存款相对快，提款慢是因为 L1 不能直接读 L2 状态，必须等 L2 状态被 L1 认可后再 prove 与 finalize。L2 浏览器显示的 confirmed 只是排序层承诺，不等于 L1 最终结算。

对应章节：[卷十三第 4 章 桥、提款与跨链消息](/part-13-l2-crosschain/chapter-04-bridges-and-withdrawals/) · [卷七第 7 章 Rollup、桥与结算层](/part-7-ethereum-internals/chapter-07-rollups-bridges-and-settlement/)（[L2 怎样复用 Ethereum 安全](/part-7-ethereum-internals/chapter-07-rollups-bridges-and-settlement/how-layer2-reuses-ethereum-security)）

## 10. 账户抽象交易流

```text
① 钱包 / dApp 构造 UserOperation（sender、nonce、callData、gas、paymaster、签名）
        │ eth_sendUserOperation
        ▼
② Bundler（链下）：模拟验证与执行 → 进入 bundler mempool → 打包
        │ 发普通交易：EntryPoint.handleOps(userOps, beneficiary)
        ▼
③ EntryPoint（链上单例）：
   a. factory 部署智能账户（若尚未部署）
   b. 账户 validateUserOp：验签、检查 nonce、预付 gas
   c. Paymaster.validatePaymasterUserOp（若指定代付）
   d. 账户执行 callData（可批量）→ e. Paymaster.postOp 结算 → f. 发事件
        │
        ▼
④ 取回执：eth_getUserOperationReceipt → 前端更新状态
```

解读：ERC-4337 把验证、执行、付费拆成角色协作，但链上只认 EntryPoint：真正让智能账户执行的是 EntryPoint 的调用，不是钱包或 Bundler。Bundler 在提交前会先模拟，所以很多前端看到的是 Bundler 拒绝，而不是链上 revert。Paymaster 的存款是共享的，必须限制谁在什么条件下能用、最多用多少，并防范 `postOp` 里的重入。EIP-7702 是协议层让 EOA 委托代码，ERC-4337 是链下编排层，两者可以组合而不是二选一。

对应章节：[卷十一第 3 章 ERC-4337：UserOperation 与 EntryPoint](/part-11-account-abstraction/chapter-03-erc-4337-useroperation/)（[ERC-4337：UserOperation 与 EntryPoint](/part-11-account-abstraction/chapter-03-erc-4337-useroperation/erc-4337-useroperation)） · [卷十一第 2 章 EIP-7702](/part-11-account-abstraction/chapter-02-eip-7702-delegation/)

## 11. 索引器数据管道

```text
链上节点 / RPC ──① 按区块范围拉取 logs / block header
   ▼
Ingest 摄取 ── 校验 chainId、blockNumber、blockHash，按日志顺序排队
   ▼
Decode 解码 ── topic0 识别事件，ABI 解码 indexed 参数与 data
   ▼
Apply 应用 ── 幂等写入：原始日志表 / 实体表 / 聚合表
   ▼
Checkpoint 游标 ── 同一事务推进“已处理区块 + blockHash + 日志位置”
   ▼
数据库 ──▶ API / 缓存 ──▶ 前端页面
              ▲
              └─ Reorg：父哈希不匹配 → 回溯共同祖先 → 回滚 → 重放
```

解读：索引器解决的是“链上状态不适合按业务维度直接扫”的问题，而不是替代节点做共识。最关键的两个词是可重放和幂等：同一条日志因为重试、回填或重组被处理两次，最终表里也不应多出一笔。Checkpoint 必须和数据在同一事务里推进，并同时记录区块哈希，否则重组后无法定位回滚点。回填与追赶要在顺序和哈希校验下衔接，查询层还要监控索引滞后并对关键数据对账。

对应章节：[卷十四第 1 章 从事件日志到可查询数据](/part-14-data-indexing/chapter-01-from-logs-to-indexed-data/)（[从事件日志到可查询数据](/part-14-data-indexing/chapter-01-from-logs-to-indexed-data/from-logs-to-indexed-data)） · [卷十四第 4 章 重组、回填与一致性](/part-14-data-indexing/chapter-04-reorgs-and-consistency/)

## 12. 形式化验证在测试金字塔中的位置

```text
           ▲ 成本更高、证据更强，但只针对明确模型与性质
┌──────────────────────────────────────────────┐
│ 形式化验证 / 符号执行：Halmos、Certora、Kontrol │  关键性质
├──────────────────────────────────────────────┤
│ 有状态不变量 / 属性测试：Foundry、Echidna、Medusa │  任意调用序列
├──────────────────────────────────────────────┤
│ 差分测试 / Fork 测试 / 集成测试                │  实现对比、真实状态
├──────────────────────────────────────────────┤
│ 单元测试 / 边界测试 / Fuzz                     │  已知路径、输入空间
├──────────────────────────────────────────────┤
│ 编译 / 静态分析 / 格式检查                     │  每次提交的门禁
└──────────────────────────────────────────────┘
CI：PR 跑底层 → 合并前跑不变量与 fork → 夜间长跑 corpus → 发布前形式化
```

解读：测试金字塔不是“越往上越高级”，而是成本、覆盖和证据强度不同的分层。底层检查快而便宜，适合每次提交都跑；状态机不变量和属性测试覆盖多步调用序列；形式化验证与符号执行在明确模型和假设下证明关键性质或给出反例。任何一层发现的问题，都要回流成确定的回归测试和更精确的不变量。工具给出绿灯只代表“在模型和规格内没找到反例”，不代表没有残余风险。

对应章节：[卷十六第 5 章 从测试到证明的工程流程](/part-16-testing-formal/chapter-05-testing-to-proof-workflow/)（[从测试到证明的工程流程](/part-16-testing-formal/chapter-05-testing-to-proof-workflow/testing-to-proof-workflow)） · [卷十六第 1 章 有状态不变量测试](/part-16-testing-formal/chapter-01-stateful-invariant-testing/) · [卷十六第 3 章 形式化验证入门](/part-16-testing-formal/chapter-03-formal-verification-basics/)
