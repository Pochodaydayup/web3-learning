# 第 2 章项目实践

## 实践目标

实现一条完整的「链下 EIP-712 订单签名 → 链上验证成交」链路，并用负例覆盖重放、过期、域不匹配和签名者不匹配四类风险，把签名边界真正落到代码里。

## 操作步骤

1. 定义一个 `Order` 结构：`maker`、`tokenId`、`price`、`nonce`、`deadline`，并写清每个字段的业务含义。
2. 在合约里用 OpenZeppelin 的 `EIP712` 和 `ECDSA` 计算 `ORDER_TYPEHASH` 与摘要，domain 固定为 `name="PracticeMarket"`、`version="1"`、`chainId`、`verifyingContract`。
3. 写 `fill(Order calldata o, bytes calldata sig)`：校验 `deadline`、`nonce` 未使用、`recover(digest, sig) == o.maker`，然后标记 nonce 并执行你的占位业务（可以只是记录事件）。
4. 在前端脚本（viem 或 ethers）里用同样的 domain、types、message 签名，先在本地调用 `verifyTypedData` 确认通过。
5. 把签名交给合约，确认首次调用成功；用同一份签名再调用一次，确认因 nonce 已使用而失败。
6. 写 4 个负例测试：
   - 改掉 domain 里的 `chainId` 或 `verifyingContract`；
   - 把 `deadline` 改成过去的时间；
   - 换一个 `maker` 却复用原签名；
   - 改动订单里任一字段（如 `price`）。
7. 再补一个智能账户视角的测试：让一个实现 `IERC1271` 的合约钱包作为 `maker`，对比「直接用 `ecrecover`」与「用 `SignatureChecker`」的结果差异。
8. 用一句话总结每个负例对应的签名边界，并在 README 里说明你的 domain 为什么这样设计。

## 交付物

1. 合约代码与 Foundry（或 Hardhat）测试，包含正例和全部负例。
2. 前端签名脚本与本地验证输出（含一份真实签名样例）。
3. 一页复盘：EIP-712 domain 字段表、nonce/deadline 设计方案、`ecrecover` 与 1271 的差异说明。
