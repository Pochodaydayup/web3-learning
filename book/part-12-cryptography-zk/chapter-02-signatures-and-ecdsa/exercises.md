# 第 2 章练习题

## 概念题

1. 私钥、公钥、地址之间的关系是什么？为什么不能从地址反推私钥？
2. ECDSA 签名里的 r、s、v 分别做什么？为什么 `ecrecover` 不需要输入公钥？
3. EIP-191 的 `\x19` 前缀解决了什么问题？EIP-712 比 `personal_sign` 多绑定了哪些上下文？
4. EIP-1271 的 `isValidSignature` 返回什么值才算有效？为什么只看调用成功不够？

## 分析题

1. 某 dApp 用 `keccak256(abi.encodePacked(user, nonce))` 作为登录摘要，没有 chainId 和 domain。指出至少两个重放风险。
2. 一个合约把 `ecrecover` 的结果直接和 `owner` 比较，但用户可能是 EIP-1271 智能账户。会发生什么？怎么改？
3. 如果 ECDSA 签名中的随机数 k 在两次签名里重复使用，会泄露什么？为什么现代库用 RFC 6979？
4. 某前端用 `signMessage` 让用户签一段「登录即表示同意转移全部 NFT」的文本。你会如何改这个设计？

## 代码题

1. 用 viem 或 ethers 对一个 EIP-712 的 Order 结构签名，并用 `verifyTypedData` 在本地验证通过；打印 domain、types、message 和签名。
2. 写一个 Solidity 合约（用 OpenZeppelin 的 EIP712 与 ECDSA）验证第 1 题的签名，加入 nonce 和 deadline 检查，并写一个重放测试。
3. 不依赖 OpenZeppelin，手写一次 `ecrecover` 调用并补充防护：检查零地址、low-s 和 `v` 的合法范围，说明你防住了什么。
