# 第 1 章练习题参考答案

## 概念题

1. 普通 fuzz 的输入是一组随机参数，通常验证一次调用；状态机不变量测试的输入是「函数 + 参数 + 调用者」组成的多步序列，并在每一步之后检查系统性质。前者的失败产物是一组反例参数，后者是一条调用序列，经过缩小后成为最小复现路径。
2. `vm.assume` 是拒绝采样，条件苛刻时会丢弃大量随机输入，降低有效调用比例；`bound` 把任意输入确定性地映射到合法区间，覆盖率更稳定，也更容易表达 handler 的合法动作边界。
3. 幽灵变量记录合约没有暴露的累计量或跨用户汇总，用来把「实际状态」和「测试侧预期账本」对账。更新放在被测调用成功之后，业务调用一旦 revert，整个 handler 调用也会回滚，不会凭空增加幽灵计数。
4. `false` 假设 fuzzer 可能发出非法动作，忽略 revert 继续探索，但会吞掉「本应合法的动作意外 revert」；`true` 假设 handler 只生成合法动作，任何 revert 都判失败，能抓意外回滚，但要求 handler 前置条件严格。

## 分析题

1. `BalanceNonNegative` 对无符号整数几乎恒真，无法被合理 bug 推翻。应补写与业务相关的性质：合约 ETH 余额不小于 `totalShares`；所有用户份额之和等于 `totalShares`；只有 owner 能改费率或暂停；暂停期间不能新增存款；幽灵净流入等于合约余额。
2. 可能漏掉：权限与参数类问题，例如管理员改费率后旧仓位按新费率结算、非管理员越权；全局状态类问题，例如暂停期间某个漏检入口仍可存取；多用户与回调类问题，例如 A 的操作影响 B 的份额、重入时状态尚未更新导致重复提款。
3. 先读最小序列，确认每一步的调用者、参数与前后状态，找出最先违反不变量的那一步，而不是只看最后一步。然后把最小序列写成确定的单元测试，确认修复前失败、修复后通过；同时保留不变量，防止未来重构重新引入问题。
4. 直接以业务合约为目标会让 fuzzer 调用所有公开函数并生成大量非法输入，多数调用被 `require` 挡掉；若 `fail_on_revert = false`，这些回滚又被忽略，测试没有有效状态转移。改造步骤：新增 handler 包装合法动作，用 `bound` 和 `vm.prank` 控制输入与角色；用 `targetContract(address(handler))` 收窄目标；补齐幽灵变量与不变量；再评估 `fail_on_revert = true`。

## 代码题

1. Handler 的核心结构：维护 `actors` 数组与两个幽灵变量；`deposit` 中用 `bound` 生成金额、`vm.deal` 补足余额、`vm.prank` 切换调用者，调用成功后累加 `ghostDeposited`；`withdraw` 先读用户份额，为零则直接返回，否则用 `bound` 限制取款额不超过份额，调用成功后累加 `ghostWithdrawn`。关键片段如下：

```solidity
function deposit(uint256 rawAmount, uint256 rawActor) external {
    address actor = actors[bound(rawActor, 0, actors.length - 1)];
    uint256 amount = bound(rawAmount, 1, 10 ether);
    vm.deal(actor, actor.balance + amount);
    vm.prank(actor);
    vault.deposit{value: amount}();
    ghostDeposited += amount;
}

function withdraw(uint256 rawAmount, uint256 rawActor) external {
    address actor = actors[bound(rawActor, 0, actors.length - 1)];
    uint256 owned = vault.shares(actor);
    if (owned == 0) return;
    uint256 amount = bound(rawAmount, 1, owned);
    vm.prank(actor);
    vault.withdraw(amount);
    ghostWithdrawn += amount;
}
```

2. 三条不变量：

```solidity
function invariant_Solvency() public view {
    assertGe(address(vault).balance, vault.totalShares());
}

function invariant_GhostAccounting() public view {
    assertEq(address(vault).balance, handler.ghostDeposited() - handler.ghostWithdrawn());
}

function invariant_SharesMatchGhost() public view {
    assertEq(vault.totalShares(), handler.ghostTotalShares());
}
```

偿付能力用 `assertGe`，因为真实合约可能收到强制转入的 ETH，实际余额允许略高于账本；幽灵会计和份额守恒用 `assertEq`，因为测试里只有 handler 能改变资金和份额，任何不等都说明记账不一致。

3. 在 `setUp` 中部署 `Vault` 和 handler，构造包含 `deposit`、`withdraw` 两个 selector 的数组，调用 `targetSelector(FuzzSelector({ addr: address(handler), selectors: selectors }))`，并用 `targetContract(address(handler))` 锁定目标。若要覆盖 `setFee`，在 handler 增加一个包装函数，用 `vm.prank(owner)` 调用后更新幽灵变量，并把数组长度改为 3、加入 `setFee` 的 selector；另外补一条「普通用户调用 `setFee` 应回滚」的负向测试。

## 实践验收清单

- [ ] 项目能通过 `forge test`，普通单元测试覆盖正常存取与失败路径。
- [ ] Handler 使用 `bound` 约束金额，并至少模拟两个普通用户。
- [ ] 至少实现偿付能力、幽灵会计一致性和份额守恒三条不变量。
- [ ] 故意注入 bug 后，不变量测试能失败并输出缩小后的调用序列。
- [ ] 打开 `fail_on_revert = true` 后没有因 handler 建模错误产生大量误报。
- [ ] 缩小序列已改写成确定的回归单元测试，修复前失败、修复后通过。
- [ ] 测试设计说明写清了行动集合、未覆盖入口及原因。
