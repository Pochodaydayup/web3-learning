# 第 5 章练习题参考答案

## 概念题

1. 注册调用 `navigator.credentials.create()`，返回 `clientDataJSON`、`attestationObject`（可解析出公钥与 credentialId）；断言调用 `navigator.credentials.get()`，返回 `authenticatorData`、`clientDataJSON`、`signature`（DER）与可选的 `userHandle`。
2. `clientDataHash = SHA-256(clientDataJSON)`；`messageHash = SHA-256(authenticatorData || clientDataHash)`。Challenge 放在 `clientDataJSON.challenge` 里（base64url），是 messageHash 的间接输入；验签前还必须核对 challenge 是否是本次生成且未使用的值。
3. 因为 `ecrecover` 只支持 secp256k1，而 Passkey 的 ES256 使用 P-256（secp256r1）；两者曲线参数与哈希算法都不同。EIP-7951 在 L1 上提供协议级的 P-256 验签预编译（通常记作 `0x0100`），降低链上验签成本。
4. `authenticatorData` 包含 `rpIdHash`（32 字节）、flags（1 字节）、signCount（4 字节）以及注册阶段的凭证数据等。同步型 Passkey 通常始终返回 0 或不保证递增，因此 signCount 不能作为可靠的克隆检测手段，应依靠 challenge 一次性和权限策略。

## 分析题

1. WebAuthn 签名不是对 challenge 直接做的，而是对 `SHA-256(authenticatorData || SHA-256(clientDataJSON))` 签名。直接拿 challenge 当 messageHash 必然验不过。正确步骤：base64url 解码 → 解析 clientDataJSON 并校验 type/challenge/origin → 计算 clientDataHash → 拼接 authenticatorData 与 clientDataHash → SHA-256 得到 messageHash → 用 P-256 公钥验证 DER 解析后的 (r, s)。
2. 攻击者可以把从别处（另一个网站、另一个操作）拿到的合法 WebAuthn 断言重放到这个合约上，因为只要签名有效就能通过。修复：链上保存并核对 rpIdHash（必要时核对 origin 哈希），把 challenge 绑定到本次操作摘要（如 userOpHash、chainId、账户地址、nonce），并在链上记录已使用的 challenge 或递增 nonce，重复使用直接拒绝。
3. 问题：设备丢失后没有可用凭证；设备绑定型没有平台同步；域名变更导致 RP ID 不再匹配。改进：允许注册多把 Passkey（手机 + 电脑 + 硬件密钥）；提供独立恢复路径（社交恢复或备用 ECDSA 钥匙）；为域名迁移预留稳定 RP ID 或迁移/恢复流程。

## 代码题

1. 参考伪代码：
   ```ts
   const clientDataHash = sha256(clientDataJSONBytes);
   const messageHash = sha256(concatBytes(authenticatorData, clientDataHash));

   function parseDer(sig: Uint8Array) {
     // 0x30 <len> 0x02 <lenR> r 0x02 <lenS> s
     const r = toFixed32(sig.slice(rStart, rStart + rLen));
     const s = toFixed32(sig.slice(sStart, sStart + sLen));
     return { r, s };
   }
   ```
   注意长度不足 32 字节时左侧补零，过长或负整数（高位为 1 且前面无 0x00）要按 DER 规则处理。
2. 伪代码：
   ```solidity
   function validate(bytes32 rpIdHash, bytes1 flags, bytes32 messageHash,
       bytes32 r, bytes32 s, uint256 x, uint256 y, bytes32 challenge)
       internal view returns (bool) {
       if (rpIdHash != expectedRpIdHash) return false;
       if ((uint8(flags) & 0x01) == 0) return false; // 至少要求 UP
       if (usedChallenge[challenge]) return false;
       // 标记 challenge 已使用后，再调用 P-256 验证（顺序与原子性要按业务处理）
       return verifyP256(messageHash, r, s, x, y);
   }
   ```
   实际实现中，`messageHash` 必须已包含 `authenticatorData` 与 `clientDataHash`，challenge 与本次操作摘要的绑定由外部验证。
3. 思路：操作开始时生成随机 challenge 并记录「未使用」及其绑定的操作摘要；提交时要求 challenge 与当前操作匹配，并在验证通过后把 `usedChallenge = true` 或递增账户 nonce；过期未使用的 challenge 可由链上时间判断失效。这样同一份断言无法用于第二次操作。

## 实践验收清单

- [ ] 成功在本地或 HTTPS 环境注册并断言一把 ES256 Passkey。
- [ ] 能列出 `authenticatorData` 的 rpIdHash、flags、signCount 并解释含义。
- [ ] 脚本算出的 `messageHash` 与链下验签结果一致。
- [ ] DER 解析能处理长度不足 32 字节的 `r`、`s`。
- [ ] 最小 Solidity 验证器通过正常签名与至少三类失败测试。
- [ ] 验证了重复 challenge、错误 rpIdHash、错误公钥会被拒绝。
- [ ] 记录了一个自己踩过的坑（例如拼接顺序或 base64url 编码）。
