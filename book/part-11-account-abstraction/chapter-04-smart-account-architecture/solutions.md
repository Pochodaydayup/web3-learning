# 第 4 章练习题参考答案

## 概念题

1. Validator 判断操作或签名是否有效；Executor 被授权主动触发执行；Fallback 处理核心账户没有的函数选择器。验证和执行分开，是为了让「谁同意」与「谁能动手」分别受限，避免一个模块同时拥有过大权限。
2. 至少包括：目标地址白名单、允许的函数选择器、金额或累计额度、有效期（`validAfter` / `validUntil`）、nonce 或撤销状态；此外还应绑定 chainId 与账户地址。
3. 延时窗口让原主人有机会发现并取消一次非预期的恢复，也能把社工攻击的时间成本显性化。恢复后如果只添加新钥匙而不移除旧钥匙，被盗的旧钥匙仍然有效，恢复等于没做。
4. 有效时返回 `0x1626ba7e`，否则返回其他值或 revert。智能账户的签名可能来自 Passkey、多签或 Session Key，`ecrecover` 只能验证 secp256k1 的 EOA 签名，无法表达合约账户的验证逻辑。

## 分析题

1. 路径一：只限制目标合约而不限制 selector，攻击者调用 Router 的其他函数或任意调用入口；路径二：允许 `multicall` 或 `delegatecall`，把危险调用藏进允许的调用里；路径三：只限制单笔额度，分多笔小额绕过累计检查；路径四：调用 `approve` 把代币授权给攻击者（如果 selector 允许）。
2. 风险一：守护人被社工或合谋后，原主人来不及反应就被换掉钥匙；风险二：没有通知与取消窗口，误操作不可逆。改进：加入 24~72 小时延时、恢复通知、原钥匙在延时内可取消、阈值与守护人分散，并让恢复后旧钥匙失效。
3. 常见原因：升级后规则或存储结构变化，但旧策略没有被清理；Session Key 撤销只依赖链下缓存；或者升级函数缺少对策略版本的检查。升级时应同步考虑策略迁移与失效，撤销要走链上状态，升级与模块安装要发事件，并在测试中覆盖旧策略失效。

## 代码题

1. 骨架：
   ```solidity
   function isValidSignature(bytes32 hash, bytes calldata signature)
       external view override returns (bytes4) {
       if (_verify(hash, signature)) {
           return 0x1626ba7e;
       }
       return 0xffffffff;
   }
   ```
   `hash` 应由 EIP-712 对包含域（name、version、chainId、verifyingContract）和消息字段的结构化数据做哈希得到，并包含 nonce 与过期时间。
2. 伪代码：
   ```solidity
   function checkPolicy(bytes32 id, address target, bytes4 selector, uint256 amount)
       internal view returns (bool) {
       SessionPolicy memory p = policies[id];
       if (p.revoked) return false;
       if (block.timestamp < p.validAfter || block.timestamp > p.validUntil) return false;
       if (target != p.target || selector != p.selector) return false;
       if (amount > p.maxAmountPerTx || spent[id] + amount > p.dailyLimit) return false;
       return true;
   }
   ```
   实际实现还应检查 nonce、解码 calldata，并防止 `multicall` / `delegatecall` 等绕过。
3. 访问控制骨架：
   ```solidity
   modifier onlySelfOrEntryPoint() {
       if (msg.sender != address(this) && msg.sender != address(entryPoint)) {
           revert Unauthorized();
       }
       _;
   }

   function installModule(address module, uint256 moduleType, bytes calldata data)
       external onlySelfOrEntryPoint {
       // 校验模块地址、类型、接口与 selector 冲突
       emit ModuleInstalled(moduleType, module, data);
   }
   ```
   卸载时同样要有 `ModuleUninstalled` 事件，并清理授权映射。

## 实践验收清单

- [ ] 合约编译通过，`forge test -vv` 全部通过。
- [ ] 正常 Session Key 执行成功，nonce 与累计额度正确更新。
- [ ] 过期、目标错误、selector 错误、超限、撤销五类测试都被正确拒绝。
- [ ] EIP-1271 有效签名返回 `0x1626ba7e`，无效签名返回 `0xffffffff`。
- [ ] 至少尝试了一种绕过路径（如 `multicall` 或 `approve`），并记录结论。
- [ ] 模块安装与卸载函数受访问控制保护，且有事件。
- [ ] 交付物中的策略字段表把每个字段对应的攻击讲清楚。
