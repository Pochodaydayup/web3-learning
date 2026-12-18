# 第 4 章练习题参考答案

## 概念题

1. L1→L2：用户把资产锁进 L1 桥合约，桥发出跨链消息，L2 节点确认后按消息铸造等量代表资产。L2→L1：用户在 L2 销毁代表资产并产生提款消息，等 L2 状态被 L1 认可后，用户或中继向 L1 桥证明提款，L1 合约再释放原资产。
2. Prove 向 L1 证明「这笔提款消息确实包含在被认可的 L2 状态（如 output root）中」，防止凭空伪造提款；Finalize 在挑战窗口结束或证明条件满足后让 L1 桥真正释放资产。两者分开，是把「证明内容正确」和「确认没有被挑战」分为两个可验证的阶段。
3. 7 天来自 Optimistic Rollup 的挑战窗口：L1 先接受状态结果，但给挑战者时间发现并用欺诈证明纠正错误，窗口结束前提款不能 finalize。
   zk Rollup 在提交状态时附带有效性证明，L1 验证通过后即可确认，不需要长挑战窗口；它的等待主要来自证明生成与 L1 验证。
4. 快速桥由流动性方或 solver 先在目标链垫付，用户很快收到钱，流动性方之后再通过 canonical bridge 等方式在源链收回资金。用户多信任的是：流动性方有资金且愿意兑付、桥合约正确记账、验证者/多签与升级权限可信、限额与风控规则可接受。

## 分析题

1. 可能原因：L1 存款交易尚未确认或未达到链配置要求的确认级别；L1 交易失败或参数填错（目标链、接收地址、金额）；L2 尚未推导到该 L1 区块；L2 RPC 节点落后；存款消息未被 L2 执行。应查 L1 交易的 `status`、事件日志，再查 L2 是否有对应的入账交易。
2. 若走 Optimistic Rollup 官方桥，3 天仍在 7 天挑战窗口内，属于正常等待；后续还需要状态被 L1 认可、prove（OP Stack 等）、窗口结束后 finalize 或 Outbox 验证领取。若走 zk Rollup 官方桥，3 天已经偏长，应查批次是否提交、证明是否生成、L1 验证是否完成以及是否已领取。
3. 5 个验证者中任意 3 个签名即可放款，安全性取决于密钥是否独立、是否被攻破、签名流程是否可靠。攻击路径一：攻破或收买 3 个密钥直接签出恶意放款，加固靠提高阈值、分散签名者、硬件钱包/MPC、监控与限额。攻击路径二：社工或恶意 RPC 劫持签名界面，加固靠可读消息摘要、校验域名与链 ID、离线复核与限额。
4. 属于「消息重放 / 缺少消费标记」根因，同时暴露了「未绑定链 ID」的域分离缺陷。防法：消息哈希包含 `sourceChainId`、`destChainId`、合约地址与 nonce；目标链记录 `processedMessages[messageId]`，已处理则拒绝；签名加有效期，并验证发送者。

## 代码题

1. 可接受的类型示例：

```ts
type BridgeTx = {
  sourceChain: string;
  destChain: string;
  asset: string;
  amount: string;
  depositTxHash?: string;
  messageId?: string;
  status: "submitted" | "confirmed" | "proving" | "finalized" | "failed";
  timestamps: { submittedAt: number; confirmedAt?: number; finalizedAt?: number };
};
```

   填写时把真实查到的交易哈希、消息索引和阶段填进去，不要用虚构哈希。

2. 验收逻辑示例（伪代码）：

```text
assert withdrawal.message recorded in L2 state
assert L1 has accepted the L2 state containing that message
assert challenge window passed OR validity proof verified
assert withdrawal not already finalized
assert caller/recipient matches bridge rules
```

3. 防重放示例：

```solidity
mapping(bytes32 => bool) public processed;
function execute(uint256 srcChainId, uint256 nonce, address sender, bytes calldata payload) external {
    require(srcChainId == trustedChainId, "bad chain");
    require(sender == trustedSender, "bad sender");
    bytes32 id = keccak256(abi.encode(srcChainId, block.chainid, address(this), nonce, sender, keccak256(payload)));
    require(!processed[id], "already processed");
    processed[id] = true;
    (bool ok,) = target.call(payload);
    require(ok, "execution failed");
}
```

## 实践验收清单

- [ ] 存款与提款各有一笔真实（或测试网）交易记录，含交易哈希、合约名与区块号。
- [ ] 提款时间线覆盖发起、状态认可、挑战/证明、finalize 或 Outbox 领取等阶段。
- [ ] 能明确指出该提款当前停在哪个阶段，以及卡住的原因属于正常等待还是异常。
- [ ] 桥信任模型对比表覆盖 canonical bridge、快速桥、跨链消息协议三类。
- [ ] 事故复盘写明了根因分类、损失规模（注明来源）与至少两条加固建议。
- [ ] 面向用户的风险提示文案包含到账时间、失败处理与查询入口，没有承诺「必到」。
- [ ] 所有合约地址与交易哈希都来自官方文档或区块浏览器，并记录了查阅日期。
