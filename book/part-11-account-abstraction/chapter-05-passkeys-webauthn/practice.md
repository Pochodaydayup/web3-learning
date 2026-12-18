# 第 5 章项目实践

## 实践目标

亲手解析一次真实的 WebAuthn 断言：从浏览器拿到 `authenticatorData`、`clientDataJSON` 与 DER 签名，自己算出 `messageHash` 并完成 P-256 验签，再把它接到一个最小链上验证器。

## 操作步骤

1. 在本地用 HTTPS 或 `localhost` 搭一个最小页面，调用 `navigator.credentials.create()` 注册一把 ES256 Passkey。
2. 再调用 `navigator.credentials.get()`，把返回的 `authenticatorData`、`clientDataJSON`、`signature` 以 base64url 打印出来。
3. 在 Node 或浏览器脚本中：
   - 解码 base64url 得到原始字节；
   - 解析 `clientDataJSON`，检查 `type`、`challenge`、`origin`；
   - 计算 `clientDataHash = SHA-256(clientDataJSON)` 与 `messageHash = SHA-256(authenticatorData || clientDataHash)`；
   - 解析 `authenticatorData` 的前 32 字节 `rpIdHash`、1 字节 flags、4 字节 signCount。
4. 把 DER 签名解析成 32 字节 `r` 与 `s`，处理长度不足 32 字节时左侧补零的情况。
5. 用 Node 的 `crypto.verify`（或 WebCrypto）验证签名；确认你对 `messageHash` 的拼接顺序理解正确。
6. 写一个最小 Solidity 验证器，记录 `rpIdHash`、公钥 `(x, y)`，在测试中使用已知向量验证签名，并覆盖 challenge 重复使用、flags 不满足、公钥错误三类失败。
7. 如果测试网支持，把验证器部署到 Sepolia，验证链上 EIP-7951 或验证库的结果与链下一致。
8. 记录一次错误案例（例如改错拼接顺序），说明它为什么失败。

## 交付物

1. 一份真实断言的原始字段摘录（可截断私钥相关数据，但不要伪造）。
2. 一份脚本：计算 `messageHash`、解析 DER、完成 P-256 验签。
3. 最小验证器源码与 Foundry 测试输出。
4. 一页复盘：链下与链上验签结果是否一致，遇到哪些坑。
