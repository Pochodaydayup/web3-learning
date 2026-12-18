# 第 5 章练习题参考答案

## 概念题

1. Sequencer 接收并排序交易、产出 L2 区块；prover 生成有效性证明；verifier 是 L1 合约，验证证明并接受新状态根；DA 负责让批次数据可被获取以重建状态。排序权在 sequencer 手里，因此存在审查与 MEV 风险，要靠强制交易队列、逃生舱或去中心化排序来缓解。
2. 证明通过只说明「给定公开输入与 witness，状态转移计算正确」。要安全提款还需要：证明绑定的公开输入包含旧根、新根、DA 承诺与批次信息；数据真实可用，用户能构造 Merkle 证明；桥/验证合约不可篡改或升级受控；L1 区块达到足够的确认/最终性；sequencer 不审查提款请求。
3. 软确认是 sequencer 在 L2 排序后给出的快速承诺，可能被重组或回滚；L1 批次接受是验证合约检查证明通过并更新状态根，此时提款条件通常具备，但仍受 L1 重组和合约升级影响；L1 finalized 是包含该批次交易的 L1 区块达到以太坊共识最终性，回滚概率极低。
4. Type 1 完全等价但证明最慢最贵；Type 2 字节码等价、状态/实现可不同，兼容度很高且更快；Type 2.5 只调整 gas 成本；Type 3 改动部分预编译/opcode，多数应用能跑但要检查依赖；Type 4 用高级语言编译到另一 VM，证明最友好但 EVM 字节码不兼容，应用和工具链需要迁移。

## 分析题

1. 用户无法重建状态、不知道余额、无法独立生成提款证明；一旦 sequencer 下线或作恶，资金可能长期无法取回。逃生舱只能缓解「无法提款」的一部分场景：如果没有公开数据，用户也无从知道自己该领多少、无法构造证明；如果逃生舱依赖状态根+Merkle 证明，仍然依赖 DA 和可用数据。因此最根本的风险是数据可得性缺失，不能被「证明是真的」抵消。
2. 若旧根不绑定，旧批次的证明可能被重放到新状态或另一条链；若 DA 承诺不绑定，prover 可以证明一批真实交易，却发布另一份无关数据（数据扣留），用户拿到的是无法重建状态的假 DA；若批次序号/链 ID 不绑定，还会出现重放或跨链复用。验证合约必须把旧根、新根、DA 承诺、批次序号、链 ID 等全部纳入公开输入并强制校验。
3. Optimistic Rollup 先接受状态根，必须留出挑战窗口让别人发现并提交欺诈证明，所以提款要等窗口结束；zkRollup 的批次自带有效性证明，L1 验证通过即可确认，无需挑战期。但 zkRollup 不一定更快到账：prover 生成证明可能耗时数分钟到数小时，批次可能积压，桥可能加额外延迟，L1 交易还要确认；因此要比较端到端时间。
4. 合约侧检查：被改动的 opcode/预编译是否用到（如哈希、签名恢复、blob 相关 opcode）；`block.chainid`、`block.number`、`block.basefee`、`block.blobbasefee`、`block.timestamp` 语义；gas 估算与区块 gas 上限差异；CREATE2 地址计算；是否依赖 L1 预编译地址或 BLS/secp256r1 等预编译；重入、状态根假设。前端侧检查：钱包链配置、RPC 兼容性、事件索引、交易状态确认语义、提款延迟与桥接口、费用展示。

## 代码题

1. 思路：用区块浏览器打开一笔 L2 批次提交交易，记录 `gasUsed`、`input` 长度、logs；对照项目的 L1 合约 ABI 解码 calldata。通常能区分状态根/输出根（32 字节）、DA 承诺（blob 版本化哈希或 calldata 哈希）、证明（Groth16 的三个群元素或 PLONK/STARK 的证明 blob）。重点验证「DA 承诺是否等于实际发布数据的哈希」。
2. 参考骨架：

```solidity
// 仅示意核心校验，不包含资产转移与权限细节
mapping(bytes32 => bool) public acceptedRoots;
mapping(bytes32 => bool) public claimed;
function claim(bytes32 root, bytes32 messageHash, bytes32[] calldata proof) external {
    require(acceptedRoots[root], "unknown root");
    require(!claimed[messageHash], "already claimed");
    require(MerkleProof.verify(proof, root, messageHash), "bad proof");
    claimed[messageHash] = true;
    // 按 messageHash 解码收款人/金额并转账
}
```

   测试至少覆盖：合法 proof 通过；错误 proof revert；同一 messageHash 第二次领取 revert；未接受的 root revert。
3. 表格至少填五项（DA 类型、证明系统与设置、verifier 可升级性/管理员、提款延迟、zkEVM 兼容类型），每项附官方文档或 L2BEAT 链接与查询日期。注意「zkEVM 类型」是连续取舍而非标签，应写出具体改动（gas、opcode、预编译）。

## 实践验收清单

- [ ] 尽调对象与文档日期明确，所有关键结论都有链接证据
- [ ] 能指出该 L2 的一笔真实批次交易与数据发布方式（blob/calldata/其他）
- [ ] 查清了 L1 验证合约与桥合约的升级权限和暂停机制
- [ ] 写清了公开输入包含哪些字段，以及 DA 承诺是否被绑定
- [ ] 找到了强制交易/逃生舱机制的说明，并判断 sequencer 停机时的后果
- [ ] 风险备忘录区分了「继承 L1 安全」与「额外信任假设」
- [ ] 没有把「zk」当作「无风险」或「提款秒到」的同义词
