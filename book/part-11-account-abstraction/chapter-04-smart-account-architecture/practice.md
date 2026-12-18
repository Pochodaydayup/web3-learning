# 第 4 章项目实践

## 实践目标

用 Solidity 实现一个最小智能账户原型：带有 Validator、Session Key 策略校验和 EIP-1271 验签，并用测试证明正常路径与五类异常路径都被正确拦截。

## 操作步骤

1. 新建一个 Foundry 项目，写一个最小账户合约，包含：
   - `execute(address target, uint256 value, bytes calldata data)`，仅账户自身或受信入口可调用；
   - `isValidSignature(bytes32 hash, bytes calldata signature)`，实现 EIP-1271。
2. 定义 `SessionPolicy`：
   - `target`、`selector`、`maxAmountPerTx`、`validAfter`、`validUntil`、`nonce`、`revoked`。
3. 实现 Session Key 验证函数：
   - 检查策略未撤销、时间窗有效、nonce 匹配；
   - 检查调用目标与 selector 是否在白名单内；
   - 解码 calldata 中的金额，检查是否超过单笔与累计限额；
   - 不要把策略检查只放在前端。
4. 写测试覆盖：
   - 正常执行成功并推进 nonce / 累计额度；
   - 过期后被拒绝；
   - selector 或 target 不匹配被拒绝；
   - 超出限额被拒绝；
   - 撤销后立刻被拒绝。
5. 写一个 EIP-1271 测试：用 EIP-712 生成摘要，验证有效签名返回 `0x1626ba7e`、错误签名返回 `0xffffffff`。
6. 额外写一个「绕过测试」：尝试通过 `multicall` 或 `approve` 绕过策略，确认会被拦截；如果拦不住，记录原因。
7. 运行 `forge test -vv`，保存测试结果与 gas 报告。

## 交付物

1. 最小账户与 Session Key 验证器的源码。
2. 通过全部测试的终端输出，至少包含成功路径与五类失败路径。
3. 一份策略字段说明表：每个字段防的是什么攻击。
4. 一份绕过测试笔记：发现了哪些风险，如何修复或标注为已知限制。
