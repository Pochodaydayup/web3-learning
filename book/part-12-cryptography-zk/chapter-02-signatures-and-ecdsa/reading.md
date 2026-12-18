# 第 2 章延伸阅读

## 必读

- [EIP-712: Typed structured data hashing and signing](https://eips.ethereum.org/EIPS/eip-712)：结构化签名与 `domainSeparator` 的规范定义。
- [EIP-191: Signed Data Standard](https://eips.ethereum.org/EIPS/eip-191)：`\x19` 前缀与 `personal_sign` 的版本化编码。
- [EIP-1271: Standard Signature Validation Method for Contracts](https://eips.ethereum.org/EIPS/eip-1271)：合约钱包签名验证接口与魔数约定。

## 进阶

- [EIP-155: Simple replay attack protection](https://eips.ethereum.org/EIPS/eip-155)：把 `chainId` 编入交易签名、防跨链重放的历史方案。
- [EIP-4361: Sign-In with Ethereum](https://eips.ethereum.org/EIPS/eip-4361)：登录场景下消息字段与 nonce 的设计。
- [EIP-6492: Signature Validation for Predeploy Contracts](https://eips.ethereum.org/EIPS/eip-6492)：尚未部署合约钱包的签名验证包装格式。

## 实战

- [OpenZeppelin ECDSA 文档](https://docs.openzeppelin.com/contracts/5.x/api/utils#ECDSA)：low-s、`v` 归一化和零地址检查的实现约定。
- [OpenZeppelin SignatureChecker 文档](https://docs.openzeppelin.com/contracts/5.x/api/utils#SignatureChecker)：同时兼容 EOA 与 EIP-1271 合约账户的验签工具。
- [viem 文档](https://viem.sh/docs/)：`signMessage`、`signTypedData`、`verifyTypedData` 等前端 API 的用法。
