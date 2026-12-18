# Passkey、WebAuthn 与 secp256r1

你可能已经在手机或电脑上用过 Passkey：登录一个网站时，不用输密码，直接按指纹或刷脸。对于 Web3 钱包，Passkey 的吸引力更大——新用户不用再抄 12 个助记词，用 Face ID 就能创建一个智能账户。

但把 Passkey 接到链上，有一个不能绕过去的硬问题：**Passkey 用的不是以太坊的椭圆曲线。** WebAuthn 的 ES256 用的是 P-256（secp256r1），而 Ethereum 的 `ecrecover` 只认 secp256k1。你没法把 Passkey 签名直接丢给 `ecrecover`。

这一章就来讲清楚：Passkey 到底签了什么，为什么它和以太坊的签名不兼容，以及链上如何验证它。

## 先理解什么

### 先把几个词钉牢

**WebAuthn**：W3C 制定的浏览器认证标准。它给前端提供了两个核心 API：`navigator.credentials.create()` 用来注册凭证，`navigator.credentials.get()` 用来获取断言（也就是「证明我持有这把钥匙」的签名）。

**Passkey**：基于 WebAuthn 和 FIDO2 的一类凭证，通常支持「可发现凭证（discoverable credential）」与多设备同步（不同平台的同步机制不同），用户用生物识别或 PIN 解锁。工程含义：**对用户来说它像「免密登录」，对开发者来说它是一个绑定了域名的公私钥对。**

**Relying Party（RP）/ RP ID / origin**：RP 是依赖方，通常就是你的网站；RP ID 是域名的标识（如 `app.example.com`），origin 是完整来源（如 `https://app.example.com:443`）。WebAuthn 的凭证绑定在 RP ID 上，签名里会带上 RP ID 哈希和 origin，**链上验签时必须核对它们**。

**ES256 / P-256 / secp256r1**：WebAuthn 最常见的签名算法是 ES256，即 ECDSA over P-256（也叫 secp256r1、prime256v1）配合 SHA-256。**Ethereum 的 EOA 用的是另一条曲线 secp256k1 和 keccak256。** 两条曲线的参数不同，签名不能互通。

**authenticatorData / clientDataJSON / signature**：一次断言会返回三样东西：认证器数据、客户端数据 JSON、签名。签名不是直接对 challenge 做的，而是对 `authenticatorData || SHA-256(clientDataJSON)` 再做 SHA-256 后签名。

**EIP-7951**：Fusaka/Osaka（2025-12）引入的 secp256r1 预编译，通常记作地址 `0x0100`（完整写法是 20 字节地址，前 19 字节为零）。它让 P-256 验签在 L1 上有一个协议级的便宜入口；具体输入输出格式、返回值与 gas 成本要以 EIP 正文和客户端实现为准。部分 L2 可能通过 RIP-7212 或合约库提供类似能力，接入前要逐链确认。

**RIP-7212**：在部分 L2 上更早采用的 secp256r1 预编译提案，也使用 `0x100` 附近的地址。它与 EIP-7951 的细节可能存在差异，不要假设所有链上的行为完全一致。

### 先建立一个最小模型

Passkey 接入智能账户分两半：**注册**和**使用**。

```text
① 注册（P-256 公钥登记到链上）
   浏览器 navigator.credentials.create({
     publicKey: {
       challenge,                                   // 随机挑战
       rp: { id: "app.example.com", name: "..." },  // 绑定的 RP
       user: { id, name, displayName },             // 用户标识
       pubKeyCredParams: [{ type: "public-key", alg: -7 }], // -7 = ES256
       authenticatorSelection: { ... }
     }
   })
        │
        ▼
   认证器生成一对 P-256 密钥，返回 credentialId 与公钥（x, y）
        │
        ▼
   智能账户保存：公钥 (x, y)、credentialId 哈希、RP ID 哈希、算法

② 使用（每次操作拿一份新断言）
   钱包/服务生成一次性 challenge（绑定本次操作）
        │
        ▼
   浏览器 navigator.credentials.get({ publicKey: { challenge, rpId, allowCredentials } })
        │
        ▼
   认证器返回：
     authenticatorData   // rpIdHash、flags、signCount……
     clientDataJSON      // type、challenge、origin……
     signature           // DER 编码的 ECDSA 签名
        │
        ▼
   前端与链上验证：
     1. 校验 origin / rpIdHash 是否匹配
     2. 校验 challenge 是否就是本次操作的那一个（且未用过）
     3. 计算 messageHash = SHA-256(authenticatorData || SHA-256(clientDataJSON))
     4. 把 DER 签名转成 32 字节 r、s
     5. 用 P-256 验签（EIP-7951 预编译或合约库）
```

最关键的一句话：**Passkey 不是「用 Face ID 给 EIP-712 签名」，而是认证器对一段 WebAuthn 结构做 P-256 签名。** 链上要做的，是把这段结构和你的业务意图绑定起来。

### 一个具体的例子

Alice 在 `app.example.com` 上创建了一个智能账户 `0xAcc...`，用 Passkey 作为主 Validator。

**注册阶段：**

1. 钱包生成一个随机 challenge，调用 `navigator.credentials.create()`，参数里指定 `rp.id = "app.example.com"`、算法 `alg: -7`（ES256）。
2. 设备生成 P-256 密钥对；私钥留在认证器/平台密钥链里，公钥随注册结果返回。
3. 钱包解析出公钥坐标 `(x, y)` 与 `credentialId`，把它们写进账户合约或 Validator 合约，并记录 `rpIdHash = sha256("app.example.com")`。

**使用阶段：**

Alice 发起一笔兑换。钱包希望「这次兑换」必须由她的 Passkey 同意：

1. 钱包生成 challenge，并把它绑定到本次操作：例如把 userOpHash 或操作摘要作为 challenge 的一部分，服务端/合约记录「这个 challenge 只能用一次」。
2. 浏览器调用 `navigator.credentials.get()`，Alice 按指纹。
3. 认证器返回 `authenticatorData`、`clientDataJSON`、DER 格式的 `signature`。
4. 钱包计算 `messageHash`，把 DER 签名转成 `(r, s)`，调用账户的验证逻辑。
5. 账户检查 `rpIdHash`、`origin`（若链上保存）、challenge 是否匹配、签名是否有效、这个 challenge 是否已经用过；全部通过后执行兑换。
6. 如果 Alice 换了手机：如果 Passkey 是同步型（平台密钥链同步），新设备上可能直接可用；如果是设备绑定型，或者平台不支持同步，就需要事先注册的备用 Passkey 或恢复流程。

| 对比项 | Ethereum EOA 签名 | Passkey（WebAuthn / ES256） |
|---|---|---|
| 曲线 | secp256k1 | P-256（secp256r1） |
| 哈希 | keccak256 | SHA-256 |
| 签名编码 | `v, r, s` | DER 编码的 `(r, s)` |
| 链上验证 | `ecrecover` 预编译（0x01） | EIP-7951 预编译或合约验证库 |
| 防钓鱼绑定 | 弱（签名不天然绑域名） | 强（rpIdHash / origin 绑定域名） |
| 私钥存储 | 用户自己保管 | 设备安全芯片 / 平台密钥链 |

## 为什么重要

### 它是「无助记词钱包」最现实的入口

助记词是 Web3 用户流失和安全事故的最大来源之一。Passkey 把私钥生成、保存、解锁交给设备安全能力和平台密钥链，用户只需要生物识别或 PIN。对前端产品来说，它提供了类似 Web 登录的体验，同时仍然是密码学签名，不需要相信某个中心化身份提供方替你签名。

### 它把「域绑定」带进了签名验证

传统的链上签名本身不知道你是在哪个网站签的，钓鱼网站拿到签名可以拿去重放。WebAuthn 的签名包含 RP ID 哈希和 origin，浏览器本身也会阻止跨域使用凭证。这为钓鱼防护提供了一道额外的防线——前提是链上验证合约真的核对了这些字段。

### 它逼你面对「EVM 原生曲线之外」的验证

Ethereum 的预编译只支持 secp256k1 的 `ecrecover`。要支持 Passkey、TEE、部分多签或硬件签名方案，就必须处理 P-256、BLS 等其他曲线。EIP-7951 的加入让 P-256 在 L1 上有了协议级入口，但这不代表「Passkey = 安全」：域绑定、challenge 重放、设备丢失、账号同步、恢复方案，每一个都是新的设计题。

### 它改变了前端的工作量

接入 Passkey 之后，前端要处理：安全上下文（HTTPS）、base64url 编解码、COSE 公钥与 attestation 解析、DER 签名解析、认证器错误（用户取消、超时、跨域）、跨设备验证、以及不同浏览器/平台的差异。这些都不是调一个 `signMessage` 能解决的。

## 核心机制

### 1. WebAuthn 的两个流程：注册与断言

**注册（create）**：目标是创建一对凭证并让 RP 拿到公钥。

浏览器调用 `navigator.credentials.create({ publicKey })`，常见参数包括：

- `challenge`：随机字节，防止重放；
- `rp`：`{ id, name }`，`id` 必须是你控制的域名后缀；
- `user`：`{ id, name, displayName }`，用户标识；
- `pubKeyCredParams`：支持的算法列表，ES256 对应 `alg: -7`；
- `authenticatorSelection`：是否要求 resident key、是否要求 user verification；
- `excludeCredentials`：避免重复注册同一设备。

返回的 `PublicKeyCredential` 里通常包含 `clientDataJSON`、`attestationObject`；如果只需要基本流程，可以从 `attestationObject` 里解析出认证器数据与公钥坐标 `(x, y)`（常见做法是使用 `@simplewebauthn/browser` 与服务端验证库）。

**断言（get）**：目标是证明「我持有这个凭证对应的私钥」。

浏览器调用 `navigator.credentials.get({ publicKey })`，参数包括 `challenge`、`rpId`、`allowCredentials`、`userVerification` 等。返回的 `AuthenticatorAssertionResponse` 包含：

- `authenticatorData`：RP ID 哈希、flags、计数器等；
- `clientDataJSON`：`type`（应为 `webauthn.get`）、`challenge`（base64url）、`origin`、`crossOrigin`；
- `signature`：DER 编码的 ECDSA 签名；
- `userHandle`：可选。

### 2. 签名到底签了什么

这是最容易写错的地方。WebAuthn 的 ES256 签名不是直接对 challenge 字符串签，也不是对 `clientDataJSON` 签。流程是：

```text
clientDataHash = SHA-256(clientDataJSON)
signedData     = authenticatorData || clientDataHash
messageHash    = SHA-256(signedData)
signature      = ECDSA_P256_sign(privateKey, messageHash)
```

其中 `authenticatorData` 的布局大致是：

```text
rpIdHash       32 字节   SHA-256(rpId)，例如 sha256("app.example.com")
flags           1 字节   UP(0x01)、UV(0x04)、AT(0x40)、ED(0x80) 等
signCount       4 字节   认证器计数器（同步型 Passkey 通常为 0，不能当作可靠的安全依据）
attestedCredentialData   仅注册阶段存在
extensions      可变
```

链上或链下验证时必须检查：

1. `clientDataJSON.type === "webauthn.get"`（断言）或 `"webauthn.create"`（注册）；
2. `clientDataJSON.challenge` 是否等于本次生成的 challenge（base64url 解码后比较）；
3. `rpIdHash === sha256(rpId)`；
4. `origin` 是否是预期的来源；
5. `flags` 中的 UP（用户在场）与 UV（用户验证，即生物识别或 PIN）是否符合策略；
6. `messageHash` 是否用正确的顺序拼接并做了 SHA-256；
7. 签名里的 `(r, s)` 是否成功转换并验证通过。

注意：**P-256 的 ECDSA 也允许 `(r, s)` 和 `(r, n - s)` 两种形式通过验证**，所以不要假设签名编码唯一；防重放要靠一次性的 challenge/nonce，而不是签名本身。

### 3. secp256k1 与 secp256r1：为什么不能直接 `ecrecover`

两条曲线都是椭圆曲线，但参数完全不同：

| 项目 | secp256k1（Ethereum） | secp256r1 / P-256（WebAuthn） |
|---|---|---|
| 曲线方程 | `y² = x³ + 7` | 另一组 NIST 参数 |
| 常用哈希 | keccak256 | SHA-256 |
| 地址推导 | `keccak256(pubkey)[12:]` | 公钥是 `(x, y)`，不直接映射为以太坊地址 |
| 原生验签 | `ecrecover` 预编译（地址 `0x01`） | 之前只能靠合约库；Fusaka 后新增 EIP-7951 |
| 典型用途 | 交易签名、EOA | Passkey、ES256、部分硬件与 TEE |

`ecrecover` 只实现了 secp256k1，给它一段 P-256 的签名和消息，它不会告诉你「有效或无效」，而是恢复出一个毫无意义的地址。所以**不要试图把 Passkey 签名塞进 `ecrecover` 来验证**。

在 Fusaka 之后，L1 上有了 EIP-7951 预编译。使用时要注意：

- 预编译地址通常记作 `0x0100`（短地址写法），完整地址是 20 字节的 `0x0000000000000000000000000000000000000100`；
- 输入数据由「消息哈希 + 签名 `(r, s)` + 公钥 `(x, y)`」组成，具体顺序、长度、返回值格式以 EIP 正文和客户端实现为准；
- 不存在的账户或错误长度的输入如何处理、失败时返回零还是空数据，也要按规范处理，不要靠猜；
- 在 L2 或其他链上，可能走 RIP-7212、EIP-7951 或纯 Solidity 验证库，**先探测再接入**。

### 4. 链上验签流程：注册与断言分别要做什么

**注册阶段**（注册到链上或 Validator 合约）：

1. 生成并保存 challenge，防止重放；
2. 验证 `clientDataJSON` 的 type、challenge、origin；
3. 解析 `attestationObject`，取出公钥 `(x, y)`、credentialId、算法；
4. 记录 `rpIdHash`（或允许的 RP ID 集合）、`credentialId` 哈希、公钥坐标；
5. 发出注册事件，让钱包和索引器能看到「这把 Passkey 被添加了」。

**断言阶段**（每次操作）：

```solidity
// 伪代码：实际接口以 EIP-7951 与所用验证库为准
function verifyPasskey(
    bytes32 messageHash,
    bytes32 r,
    bytes32 s,
    uint256 x,
    uint256 y
) internal view returns (bool) {
    // 调用 P-256 验证入口（例如 EIP-7951 预编译或审计过的 Solidity 库）
    // 返回 true 才说明签名有效
}
```

在调用它之前，合约或钱包必须确认：`messageHash` 是从这次的 `authenticatorData` 与 `clientDataHash` 按正确顺序算出来的；`rpIdHash` 匹配；challenge 等于这次操作绑定的值且没有用过；flags 满足产品策略（例如要求 UV）。**签名有效只证明「认证器签了这段数据」，不证明「这段数据就是你以为的操作」。**

### 5. 设备绑定、域绑定与恢复

**域绑定**：Passkey 是在某个 RP ID 下创建的。浏览器会阻止 `evil.com` 使用 `app.example.com` 的凭证；链上合约则要自己核对 `rpIdHash` 与 `origin`，因为攻击者可以把别处拿到的断言数据转发过来。

**同步型与设备绑定型**：

- 同步型 Passkey：私钥材料由平台在设备间同步（例如云端密钥链），换设备后可能仍然可用；安全边界部分转移到了平台账号。
- 设备绑定型 Passkey：私钥只存在某一台设备的安全芯片里，设备丢失就意味着这把钥匙丢失。

**产品层面的重要判断**：

- 账号通常应该允许**注册多把 Passkey**（手机、电脑、硬件安全密钥），并提供命名、查看、撤销；
- 至少准备一条**不依赖同一设备的恢复路径**：备用 Passkey、社交恢复或备用 ECDSA 钥匙；
- `rpId` 是你的域名，**域名迁移会影响已有 Passkey**。如果产品会换域名，需要提前设计过渡路径（例如保留稳定子域，或提供迁移/恢复流程）；
- 不要把 `signCount` 当作可靠的克隆检测，很多同步型 Passkey 始终返回 0；
- 如果 Passkey 丢失，恢复流程必须经过和普通签名同一级别的权限检查（见第 4 章）。

### 6. 前端集成与用户体验

WebAuthn 只能运行在安全上下文中（HTTPS，`localhost` 例外），而且通常需要用户手势触发。前端常见的工程点：

```ts
// 断言（示意）
const assertion = await navigator.credentials.get({
  publicKey: {
    challenge: challengeBytes,
    rpId: "app.example.com",
    allowCredentials: [{ id: credentialId, type: "public-key", transports: ["internal"] }],
    userVerification: "preferred",
  },
})

const { authenticatorData, clientDataJSON, signature } =
  (assertion as PublicKeyCredential).response as AuthenticatorAssertionResponse
```

- **base64url**：`challenge`、`clientDataJSON` 字段里常见 base64url 编码，解码与比较时要注意无填充和字符差异；
- **COSE 公钥解析**：注册返回的公钥可能是 COSE key 结构，需要取出 `x`、`y`，不要自己手写半吊子解析器；
- **DER 签名转换**：断言返回的 ECDSA 签名通常是 DER 编码的 `30 44 02 20 r 02 20 s` 一类结构，需要转换成固定 32 字节的 `r` 与 `s`；
- **跨设备**：手机是认证器、电脑是浏览器时，会弹出二维码或蓝牙流程；产品要有超时与重试；
- **错误处理**：用户取消或超时通常抛 `NotAllowedError`，重复注册抛 `InvalidStateError`，RP ID 配置错误可能抛 `SecurityError`；不要把「用户取消」显示成「交易失败」；
- **签名展示**：用户按指纹前，钱包应该显示这次操作对应的业务内容（兑换多少、调用哪个合约），而不是只显示一串哈希。

## 工程判断

### 判断一：先确认你用的是哪条曲线

| 问题 | 结论 |
|---|---|
| 这个签名能用 `ecrecover` 验证吗？ | 只在 secp256k1 上可以；ES256/P-256 必须用 P-256 验签 |
| 目标链有 EIP-7951 吗？ | L1 在 Fusaka 后支持；L2 需逐链确认是否有 RIP-7212 或 EIP-7951 等价能力 |
| 公钥怎么存？ | 存 `(x, y)`，不是以太坊地址；同时存 `credentialId` 与 `rpIdHash` |
| 哈希用哪个？ | WebAuthn 用 SHA-256；Ethereum 地址与交易用 keccak256，不要混用 |

### 判断二：验签失败先查哪一层

| 现象 | 先查什么 |
|---|---|
| `NotAllowedError` | 用户取消、超时、未满足 user verification、跨域限制 |
| `SecurityError` | 非 HTTPS、RP ID 不是当前域名的后缀 |
| `InvalidStateError` | 该设备已经注册过这个用户，需要 `excludeCredentials` 或换凭证 |
| 链上验签总是失败 | `messageHash` 拼接顺序、SHA-256 与 keccak 用错、DER 解析错、x/y 坐标解析错 |
| 签名有效但被拒绝 | challenge 不匹配、rpIdHash 不匹配、flags 不满足、challenge 已用过 |
| 换设备后不能用 | 只用设备绑定型 Passkey，没有备用凭证或恢复路径 |
| 换域名后不能用 | RP ID 变了，旧凭证不再匹配，需要迁移或恢复方案 |

### 判断三：链路与合约侧的验收清单

- [ ] 已验证 `clientDataJSON.type` 是 `webauthn.get`，`challenge` 与本次操作一一对应且只能用一次。
- [ ] 已核对 `rpIdHash === sha256(rpId)`，并在需要时核对 `origin`。
- [ ] 已检查 flags 中的 UP / UV 是否符合产品安全策略。
- [ ] 已确认 `messageHash` 的计算顺序是 `SHA-256(authenticatorData || SHA-256(clientDataJSON))`。
- [ ] 已正确处理 DER 转换为 `(r, s)`，并验证了 P-256 签名。
- [ ] 已把 challenge 绑定到 userOpHash / 操作摘要 / chainId / 账户地址，防止跨操作、跨链重放。
- [ ] 已确认目标链的 P-256 验证能力（EIP-7951、RIP-7212 或合约库）可用。
- [ ] 已测试「(`r`, `n-s`) 变体」与重复 challenge 的行为，确认重放会被拒绝。

### 判断四：产品与安全侧的检查清单

- [ ] 支持注册多把 Passkey，并能查看、命名、撤销。
- [ ] 至少有备用 Passkey 或独立的恢复路径。
- [ ] 已明确「同步型 Passkey 依赖平台账号安全」这一信任前提。
- [ ] 已考虑域名迁移对 RP ID 的影响。
- [ ] 不依赖 `signCount` 做克隆检测。
- [ ] 用户按指纹前，界面能读懂地显示本次操作的内容。
- [ ] 已为不支持 WebAuthn 的环境准备降级方案。

### 判断五：最容易写错的三件事

1. **对 challenge 直接验签**：WebAuthn 签的是 `authenticatorData || sha256(clientDataJSON)` 的摘要，不是 challenge 本身。
2. **用 `ecrecover` 验 P-256**：曲线不同，结果没有意义。
3. **只验签名、不验上下文**：有效签名可能来自另一个网站、另一个操作或已经用过的 challenge。签名、域、challenge、时间窗口四者要绑在一起。

一句话总结：**Passkey 把「设备上的生物识别」变成了基于 P-256 和域绑定的 WebAuthn 断言；链上要做的是把这段断言和具体操作严格绑定，再用 EIP-7951 或等价方案验证。** 下一章我们回到前端的调用接口，看 EIP-5792 怎样把批量调用和状态查询标准化。
