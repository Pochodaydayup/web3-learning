# 第 1 章练习题参考答案

## 概念题

1. **抗原像**：给一个哈希值 `h`，找不到输入 `x` 使 `H(x)=h`；**抗第二原像**：给一个输入 `x`，找不到 `y≠x` 使 `H(x)=H(y)`；**抗碰撞**：找不到任意两个不同输入 `x≠y` 使 `H(x)=H(y)`。抗碰撞是最强也最常用的要求；对 256 位哈希，生日攻击的碰撞量级约为 `2^128`。
2. 因为 Merkle 验证只做一件事：用叶子和兄弟哈希重算出 `root'`，再比较 `root' == 已知 root`。它完全不检查 root 本身是否正确；只要 root 由攻击者提供，攻击者就能自造一棵树并生成配套证明。所以 root 必须来自可信锚：合约存储、不可变常量、经过验证的区块头或 L1 上已接受的状态根。
3. `stateRoot` 承诺执行后的全部账户状态（nonce、balance、storageRoot、codeHash）；`transactionsRoot` 承诺区块内交易的集合与顺序；`receiptsRoot` 承诺每笔交易执行后的收据（状态、gas、logs）。三者一起让节点和轻客户端不必信任某一方，就能核对「该区块包含了什么、产生了什么结果」。
4. blob 有 128 KiB（4096 个域元素），体积大，且需要支持对多项式的求值证明、纠删码和数据可用性采样。KZG 的承诺和证明大小固定（48 字节），并能给出「多项式在某点的值」的代数证明；普通 Merkle 证明随数据规模按 `O(log n)` 增长，而且没有这种代数结构。

## 分析题

1. 攻击者可以随意挑一个白名单地址作为叶子，自己造一棵树得到 root，再生成配套 proof，合约会验证通过。结果是任何人都能领取空投或绕过白名单。修复方式：root 只能由合约里的可信来源提供（不可变常量、owner/治理设置且有权限控制），绝不接受调用方传入的 root。
2. `abi.encode` 会对参数做 32 字节对齐，动态类型还会带上偏移量和长度；`abi.encodePacked` 只是紧凑拼接。两者得到的字节串不同，进而在不同输入上算出不同的 `keccak256`，所以前端生成的叶子和合约验证时算出的叶子永远对不上。修复方式：把叶子编码封装成前后端共用的一套规则，并在测试里固定一个测试向量。
3. 不安全。RPC 同时掌握 `stateRoot` 和 `eth_getProof` 的返回内容，可以给你一个完全自洽的假状态：自己编一个假的 `stateRoot`，再编出能通过这个根的假证明。要安全，必须把 `stateRoot` 锚定在你自己验证过的区块头上（比如轻客户端），再核对该区块号与区块哈希。
4. 普通 Merkle 树只回答「某个叶子在不在」，要证明「不在」，你得展示所有相邻叶子或整棵树。可以改用：排序 Merkle 树 + 范围证明（证明相邻两个叶子之间没有目标值）、稀疏 Merkle 树（空叶子哈希可验证路径为空）、或 Merkle Patricia Trie（MPT 可证明某个键的路径不存在）。

## 代码题

1. 参考思路（伪代码）：

```js
const leaves = addrs.map(a => keccak256(encodePacked(["address"], [a]))).sort();
const pairHash = (a, b) => keccak256(concat(a < b ? [a, b] : [b, a]));
// 逐层两两合并，奇数个时把最后一个提升或复制，记录每层节点；
// 生成证明时，从叶子所在位置向上收集每一层的兄弟节点即可。
```

   关键是：叶子排序、配对顺序、奇数处理必须和验证端完全一致，并把根打印出来做固定向量测试。
2. Solidity 示例：

```solidity
contract Allowlist {
    bytes32 public immutable root;
    constructor(bytes32 _root) { root = _root; }
    function isAllowed(bytes32[] calldata proof, bytes32 leaf) external view returns (bool) {
        return MerkleProof.verify(proof, root, leaf);
    }
}
```

   负例测试：篡改叶子、替换 proof 中任意一项、换一个不同 root，都应返回 `false`（或在 `require` 版本中 revert）。
3. `eth_getProof` 返回 `accountProof`、`storageProof`、`balance`、`nonce`、`storageHash`、`codeHash` 等字段。`accountProof` 是对 `stateRoot` 的 MPT 证明（键为 `keccak256(address)`，值为账户的 RLP）；`storageProof` 里的证明是对该账户 `storageHash` 的证明（键为 `keccak256(slot)`）。只读 `stateRoot` 字段本身不构成验证，必须用经过共识验证的区块头作为信任锚。

## 实践验收清单

- [ ] 8 个叶子按统一编码规则建树，根哈希输出稳定且可复现
- [ ] 两份包含证明都能通过独立验证函数
- [ ] 篡改叶子、篡改证明、换用非树内叶子这 3 个负例全部失败
- [ ] Solidity 验证合约的测试通过：正例返回 true，负例返回 false 或 revert
- [ ] 记录证明长度约为 `O(log n)`，并解释你的奇数节点处理策略
- [ ] 复盘写清了 root 的信任锚来源、叶子编码约定和防重放设计
- [ ] 能用自己的话说明「root 由调用方传入」为什么危险
