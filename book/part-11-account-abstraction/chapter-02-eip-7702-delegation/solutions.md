# 第 2 章练习题参考答案

## 概念题

1. `[chain_id, address, nonce, y_parity, r, s]`。`address` 是委托目标；为零地址表示清空该账户的委托代码。
2. 用来区分签名域：授权签名的原文是 `keccak256(0x05 || rlp([chain_id, address, nonce]))`，`0x05` 避免与交易签名等其他场景的哈希混淆，也防止跨类型重放。
3. 23 字节（3 字节前缀 + 20 字节地址）。EIP-3541 禁止部署以 `0xEF` 开头的新代码，所以 `0xef0100` 不会和普通合约字节码冲突。
4. 表示该授权对所有链都有效。便利是一次签名可覆盖多链；风险是签名泄露或被钓鱼后可在其他链复用，只要当地 authority 的 nonce 仍然匹配。

## 分析题

1. 元组里只有 chain_id、目标地址和 nonce，没有有效期与用途说明。用户签下后，攻击者把这份元组放进 0x04 交易提交，authority 的代码就被设为攻击者合约的委托指示符；之后调用该地址（或后续转账）会执行攻击者指定的代码，从而转走资产或滥用已有授权。
2. 授权列表在交易体执行前处理：写入委托和递增 authority nonce 属于交易前段的状态变更，不随后面的调用 revert 回滚。工程上要把「授权生效」和「调用结果」分开记录，UI 不能只显示「交易失败」而隐瞒委托已生效。
3. 交易发送者的 nonce 会先因这笔交易本身递增；如果 authority 就是发送者，授权元组处理时看到的 nonce 已经是加一后的值，所以元组里的 nonce 通常应为交易 nonce + 1。写错会导致元组被跳过，或以旧 nonce 复用失败；具体顺序以规范和客户端实现为准。

## 代码题

1. 参考实现：
   ```solidity
   function isDelegation(address account) internal view returns (bool) {
       bytes memory code = account.code;
       return code.length == 23 && code[0] == 0xef && code[1] == 0x01 && code[2] == 0x00;
   }

   function delegationTarget(address account) internal view returns (address target) {
       bytes memory code = account.code;
       if (!isDelegation(account)) return address(0);
       assembly {
           target := shr(96, mload(add(code, 0x23)))
       }
   }
   ```
2. 思路：`const code = await provider.getCode(addr)`；`code === "0x"` 是空代码；长度大于 23 且不是 `0xef0100` 前缀是普通合约；`code.length === 2 + 46` 且以 `0xef0100` 开头是 7702 委托；其余需要单独处理（如构造中等）。
3. 步骤：`encoded = rlp([chain_id, target, nonce])`；`digest = keccak256(concat([0x05], encoded))`；对 digest 做 secp256k1 签名得到 `y_parity, r, s`。把 `chain_id` 改成 0 后，同一摘要不再绑定具体链，签名可在多链使用，也更容易被跨链复用。

## 实践验收清单

- [ ] 委托前 `eth_getCode` 为 `0x`，委托后为 23 字节且以 `0xef0100` 开头。
- [ ] 记录了两枚授权元组的完整字段与对应交易哈希。
- [ ] 解释了 0x04 交易中发送者与 authority 的 nonce 各自怎样变化。
- [ ] 验证了 `address = 0x0` 的授权可以把代码清空。
- [ ] 记录了 gas 实际由谁支付，并说明 relayer 角色。
- [ ] 能找到交易中的 `authorization_list` 并读懂每个字段。
- [ ] 风险复盘覆盖了钓鱼授权、撤销方式和交易失败但委托生效的情形。
