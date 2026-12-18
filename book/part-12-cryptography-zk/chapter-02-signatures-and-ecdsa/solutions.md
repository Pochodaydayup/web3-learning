# 第 2 章练习题参考答案

## 概念题

1. 私钥 `d` 是一个 256 位整数，公钥 `Q = d·G` 是 secp256k1 上的点，地址是 `keccak256(Q.x || Q.y)` 的最后 20 字节。从 `Q` 反推 `d` 需要解椭圆曲线离散对数问题；从地址反推还要先攻破哈希的抗原像性，所以无法靠计算反推私钥。
2. `r` 来自临时点 `R = k·G` 的横坐标，`s = k⁻¹(z + r·d) mod n` 是对摘要和私钥的绑定，`v` 是恢复 ID（帮助确定 `R` 的纵坐标/奇偶）。`ecrecover` 可以从 `(r, s, v, z)` 枚举并恢复出曲线点与公钥，再算出地址，所以不需要提前传入公钥。
3. `\x19` 是一个不可能出现在 RLP/JSON 正常开头处的控制字符，加上版本字节和长度/结构前缀，避免「消息签名」被当成「交易签名」或 EIP-712 数据来用（域分隔）。EIP-712 还绑定类型定义、字段顺序、`name`、`version`、`chainId`、`verifyingContract`（可选 `salt`），让签名不能跨链、跨合约、跨结构复用，同时让钱包可读。
4. 有效时必须返回魔数 `0x1626ba7e`（`bytes4(keccak256("isValidSignature(bytes32,bytes)"))`）。只看调用成功不够，因为目标合约可能返回空数据、错误长度、错误魔数，或验证逻辑失败却没有 revert，这些都不是有效签名；应该用 `staticcall` 并严格比较返回的 4 字节。

## 分析题

1. 风险一：跨链重放——同地址部署在同 chainId 之外的链上时，同一份签名可直接复用；风险二：跨合约重放——另一份合约若用相同公式验证，同一签名也能通过；此外 `nonce` 若只存在于单个合约的存储里，换合约就失效；没有 deadline 则签名永久有效；若 `abi.encodePacked` 中有动态类型，还可能产生拼接碰撞。
2. 智能账户地址通常不对应某个 secp256k1 私钥，`ecrecover` 无法恢复出它的地址（可能得到零地址或无关地址），导致合法的合约钱包用户无法登录或签名。应改用 OpenZeppelin `SignatureChecker.isValidSignatureNow(signer, digest, signature)`，它会先看账户是否有代码（只读判断），再选择 ECDSA 或 EIP-1271，并校验魔数。
3. 两次签名共用同一个 `k`，就会共用同一个 `r`。攻击者可由 `s1 - s2 = k⁻¹(z1 - z2)` 解出 `k`，再由 `s1·k - z1 = r·d` 解出私钥 `d`。RFC 6979 用 HMAC-DRBG 从私钥和摘要确定性地派生 `k`，避免随机数生成器出错或重复导致私钥泄露。
4. 这是把「身份认证」和「资产处置」混在同一次签名里，属于过度授权和盲签，容易被钓鱼利用。应拆成两个独立动作：登录用 EIP-712 的 `Login` 结构（domain + address + nonce + expiration + statement），明确不可用于转移资产；资产转移用单独的、金额和范围最小化的 EIP-712 订单，弹窗展示清楚后果，并在后端/合约里校验域与 nonce。

## 代码题

1. 参考 viem 写法：

```ts
import { verifyTypedData } from "viem";
const domain = { name: "PracticeMarket", version: "1", chainId: 1, verifyingContract: "0x1234567890123456789012345678901234567890" as const };
const types = { Order: [{ name: "maker", type: "address" }, { name: "tokenId", type: "uint256" }, { name: "price", type: "uint256" }, { name: "nonce", type: "uint256" }, { name: "deadline", type: "uint256" }] } as const;
const message = { maker: account.address, tokenId: 42n, price: 500000000000000000n, nonce: 7n, deadline: 1798675200n } as const;
const signature = await walletClient.signTypedData({ account, domain, types, primaryType: "Order", message });
const ok = await verifyTypedData({ address: account.address, domain, types, primaryType: "Order", message, signature });
```

   注意 `types` 的字段顺序必须和合约里的 `ORDER_TYPEHASH` 字符串完全一致，`uint256` 不能简写成 `uint`。
2. 合约核心片段：

```solidity
bytes32 private constant ORDER_TYPEHASH =
    keccak256("Order(address maker,uint256 tokenId,uint256 price,uint256 nonce,uint256 deadline)");
mapping(address => mapping(uint256 => bool)) public used;

function fill(Order calldata o, bytes calldata sig) external {
    require(block.timestamp <= o.deadline, "expired");
    require(!used[o.maker][o.nonce], "used");
    bytes32 digest = _hashTypedDataV4(keccak256(abi.encode(
        ORDER_TYPEHASH, o.maker, o.tokenId, o.price, o.nonce, o.deadline)));
    require(digest.recover(sig) == o.maker, "bad sig");
    used[o.maker][o.nonce] = true;
}
```

   重放测试：第一次 `fill` 成功，第二次同参数调用应 revert `used`；换 `chainId`/`verifyingContract` 后，同签名恢复出的地址不同，应 revert `bad sig`。
3. 手写版本大致是：

```solidity
function verify(bytes32 digest, uint8 v, bytes32 r, bytes32 s, address expected) external pure returns (bool) {
    if ((v != 27 && v != 28) || uint256(s) > 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0) return false;
    address signer = ecrecover(digest, v, r, s);
    return signer != address(0) && signer == expected;
}
```

   这里分别防了：非法 `v` 恢复出噪声地址；high-s 造成签名可锻；非法签名返回零地址；签名者与预期不符。真实项目应直接使用 OpenZeppelin `ECDSA`，避免自行维护这些边界。

## 实践验收清单

- [ ] `Order` 类型定义在合约与前端完全一致，字段顺序与类型字符串对得上
- [ ] EIP-712 domain 包含 `name`、`version`、`chainId`、`verifyingContract`
- [ ] 合法签名首次调用成功，并正确记录 nonce 已使用
- [ ] 重放同一签名会失败，且失败原因明确
- [ ] 过期、改字段、换 chainId/合约地址、换 maker 这几个负例全部失败
- [ ] 至少一个 EIP-1271 合约钱包案例，对比了 `ecrecover` 与 `SignatureChecker`
- [ ] 复盘写清每个负例对应的签名边界与修复手段
