# 第 2 章练习题参考答案

## 概念题

1. OP Stack 中：
   - Sequencer 由 `op-node` 的排序逻辑加上执行引擎（`op-geth`）承担，负责接收交易、排序并产出 L2 区块；Batcher 由 `op-batcher` 承担，把 L2 交易压缩后发到 L1 的 BatchInbox；
   - Proposer 由 `op-proposer` 承担，向 L1 提交 output root（当前通过 `DisputeGameFactory` 创建争议游戏体现）；
   - Challenger 由 `op-challenger` 承担，监控争议游戏并用 Cannon 参与故障证明。
2. Batch poster 提交的是「交易数据」（压缩后的 batch），让任何人都能从 L1 重建 L2 状态，对应 L1 的 `SequencerInbox`。
   Validator 提交的是「状态承诺」（assertion），并质押保证金参与争议，对应 L1 的 `Rollup` 合约。
   两者不能混淆：一个停的是数据可用性，另一个停的是状态结算与提现。
3. Prover 负责为一批 L2 执行生成有效性证明（zk proof）；L1 验证合约负责核验证明并认可新的状态根。
   证明者是信任面，因为如果证明者停机，确认和提现会延迟；如果证明系统或验证合约存在缺陷、升级密钥被滥用，攻击者可能绕过正确性检查。
4. 推导是从 L1 上发布的数据（交易 batch、blob 等）按确定规则重建出规范 L2 链的过程。
   L2 节点需要推导，是因为 Rollup 的安全性要求「即使运营方消失或作恶，别人也能只凭 L1 数据得到正确的 L2 状态」；推导也决定了哪条 L2 链是规范的。

## 分析题

1. 可能卡住的环节按顺序有：
   - L2 提款交易是否已发出并记录了消息（`L2ToL1MessagePasser`）；
   - Batcher 是否已把相关 L2 数据发布到 L1；
   - Proposer 是否已提交对应 output root / 争议游戏；
   - 7 天争议窗口是否已经结束；
   - 用户是否已经调用 prove（提交提款证明）；
   - 是否已经调用 finalize（窗口结束后领取资产）。
   任意一步缺失或延迟，都会表现为「L2 成功但提现未到账」。
2. 排序者停机时，L2 通常不会继续产生新区块（除非有备用排序者或去中心化排序设计）。
   用户能否绕过排序者取决于这条链的 L1 逃生通道：OP Stack 有 L1 deposit 入口，Arbitrum 有 `DelayedInbox`，用户可以把交易发到 L1 并在一段延迟后强制纳入；具体延迟、是否自动处理、以及排序者恢复后的行为需查官方文档。
3. 好处：
   - 复用经过实战检验的 OP Stack 合约、节点程序、标准桥与故障证明；
   - 开发者可以直接用熟悉的 OP Stack 文档和工具，生态迁移成本低。
   共同风险：
   - OP Stack 或其合约的共性缺陷会影响所有复用链；
   - 升级治理与安全委员会仍有共同依赖；同时 Base 自己的排序者、升级密钥与运营方仍是需要单独评估的信任面。
4. zkSync 走自研 zkEVM 与专门工具链，Solidity 合约需要按它的编译与行为差异适配；Starknet 使用 Cairo VM 与 Cairo 语言，迁移需要重写合约但能利用其原生账户抽象等设计；Scroll 追求 EVM 等价，Solidity 合约迁移成本最低，但证明生成的复杂度和成本需要仔细优化。
   总取舍是：越贴近 EVM 字节码，开发者迁移越容易，但证明系统需要覆盖的指令更多、优化难度更高；越自定义 VM，证明可能更高效，但生态迁移成本更高。

## 代码题

1. 一个可接受的类型与填写如下：

```ts
type RollupRoles = {
  sequencer: string;
  batcher: string;
  proposer: string;
  challenger: string;
  l1Bridge: string;
  l1Portal: string;
  proofSystem: string;
};
```

   OP Stack：sequencer=`op-node` + `op-geth`；batcher=`op-batcher`；proposer=`op-proposer`；challenger=`op-challenger`；l1Bridge=`L1StandardBridge`；l1Portal=`OptimismPortal`；proofSystem=`FaultDisputeGame` + Cannon。
   Arbitrum Nitro：sequencer=Arbitrum Sequencer；batcher=Batch poster；proposer=Validator；challenger=Validator / 争议参与者；l1Bridge=`Bridge`；l1Portal=`Inbox` / `Outbox`；proofSystem=交互式欺诈证明（BoLD 等）。

2. 参考步骤：用 `eth_getBlockByNumber` 记下 L2 区块号与时间戳；再在 L1 浏览器或 RPC 中查该 Rollup 的 batch 发布地址（如 OP Stack 的 BatchInbox），找到包含对应 batch 的 L1 交易并记录其区块时间戳。两者差值就是数据发布延迟的数量级。具体数值随时间变化，不要求固定。
3. 伪代码要点：
   - 输入：L1 交易（或 blob）中的 batch 数据、对应 L1 区块号与排序信息；
   - 解码：按该 Rollup 的帧/通道/批次格式解压、拼接，得到 L2 交易列表；
   - 校验：检查数据完整性（如通道校验和）、按 L1 顺序重组，交给 EVM 执行并核对状态根与 L1 提交的 output root 一致。

## 实践验收清单

- [ ] 对照表覆盖三条链（至少包含 OP Stack、Arbitrum Nitro 各一条，以及一条 zk 系链）。
- [ ] 每条链至少记录了官方桥/Portal、状态/争议/验证、治理配置三类 L1 合约地址。
- [ ] 所有地址都能在对应 L1 区块浏览器上打开，并有真实交易或余额。
- [ ] 找到了至少一笔真实的数据发布交易（batch、blob 或状态更新），记录哈希与时间。
- [ ] 架构图区分了链下组件、L1 合约、L2 系统合约，并画出数据线与结果线。
- [ ] 能解释一条用户交易从 L2 到 L1 提现需要经过哪些角色，并标注信息来源与查阅日期。
