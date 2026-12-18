# 第 5 章延伸阅读

## 必读

- [W3C Web Authentication Level 2](https://www.w3.org/TR/webauthn-2/)：阅读 Registration、Authentication、Authenticator Data 与 Signature Format 几节。
- [FIDO Alliance：Passkeys](https://fidoalliance.org/passkeys/)：理解 Passkey 的产品形态、同步与设备绑定差异。
- [MDN：Web Authentication API](https://developer.mozilla.org/en-US/docs/Web/API/Web_Authentication_API)：对照 `navigator.credentials.create` 与 `get` 的参数与返回结构。
- [EIP-7951：Precompile for secp256r1 Curve Support](https://eips.ethereum.org/EIPS/eip-7951)：核对预编译的地址、输入输出格式与 gas 规则。

## 进阶

- [W3C Web Authentication Level 3](https://www.w3.org/TR/webauthn-3/)：关注较新的特性与规范变化。
- [ethereum/RIPs](https://github.com/ethereum/RIPs)：了解 RIP-7212 等 secp256r1 预编译的历史提案及各链差异。
- [OpenZeppelin Contracts 的 account 目录](https://github.com/OpenZeppelin/openzeppelin-contracts/tree/master/contracts/account)：参考可复用的账户签名验证实现。

## 实战

- [SimpleWebAuthn](https://github.com/MasterKale/SimpleWebAuthn)：常用的 WebAuthn 浏览器与服务端库，适合快速验证注册与断言流程。
- [viem](https://github.com/wevm/viem)：参考前端调用与智能账户集成的工程写法。
