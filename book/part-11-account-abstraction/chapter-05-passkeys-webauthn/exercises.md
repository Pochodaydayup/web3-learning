# 第 5 章练习题

## 概念题

1. WebAuthn 的注册与断言分别调用哪个浏览器 API？各自返回哪些关键字段？
2. WebAuthn 断言的 `messageHash` 是怎样计算出来的？与 challenge 是什么关系？
3. 为什么 `ecrecover` 不能验证 Passkey 签名？EIP-7951 解决了什么问题？
4. `authenticatorData` 里包含哪些关键字段？为什么不能依赖 `signCount` 防克隆？

## 分析题

1. 某钱包把 challenge 直接当成 `messageHash` 交给 P-256 验签，结果真实的 Passkey 签名全部失败。请解释原因并写出正确计算步骤。
2. 某合约只验证了 P-256 签名有效，却没有核对 `rpIdHash` 与 challenge。攻击者可以怎样重放？给出修复方案。
3. 某产品只允许注册一把设备绑定型 Passkey，且换域名后没有迁移方案。用户换手机后无法操作。请列出问题与至少两条改进措施。

## 代码题

1. 用 TypeScript 伪代码从断言响应计算 `clientDataHash` 与 `messageHash`，并把 DER 签名解析为 32 字节的 `r`、`s`。
2. 写一个 Solidity 验证入口的伪代码：检查 `rpIdHash`、flags、challenge 是否已使用，再调用 P-256 验证。
3. 设计一种一次性 challenge 的生成与消费流程（链上 nonce 或链下 challenge + 链上标记），说明它怎样阻止重放。
