# 第 5 章 Passkey、WebAuthn 与 secp256r1

## 本章要解决什么

本章讲清楚 Passkey 背后的 WebAuthn 流程、P-256 与 secp256k1 的差异、链上验签需要哪些数据，以及 Fusaka 引入的 EIP-7951 预编译在其中的位置。

## 读完后你应该会什么

- 描述 Passkey 注册与断言两个流程及返回字段
- 说清 WebAuthn 的签名消息是怎样拼出来的
- 解释为什么 `ecrecover` 不能验证 Passkey 签名
- 列出链上 P-256 验签必须检查的上下文

## 本章核心概念

- **Passkey**：基于 WebAuthn/FIDO2 的公钥凭证，通常由设备生物识别或 PIN 解锁，可在平台间同步。
- **WebAuthn**：W3C 的浏览器认证标准，提供 `navigator.credentials.create` 与 `get` 两个入口。
- **secp256r1（P-256）**：WebAuthn 常用的 ES256 椭圆曲线，与 Ethereum 使用的 secp256k1 不同。
- **EIP-7951**：Fusaka 激活的 secp256r1 签名验证预编译，通常记作地址 `0x0100`。

## 本章目录

1. [Passkey、WebAuthn 与 secp256r1](./passkeys-and-webauthn)
2. [练习题](./exercises)
3. [项目实践](./practice)
4. [延伸阅读](./reading)
5. [参考答案](./solutions)

## 练习与实践入口

读完主文后完成 [练习题](./exercises)，再按 [项目实践](./practice) 解析一次真实的 WebAuthn 断言。最后到 [参考答案](./solutions) 核对。

## 延伸阅读入口

[延伸阅读](./reading) 收录 WebAuthn 规范、FIDO Passkey 文档、EIP-7951 与 SimpleWebAuthn。
