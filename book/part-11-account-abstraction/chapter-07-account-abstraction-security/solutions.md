# 第 7 章练习题参考答案

## 概念题

1. 授权元组只有 `chain_id`、委托目标地址、nonce 和签名，没有有效期、金额、函数范围或用途说明，且 `chain_id=0` 时可跨链。用户看到「验证」「升级」就可能签下，实际上是把账户代码交给目标合约；因签名可由任何人提交，攻击者拿到即可执行。
2. 构造函数禁用初始化，是防止实现合约本身被初始化后被人控制；账户初始化必须原子完成，是因为未初始化的地址是一个公开的抢占窗口，攻击者可以先调用 `initialize` 把 owner 设成自己。
3. 示例：①只按 target 放行，攻击者调用 `approve` / `transferFrom`；②允许 `multicall` 或 Router 任意调用，把危险调用包在里面；③允许 `delegatecall` 或管理函数，直接修改账户状态或安装模块；④只限单笔不限累计，拆成多笔绕过。防护：默认拒绝、selector + 参数级校验、禁止危险调用、链上累计额度、短期有效、可撤销、隔离管理函数。
4. 五要素：链（chainId）、合约/账户（verifyingContract）、次数（nonce）、时间（validUntil/validAfter）、用途（操作摘要/字段）。例如 EIP-712 漏掉 chainId，同一签名可在另一条链的同一合约上重放；漏掉 nonce，则可重复使用；漏掉过期时间，可被长期延迟执行。

## 分析题

1. 时间线：用户打开钓鱼页面 → 钱包弹出「验证/领取」签名 → 实际签的是 7702 授权元组（可能 `chain_id=0`）→ 攻击者提交 0x04 交易把代码委托给恶意实现 → 后续调用用户地址执行攻击者代码或利用未初始化实现转走资产 → 用户发现时需清空委托并抢救资产。钱包侧：解析并展示委托目标、链范围，对 `chain_id=0` 与未知目标强提示或默认拒绝，提供一键清空委托。用户侧：不在陌生站点签看不懂的请求，核对链与目标地址，发现异常立即清空委托、撤销 ERC-20 授权并转移资产。
2. 风险一：只校验 sender，没有限制 `callData` 的 target/selector/金额，攻击者可以让允许的 sender 调用任意合约消耗存款；风险二：`postOp` 调用用户指定的 ERC-20 合约，可能被重入或恶意代币回调；风险三：`postOp` 中外部调用 revert 会让结算失败，导致 Bundler 或账户损失。修复：验证阶段严格解码并限制 target、selector、金额、gas 上限与有效期；只向白名单代币收费；`postOp` 使用 CEI 与重入锁、限制 gas、失败时记录欠款而不是 revert；设置单用户与全局限额并监控。
3. 原因：V2 改了存储布局或策略映射但没有迁移旧策略；升级/撤销没有清理旧 Session Key；升级函数权限过宽或缺少 timelock；Session Key 验证仍指向旧 Validator。整改：升级前检查槽位兼容或使用命名空间存储；升级时原子地撤销旧策略、递增版本/nonce；撤销走链上状态；升级只允许受信入口并加 timelock、多签与事件；补测试覆盖「升级后旧凭证全部失效」。

## 代码题

1. 骨架：
   ```solidity
   function validateUserOp(
       PackedUserOperation calldata userOp,
       bytes32 userOpHash,
       uint256 missingAccountFunds
   ) external returns (uint256 validationData) {
       if (msg.sender != address(entryPoint)) revert Unauthorized();
       if (!_isValidSignature(userOpHash, userOp.signature)) return 1;
       if (missingAccountFunds > 0) {
           (bool ok,) = msg.sender.call{value: missingAccountFunds}("");
           if (!ok) revert PrefundFailed();
       }
       return 0;
   }
   ```
2. 加固版伪代码：
   ```solidity
   function checkSession(bytes32 id, address target, uint256 value, bytes calldata data)
       internal returns (bool) {
       SessionPolicy memory p = policies[id];
       if (p.revoked || block.timestamp < p.validAfter || block.timestamp > p.validUntil) return false;
       bytes4 sel = bytes4(data[:4]);
       if (target != p.target || sel != p.selector || _isForbidden(sel)) return false;
       uint256 amount = _decodeAmount(data); // 严格解码，拒绝偏移与未知构建
       if (amount > p.maxAmountPerTx || value > p.maxNativeValue) return false;
       if (spent[id] + amount > p.limit) return false;
       spent[id] += amount;
       return true;
   }
   ```
   实际的分组限额与时间窗口要按业务定义，解码器应拒绝非预期 calldata 长度与动态类型。
3. 骨架：
   ```solidity
   function postOp(PostOpMode mode, bytes calldata context, uint256 actualGasCost) external {
       if (msg.sender != address(entryPoint) || locked) revert Unauthorized();
       locked = true;
       // 1. 先更新内部账本（已收费、欠款、限额）；2. 再尝试向白名单代币收款
       // 3. 外部调用失败记录欠款，不 revert 整个 postOp；4. 不信任未校验的 context
       locked = false;
   }
   ```
   外部调用失败时应记录欠款或进入可重试状态，避免因为收款失败让 `postOp` revert 影响 Bundler 与后续结算。

## 实践验收清单

- [ ] 威胁模型表覆盖了资产、角色、能力与攻击动机。
- [ ] 至少有一个 PoC 在修复前能成功复现攻击，并有运行输出。
- [ ] 修复后同一个 PoC 被正确拒绝，正常路径测试仍然通过。
- [ ] `validateUserOp` / `execute` / 模块安装入口都有访问控制检查。
- [ ] Session Key 测试覆盖了 selector、参数、累计额度和有效期。
- [ ] 审计报告逐项回应了本章审计清单，并列出已知风险。
- [ ] 给出了 7702 委托的检测与清空方案，以及撤销 Session Key 的链上路径。
