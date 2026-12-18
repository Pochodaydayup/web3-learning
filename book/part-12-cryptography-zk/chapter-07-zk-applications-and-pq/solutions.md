# 第 7 章练习题参考答案

## 概念题

1. `commitment` 代表一笔存款并隐藏存款人身份；Merkle 树让用户证明 commitment 在存款集合里；`nullifier` 防止同一笔存款反复提款且不暴露对应哪笔存款；`recipient` 绑定提款收款人。缺少 recipient 约束时，中继者或攻击者可以把公开输入里的 recipient 换成自己，用别人的证明把钱领走。
2. 隐私地址让发送方为每笔收款派生一次性地址，减少「多个收款地址都属于同一个人」的链上关联，保护收款方地址隐私。它不隐藏转账金额、不隐藏发送方行为、不隐藏交易时间与 gas 支付关系；如果发送方元数据或链下通信泄露，隐私仍会受损。
3. 证明本身不能保证：一是签发者可信且审核真实（假签发者可以签出任何属性）；二是凭证仍然有效（可能过期、被撤销或签发者密钥泄露）。因此验证方必须维护签发者信任根、检查凭证有效期，并设计撤销机制（撤销列表、状态根、时间戳等）。
4. ECDSA（secp256k1）、BLS 签名和 KZG 承诺都依赖椭圆曲线离散对数或双线性配对假设，大规模量子计算机上的 Shor 算法可以在多项式时间内求解这些问题，从而从公钥反推私钥或破坏绑定。哈希函数没有已知的 Shor 多项式算法，主要受 Grover 平方级加速影响，安全位数约减半；因此使用足够长输出（如 256 位以上）的哈希在可预见范围内仍被视为后量子相对安全，但参数要更保守。

## 分析题

1. 5 个用户、任意金额意味着匿名集最多 5 且金额可以区分个体（例如 1.37 ETH 只有一个人存过），存款/提款的时间间隔也会暴露关联；再加上 IP、RPC、gas 支付地址等链下信息，匿名性很弱。改进建议：固定面额（如统一 1 ETH）、扩大用户量与存款深度、用中继隐藏 gas 支付地址、采用隐私地址/隐私池、加强客户端网络隐私（独立 RPC/Tor 等）与明确合规策略。
2. 仍依赖的假设包括：源链共识与同步委员会的诚实比例；源链区块头与状态证明所依赖的哈希/签名假设；目标链共识与 L1 合约不可篡改或升级权限可信；轻客户端电路和验证合约实现无 bug；数据可用性（能拿到证明所需的区块数据）；源链升级/硬分叉时验证逻辑及时同步。因此是「降低信任」而不是「完全去信任」。
3. ZK Rollup 使用 ZK 证明的主要目的是**简洁验证**（让 L1 相信状态转移正确），而不是隐私。交易数据会发布到 L1 的 calldata/blob，任何人都能看到发送方、接收方、金额和合约调用；它没有提供交易内容隐私，也没有隐藏用户地址与交易图。
4. 3 KB 签名的直接影响：每个签名多占约 3 KB calldata/区块空间，单区块能容纳的交易数大幅下降；共识层原本靠 BLS 聚合成千上万签名，换成数 KB 的签名后无法简单聚合，需要新的聚合证明或更复杂的消息结构；验证成本上升；轻客户端同步区块头与同步委员会证明的体积和验证时间增加。缓解方向包括聚合签名/递归证明、批处理、改变签名方案与交易格式，但都会增加系统复杂度。

## 代码题

1. 参考接口：

```solidity
contract Mixer {
    bytes32 public merkleRoot;
    mapping(bytes32 => bool) public spent;
    function deposit(bytes32 commitment) external payable { /* 插入 Merkle 树 */ }
    function withdraw(bytes32[] calldata proof, bytes32 nullifierHash, address recipient) external {
        require(!spent[nullifierHash], "already spent");
        // require(MerkleProof.verify(proof, merkleRoot, commitment), "bad proof");
        // 还需用 verifier 验证 ZK 证明：commitment 在树中 + nullifierHash 绑定 + recipient 被约束
        spent[nullifierHash] = true;
        // 固定面额转给 recipient
    }
}
```

   链上要存：Merkle 根、已用 nullifierHash 映射、验证密钥/验证合约地址；验证的是：proof 有效、nullifierHash 未使用、证明里绑定的 recipient 与参数一致、存款金额符合面额。
2. 参考思路（Noir 风格伪代码）：

```text
fn main(secret: Field, recipient: pub Field, commitment: pub Field, nullifier: pub Field) {
    assert(poseidon_hash([secret]) == commitment);
    assert(poseidon_hash([secret, recipient]) == nullifier); // 把 recipient 绑进公开标记（仅示意）
}
```

   公开输入：`commitment`、`recipient`、`nullifier`；私有 witness：`secret`。真实混币协议通常让 `nullifier = H(secret)` 与收款人解耦以支持中继，但只要 `recipient` 作为公开输入参与验证，链上就必须把同一个 `recipient` 用于转账；绝不能出现「证明里绑定了一个 recipient、合约却转给另一个地址」或「recipient 没进入验证语句」的情况。
3. 若原签名 65 字节、新签名 4096 字节，多出 4031 字节。按 calldata 计价，传统非零字节 16 gas、零字节 4 gas，Pectra 引入的 EIP-7623 还调整了 calldata 成本，因此实际成本可用 `4031 × 16 ≈ 64,496 gas` 估算上界（零字节会更低，且需按当前分叉规则校正）。批量交易或聚合场景中，若能用聚合签名/递归证明把这 4 KB 摊到多笔交易上，或把签名数据放到 blob，可显著降低单笔成本；但聚合层本身的验证成本与可信假设要算进去。

## 实践验收清单

- [ ] 所选 ZK 应用有官方文档与代码链接，并标注了日期
- [ ] 流程图写清公开输入、witness、验证位置与信任根
- [ ] 隐私分析包含匿名集、金额同质性、元数据与合规/撤销机制
- [ ] 密码学依赖清单覆盖交易签名、消息签名、账户抽象和配对/KZG
- [ ] 每项依赖标注了 Shor/Grover 影响与迁移阻塞点
- [ ] 4 KB 签名的 calldata 估算写出了公式、假设与分叉依据
- [ ] 结论区分了「近期不改」「中期监控」「长期预留接口」
