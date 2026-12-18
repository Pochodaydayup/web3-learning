# 第 1 章练习题

## 概念题

1. 状态机不变量测试和普通 fuzz 测试在「输入」和「失败产物」上有什么不同？
2. 为什么 handler 里要用 `bound` 而不是完全依赖 `vm.assume` 来约束参数？
3. 幽灵变量解决什么问题？更新幽灵变量时为什么必须和被测调用保持原子一致？
4. `fail_on_revert = false` 和 `fail_on_revert = true` 各自隐含了什么测试假设？

## 分析题

1. 某团队只写了 `invariant_BalanceNonNegative`，测试跑了很久都是绿灯。请指出这条不变量的问题，并至少补写两条真正有意义的性质。
2. 一个金库的 handler 只模拟了 `deposit` 和 `withdraw`，没有模拟管理员修改手续费、暂停恢复和多用户操作。请分析它可能漏掉哪三类问题。
3. 测试报告里出现一条长达 30 步的失败序列，但资产已经在第 2 步出错。你会如何利用缩小序列，并把结果沉淀成回归测试？
4. 某项目直接对业务合约调用 `targetContract(address(vault))`，测试结果全是 revert，什么也没发现。请解释原因并给出改造步骤。

## 代码题

1. 为下面的 `Vault` 写一个 handler：支持两个用户、用 `bound` 约束金额、并维护 `ghostDeposited` 与 `ghostWithdrawn`。注意给出 `Vault` 的关键接口即可。
2. 为 `Vault` 设计三条不变量：偿付能力、份额守恒、幽灵变量会计一致性，并说明每条为什么用 `assertGe` 或 `assertEq`。
3. 写一段 `setUp`，只允许 fuzzer 调用 handler 的 `deposit` 和 `withdraw`；再说明如果还要覆盖管理员函数 `setFee`，应如何调整。
