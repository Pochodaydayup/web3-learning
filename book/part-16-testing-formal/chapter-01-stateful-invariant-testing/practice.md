# 第 1 章项目实践

## 实践目标

在一个最小 Foundry 项目里，把一个带存取款逻辑的 `Vault` 从单元测试升级到状态机不变量测试：写出可复用的 handler、幽灵变量和至少三条不变量，并故意注入一个 bug，验证工具能够找到、缩小并复现它。

## 操作步骤

1. 新建 Foundry 项目，编写 `Vault`：支持 `deposit()` 与 `withdraw(uint256)`，用 `shares`、`totalShares` 记录份额，并额外保留一个可选的 `setFee` 或 `pause` 入口用于扩展练习。
2. 为 `Vault` 写 3 到 5 条普通单元测试，覆盖正常存取、零金额、余额不足，先确认业务基线行为。
3. 编写 `VaultHandler`：至少两个普通用户角色，参数使用 `bound` 收进合法范围，成功调用后更新 `ghostDeposited`、`ghostWithdrawn`。
4. 编写 `VaultInvariantTest`：在 `setUp` 中部署 `Vault` 与 handler，用 `targetContract` 或 `targetSelector` 限定行动集合，配置 `runs`、`depth`、`fail_on_revert`。
5. 写三条不变量：合约 ETH 余额不小于 `totalShares`；幽灵净流入等于合约余额；所有用户份额与 `totalShares` 一致（可用幽灵变量维护份额和）。
6. 先跑通测试，再把 `withdraw` 中的 `totalShares -= amount` 注释掉，重新运行，确认不变量失败并记录缩小后的调用序列。
7. 打开 `fail_on_revert = true`，检查 handler 是否仍只发出合法动作；如有误报，回到 handler 修正前置条件。
8. 额外尝试把 `targetSelector` 收窄到只允许 `deposit`，观察哪些不变量或失败路径不再出现，理解行动集合与发现能力的关系。
9. 恢复业务代码，把缩小序列改写成一条确定的单元测试，确认它能稳定复现旧 bug，并在修复后通过。
10. 整理一份短说明：记录配置、行动集合、被排除的入口及原因、发现的问题与回归测试位置。

## 交付物

1. 可运行的 `Vault`、`VaultHandler`、`VaultInvariantTest` 源码。
2. 一份 `foundry.toml` 的 `[invariant]` 配置与运行输出记录。
3. 一份缩小的失败调用序列及对应的回归单元测试。
4. 一页测试设计说明：三条不变量分别守护什么风险、哪些入口暂未覆盖、收窄行动集合后的观察。
