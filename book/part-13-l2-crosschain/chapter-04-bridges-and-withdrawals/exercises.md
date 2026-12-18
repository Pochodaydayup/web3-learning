# 第 4 章练习题

## 概念题

1. 用「锁定-铸造 / 销毁-释放」模型解释 L1 与 L2 之间转移 ETH 或 ERC-20 资产的过程。
2. Canonical bridge 的提款为什么要经过 prove 和 finalize？这两个步骤分别在证明什么？
3. Optimistic Rollup 的 7 天挑战窗口从哪来？为什么 zk Rollup 通常不需要等 7 天？
4. 快速流动性桥为什么能「几分钟到账」？它把哪些信任转移给了谁？

## 分析题

1. 用户把资产从 L1 存到 OP Stack 链，等了两小时还没在 L2 看到余额。请按流程列出可能的原因。
2. 用户从 L2 提现到 L1，卡在「已发起提款」状态 3 天。请说明这属于正常还是异常，以及还需要哪些步骤。
3. 某桥使用 5 个验证者中的 3 个签名就能放款。请分析它的信任模型，并说出至少两种攻击路径和对应加固手段。
4. 有人把一笔在 A 链上的跨链消息原样拿到 B 链重新提交，合约没有校验链 ID 与消息是否已处理。这属于哪类根因？应如何防住？

## 代码题

1. 写一个 TypeScript 类型 `BridgeTx`，包含 sourceChain、destChain、asset、amount、depositTxHash、messageId、status、timestamps，并用它描述一笔你查到的真实存款或提款。
2. 用伪代码写出 `assertWithdrawalFinalizable(withdrawal)` 需要检查的字段（例如 L2 消息是否已记录、L1 状态是否已确认、挑战期是否结束、是否已 finalize）。
3. 写一段 Solidity 或伪代码，展示跨链消息合约如何用 `(sourceChainId, nonce, messageHash)` 防止消息重放。
