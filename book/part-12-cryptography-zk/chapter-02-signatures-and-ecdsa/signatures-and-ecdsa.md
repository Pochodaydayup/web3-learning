# 公钥密码与签名：从 ECDSA 到 EIP-712

## 先理解什么

前端对「登录」的直觉通常是：用户提交账号密码，服务端验证后发一个 session token。到了 Web3，这套模型被彻底换掉：

- 没有服务端保存密码，也没有密码；
- 用户手里只有私钥，钱包就是私钥的保险箱；
- 「登录」变成：服务端给一段消息，用户用私钥签个名，服务端用地址验证签名；
- 「授权交易」也是同一件事：签名内容从一段登录文字，变成一份要发上链的交易或一份结构化订单。

这就带来一个前端很容易忽略的问题：**签名不是「证明我是我」这么简单，它是在对一份具体内容盖章。** 你让用户签了什么，用户就授权了什么。签名的内容、格式、绑定范围只要有一个地方没设计好，攻击者就可能把签名搬到别处复用，或者让用户以为自己在登录、实际却授权了资产转移。

这一章的最小研究对象是：**一段消息怎样变成摘要，摘要怎样被私钥签名，别人又怎样从签名恢复地址并验证**。这条链路打通之后，DAI 的 permit、NFT 挂单、账户抽象、EIP-7702 委托，你都能看懂它们在签什么。

### 先把几个词钉牢

**私钥（Private Key）**：一个 256 位的大整数，本质是随机数，必须保密。它存在是因为公钥密码需要一个只有自己知道的权利根；工程含义是「谁拿到私钥，谁就拥有这个账户」。

**公钥（Public Key）**：私钥通过椭圆曲线标量乘法得到的点 `Q = d·G`。它可以从私钥算出来，但不能从公钥反推私钥；工程含义是「可以公开给全世界，用来验证签名或推导地址」。

**地址（Address）**：以太坊地址是公钥（未压缩形式的 x、y 坐标，去掉 `0x04` 前缀）做 `keccak256` 后的最后 20 字节。工程含义：地址不是账户本体，只是公钥的短指纹。

**消息摘要（Digest）**：真正被签名的 32 字节值。钱包不会直接对一段 JSON 签名，而是先按 EIP-191 或 EIP-712 等规则编码，再 `keccak256`；工程含义：**签名保护的是摘要，摘要的构造规则决定了签名的边界**。

**ECDSA 签名**：椭圆曲线数字签名算法。签名结果通常写成 `(r, s, v)` 三个值；`r`、`s` 是两个 32 字节整数，`v` 是恢复 ID（或旧式以太坊里的 27/28）。工程含义：拿到摘要和签名，任何人都能恢复出签名者地址。

**recover**：从 `(digest, v, r, s)` 计算并返回签名者地址的过程。它不需要公钥输入，因为 ECDSA 签名自带「可恢复」的特性；工程含义：链上验证签名通常不是「加密解密」，而是「恢复地址再比较」。

**EIP-712**：结构化数据签名标准。它把类型、字段、链 ID、合约地址等编码成摘要，让钱包能显示人类可读的字段，同时让签名没法跨链、跨合约重放。

**EIP-1271**：合约签名验证标准。定义 `isValidSignature(bytes32 hash, bytes signature)` 接口，让合约钱包也能声明一份签名是否有效。

### 先建立一个最小模型

把整条链路画成一张图：

```text
  私钥 d（保密，256 位）
       │
       │  椭圆曲线标量乘法：Q = d · G
       ▼
  公钥 Q（可以公开，一般 64 字节 x||y）
       │
       │  keccak256(Q)[12:32]
       ▼
  地址 A（20 字节，你平时看到的 0x...）

  要签的内容 M
       │
       │  按 EIP-191 / EIP-712 规则编码
       ▼
  摘要 z = keccak256(编码结果)（32 字节）
       │
       │  用私钥 d 签：得到 (r, s, v)
       ▼
  (z, v, r, s) ──▶ recover(z, v, r, s) ──▶ 地址 A'
                                             比较 A' == A
```

这里有三个关键的反直觉点：

1. **签名不是加密**。签名的内容大家都能看到，签名也不隐藏消息；它只证明「持有私钥的人认可了这份摘要」。
2. **验证不需要公钥**。`ecrecover` 直接从签名里恢复出地址；这也是为什么链上验证只需要一个 `ecrecover` 调用。
3. **能恢复地址 ≠ 能伪造签名**。没有私钥就造不出对应地址的合法签名，这是离散对数难题在支撑的。

### 一个具体的例子

假设你在一个 NFT 市场挂单，卖出 1 个 NFT，价格 0.5 ETH，有效期到 12 月 31 日。你希望钱包弹窗显示的是「Sell 1 NFT for 0.5 ETH until Dec 31」，而不是一串看不懂的十六进制。

用 EIP-712，你签的内容会被结构化地定义成：

```text
domain = {
  name: "ExampleMarket",
  version: "1",
  chainId: 1,
  verifyingContract: 0x1234...abcd
}

types = {
  Order: [
    { name: "maker",     type: "address" },
    { name: "tokenId",   type: "uint256" },
    { name: "price",     type: "uint256" },
    { name: "nonce",     type: "uint256" },
    { name: "deadline",  type: "uint256" }
  ]
}

message = {
  maker: 0xYourAddress,
  tokenId: 42,
  price: 500000000000000000, // 0.5 ETH，单位 wei
  nonce: 7,
  deadline: 1798675200
}
```

摘要的构造大致是：

```text
digest = keccak256(
  "\x19\x01"
  || domainSeparator(domain)
  || hashStruct(Order, message)
)
```

合约收到订单和签名后做三件事：

1. 用同样的 `domain` 和 `Order` 定义重建 `digest`；
2. `ECDSA.recover(digest, signature)` 得到 `signer`，检查它等于 `order.maker`；
3. 检查 `nonce` 没用过、`deadline` 没过期，执行成交并标记 `nonce` 已使用。

如果市场不在签名里绑定 `chainId` 和 `verifyingContract`，同样一份签名就可以被拿到另一条链的同一个合约、或者同一链上的另一个合约上使用。**签名绑定得越具体，可被挪用的空间就越小。**

## 为什么重要

### 签名是链上一切授权的起点

- 每笔链上交易、ERC-20 的 `permit`（EIP-2612）、挂单、无 gas 交易和登录都靠签名；
- 账户抽象（ERC-4337）、EIP-7702 让「签名如何被验证」变得可编程；
- 签名钓鱼是 Web3 常见的资产损失方式：用户以为在登录，实际签了一份资产转移授权。

### 它直接决定了前端安全边界

钱包弹窗里看到的文字，应该和合约真正验证的摘要严格对应。前端多做一步「把摘要解出来展示」，用户就少一分被盲签欺骗的风险；反过来，如果前端展示的字段、顺序和合约验签时的定义不一致，用户以为自己在签 A，实际签的却是 B。

### 它也是后面所有密码学内容的参照系

- 第 3 章的承诺、第 4 章的证明系统，追到底都是「某个只有你知道的秘密，能否在不暴露秘密的前提下被验证」；
- 后量子那一章会讲：ECDSA 依赖的椭圆曲线离散对数问题，在足够大的量子计算机面前会被 Shor 算法破解，所以以太坊要把共识层签名迁移到后量子方案。

## 核心机制

### 1. 私钥、公钥与地址：secp256k1 上的单向关系

以太坊使用的曲线是 **secp256k1**：定义在 256 位素数域上的椭圆曲线 `y² = x³ + 7`。它有基点 `G` 和一个素数阶 `n`。

- 私钥 `d` 是 `[1, n-1]` 里的整数（实践中接近 256 位随机数）；
- 公钥 `Q = d·G`，是曲线上的一个点；
- 未压缩公钥是 `0x04 || x(32 字节) || y(32 字节)`，共 65 字节；
- 地址是 `keccak256(x || y)`（不含 `0x04`）的最后 20 字节。

为什么不能从公钥反推私钥？因为「已知 `Q = d·G`，求 `d`」就是椭圆曲线离散对数问题。曲线上的点加法和标量乘法很快，但反过来几乎算不出来。

前端常见操作在做什么：

- **助记词 / 种子短语**：通过分层确定性钱包（HD Wallet）派生出多个私钥；
- **硬件钱包**：私钥不出设备，设备只返回签名结果；
- **地址校验和**：EIP-55 的混合大小写只是地址字符串的校验，不是加密，也不改变地址本身。

### 2. ECDSA 签名与 recover：`r`、`s`、`v` 在做什么

对摘要 `z` 签名的大致过程（你不需要背公式，只需要看懂角色）：

1. 选一个临时随机数 `k`（现代库通常按 RFC 6979 从私钥和摘要确定性生成）；
2. 计算曲线点 `R = k·G`，取它的横坐标模 `n` 得到 `r`；
3. 计算 `s = k⁻¹ · (z + r·d) mod n`；
4. 根据 `R` 的纵坐标等附加信息得到恢复 ID，在以太坊里通常表示成 `v`。

验证时，验证者用 `r、s、z` 和 `Q` 算出点 `R'`，比较 `R'.x mod n == r`。而 Ethereum 更常用 **recover** 版本：不需要先传公钥，而是从 `(z, r, s, v)` 恢复出候选公钥，再转成地址。

几个必须记住的工程细节：

| 细节 | 真实含义 | 工程后果 |
|---|---|---|
| `v` 的取值 | 消息签名常见 27/28；部分库用 0/1；EIP-155 旧交易用 `35 + 2*chainId + recid` | 前端和合约的 `v` 格式不一致会导致恢复出错误地址 |
| low-s | Homestead（EIP-2）起交易要求 `s ≤ n/2` | 不强制 low-s 的签名可被改成 `(r, n-s)`，也就是「签名可锻性」 |
| 零地址 | `ecrecover` 遇到非法签名会返回 `address(0)`，不 revert | 忘记检查 `signer != address(0)` 可能让零地址通过验证 |
| `ecrecover` 预编译不强制 low-s | 它只做数学恢复，交易层的 low-s 规则不自动生效 | 合约侧应额外拒绝 high-s 值，或用 OpenZeppelin `ECDSA` |
| 摘要必须 32 字节 | 链上验签只接受 `bytes32` 摘要 | 前端签的是「消息」还是「哈希」要先对齐 |

Solidity 里最基础的写法是：

```solidity
bytes32 digest = _hashTypedDataV4(orderHash); // EIP-712 摘要
address signer = ecrecover(digest, v, r, s);
require(signer != address(0) && signer == expectedSigner, "bad signature");
```

但生产代码更推荐直接用 OpenZeppelin：

```solidity
using ECDSA for bytes32;
address signer = digest.recover(signature); // 内部处理 v、low-s 和零地址
```

### 3. 重放攻击、chainId 与 nonce：把签名绑到唯一场景

**重放（Replay）** 指同一份签名在它不该生效的地方被再次使用。常见有三种：

1. **跨链重放**：在链 A 上的签名，拿到同地址、同合约代码的链 B 上再用；
2. **跨合约重放**：同一个签名在合约 A 有效，被拿到合约 B 或另一个函数上用；
3. **同合约重复重放**：签名只绑了内容，没绑「用一次就失效」。

对应的三种约束：

- **链 ID（chainId）**：EIP-155 把 `chainId` 编进旧式交易的签名内容，`v = chainId * 2 + 35 + recid`；EIP-2718 类型的交易则把 `chainId` 作为一个字段直接放进交易体；
- **合约地址与版本**：EIP-712 的 domain 里有 `verifyingContract` 和 `version`，把签名绑到具体合约；
- **nonce 与 deadline**：nonce 保证一次性，deadline 保证过期作废。

一个典型反例是：合约验证 `keccak256(order)` 的签名，但没有把 `address(this)` 和 `block.chainid` 编进摘要。结果这份签名可能在测试网、分叉链、或者同一人部署的另一份合约上被重用。EIP-712 的 domain 就是专门为这个问题设计的。

再看一个常见的前端场景：签名登录。EIP-4361（Sign-In with Ethereum）规定消息里要带 `domain`、`address`、`chainId`、`nonce`、`issuedAt`、`expirationTime` 等字段，服务端验证签名和 nonce，签完即作废。只签一句「hello」是没法防重放的。

### 4. EIP-191 与 EIP-712：钱包看到的应该是什么

**EIP-191** 定义了一个版本化前缀，防止「消息签名」和「交易签名」的摘要发生碰撞。最常见的版本是 `0x45`，也就是 `personal_sign`：

```text
"\x19Ethereum Signed Message:\n" + 消息字节长度（十进制字符串） + 消息字节
```

例如对字符串 `"hello"` 做 `personal_sign`，实际参与哈希的是 `\x19Ethereum Signed Message:\n5hello`。

`\x19` 这个控制字符让这类消息不可能与 RLP 编码的交易或 EIP-712 数据撞车。但 `personal_sign` 签出来的内容对人类来说还是「一段文本」，钱包很难知道里面哪些字段重要，不适合直接拿来做结构化订单。

**EIP-712** 是结构化数据签名：

```text
digest = keccak256(
  "\x19\x01"
  || domainSeparator
  || hashStruct(message)
)
```

其中：

- `domainSeparator` 由 `EIP712Domain` 的类型哈希和各字段组成，常见字段有 `name`、`version`、`chainId`、`verifyingContract`，还可以加 `salt`；
- `hashStruct(message)` 由主类型哈希和每个字段的编码组成；数组先对元素哈希再拼接，字符串/字节先取 `keccak256`；
- 用户签名的就是 `digest`，钱包可以按 `types` 把 `message` 还原成可读表单。

Solidity 里用 OpenZeppelin 写 EIP-712 时，摘要计算可以交给基类：

```solidity
contract Orders is EIP712 {
    bytes32 private constant ORDER_TYPEHASH =
        keccak256("Order(address maker,uint256 tokenId,uint256 price,uint256 nonce,uint256 deadline)");

    constructor() EIP712("ExampleMarket", "1") {}

    function hashOrder(Order calldata o) public view returns (bytes32) {
        return _hashTypedDataV4(
            keccak256(abi.encode(ORDER_TYPEHASH, o.maker, o.tokenId, o.price, o.nonce, o.deadline))
        );
    }
}
```

EIP-712 的「人话」价值有两个：

- 对用户：钱包能展示结构化的字段，而不是一串哈希；
- 对系统：`chainId`、`verifyingContract`、类型和字段全部绑进摘要，天然抵抗很多重放。

EIP-712 也有坑：字段顺序必须和 `typeHash` 里的字符串一致；`uint256` 写成 `uint` 字符串不一致会导致 hash 不同（在 EIP-712 类型字符串里应写完整类型名）；嵌套结构、数组的编码规则要按规范实现；前后端和合约的 domain 任何一项不一致，签名就验不过。

### 5. EIP-1271：合约钱包的签名验证

EOA 的签名能靠 `ecrecover` 恢复地址，是因为它背后有 secp256k1 私钥。合约账户地址上没有私钥，它能不能「签名」？能，但验证方式不同。

EIP-1271 定义了一个接口：

```solidity
interface IERC1271 {
    function isValidSignature(bytes32 hash, bytes memory signature)
        external
        view
        returns (bytes4 magicValue);
}
```

合约如果认为这份 `signature` 对 `hash` 有效，就返回魔数 `0x1626ba7e`（即 `bytes4(keccak256("isValidSignature(bytes32,bytes)"))`）；否则返回其他值或 revert。常见实现包括：

- 多签钱包（例如阈值个 owner 签名）；
- 带 session key / passkey 的智能账户；
- 通过治理或模块动态决定验证规则的账户。

调用方要注意三件事：

1. **不要用 `ecrecover` 直接验证智能账户**。应该先用 `code.length` 或统一入口判断账户类型；更稳的做法是用 OpenZeppelin 的 `SignatureChecker`，它会在 EOA 和合约之间自动选择验证方式；
2. **必须比较返回值是否等于魔数**，而不是只看 `staticcall` 是否成功；调用失败、返回空数据都不是有效签名；
3. **小心合约钱包验证时的重入和 gas 消耗**：验证逻辑可能调用外部合约，应该用 `staticcall`、限制 gas，并做好异常处理。

还有两个延伸标准值得知道：

- **EIP-6492**：为尚未部署的合约钱包提供签名包装格式，让反事实账户也能先验证；
- **EIP-7702**：让 EOA 可以委托代码，之后「`code.length == 0` 就是 EOA」的判断会失效，签名验证要遵循账户自己的路径。

### 6. 常见实现陷阱：从 `ecrecover` 到签名钓鱼

| 陷阱 | 典型写法 | 后果 | 正确做法 |
|---|---|---|---|
| 忘记检查零地址 | `require(ecrecover(...) == owner)` 之前没判空 | 非法签名恢复出 `address(0)`，若 owner 是零地址或逻辑写错就放行 | 检查 `signer != address(0)`，优先用 OZ `ECDSA` |
| 签名可锻性 | 自己写 `ecrecover`，不校验 `s` 范围 | `(r, s)` 和 `(r, n-s)` 都有效，nonce/hash 去重被绕过 | 拒绝 high-s；`ECDSA` 默认 low-s |
| 重放 | 摘要里没有 `chainId`、合约地址、nonce、deadline | 签名被跨链、跨合约、重复使用 | 用 EIP-712 domain + nonce + deadline |
| 编码不一致 | 前端签 `abi.encodePacked` 拼接，合约用 `abi.encode` | 合法签名全部验不过，或者更糟：不同输入撞摘要 | 统一用 EIP-712 / 固定编码并写测试向量 |
| 动态类型打包碰撞 | `abi.encodePacked(a, b)` 中 `a`、`b` 都是变长 | `("ab","c")` 与 `("a","bc")` 摘要相同 | 用 `abi.encode` 或 EIP-712 类型哈希 |
| `v` 格式不对 | 前端给 0/1，合约按 27/28 恢复；或 EIP-155 的 `v` 没处理 | 恢复出错误地址 | 在库边界统一归一化 `v` |
| 盲签 / 过度授权 | 用户签的是一段 JSON，实际授权无限额转账 | 钓鱼、资产被盗 | 最小权限、金额上限、过期时间、钱包可读展示 |
| 合约钱包用 `ecrecover` | 对 1271 账户直接恢复 EOA 地址 | 智能账户用户永远验不过 | 使用 `SignatureChecker` / 1271 验证 |
| 只信 `success` | `(bool ok, bytes memory ret) = target.staticcall(...)` 只看 `ok` | 合约返回空数据、错误魔数也被当成有效 | 校验 `ret.length == 32 && bytes4(ret) == 0x1626ba7e` |

关于 `abi.encodePacked`：当多个动态类型（`string`、`bytes`、动态数组）拼接时，不同参数组合可能产生相同字节串，这就是哈希碰撞风险。签名摘要最好用 EIP-712 的类型化编码；临时拼消息也要用 `abi.encode` 加域分隔。

## 工程判断

### 判断一：验证签名前的五问

拿到一份签名和验证代码，按顺序回答：

1. **签的摘要是什么？** 是 `personal_sign`、EIP-712 还是交易本身？有没有前缀？哈希用的是什么？
2. **摘要绑定了哪些上下文？** 有没有 `chainId`、`verifyingContract`、函数名/用途、版本号？缺一个就可能被重放。
3. **一次性怎么保证？** 有没有 nonce、deadline、订单状态标记？存储是否在验证后更新？
4. **签名者可能是谁？** EOA、合约钱包、还没部署的合约（6492）、被 7702 委托过的 EOA？验证路径选对了吗？
5. **失败会不会被当成成功？** 零地址、空返回、高 `s`、错误魔数、`staticcall` 失败，分别怎么处理？

### 判断二：给前端 / 产品团队的签名设计清单

| 问题 | 推荐做法 |
|---|---|
| 用户看到的文字和合约验证的字段一致吗？ | 用 EIP-712，字段名直白；避免让用户签不展示的字段 |
| 签名可以被复用吗？ | 加 nonce + deadline；把 chainId、verifyingContract 放进 domain |
| 授权额度是否最小？ | 能用精确金额就不用无限额；能短期就不过期很长 |
| 是否解释了签名的后果？ | 弹窗前说明「这会授权 X 转移你的 Y」，而不是只显示原始十六进制 |
| 防钓鱼做了什么？ | 校验域名、校验 `verifyingContract`，用钱包模拟和可读签名 |
| 7702 / 合约账户怎么兼容？ | 用 `SignatureChecker`，别写死 EOA 假设，别把 `code.length` 当身份判据 |

### 判断三：三个自检问题

1. 为什么 `ecrecover` 不需要公钥就能验证签名？它里面恢复的是地址还是公钥？
2. 如果把 EIP-712 domain 里的 `chainId` 去掉，会打开哪一类重放？
3. 智能账户的 `isValidSignature` 返回什么值才算有效？只看调用成功为什么不够？

能把这三个问题用自己的话讲清楚，说明你已经从「会调 `signTypedData`」走到了「知道签名系统是怎么被设计来防坏人的」。下一章我们换到另一个积木：如何在**不公开内容**的前提下先「锁住」它——承诺方案。
