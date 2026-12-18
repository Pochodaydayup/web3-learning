# 第 2 章项目实践

## 实践目标

给一个最小记账合约写一份共享 harness，让 Echidna 和 Medusa 都能对同一组动作和同一组性质做属性 fuzzing；观察 corpus 跨运行复用、序列长度变化和故意注入 bug 时的反例输出，最后整理一份多引擎运行报告。

## 操作步骤

1. 新建 Foundry 项目，写一个 `ShareLedger` 合约：`deposit(uint256)`、`withdraw(uint256)`、`transfer(address, uint256)`，用 `balanceOf` 和 `totalShares` 记录状态；至少实现一个 `pause` 或 `setFee` 管理入口用于权限练习。
2. 编写 `ShareLedgerFuzz` harness：通过 `StdUtils` 使用 `bound`，公开动作函数，维护 `ghostDeposited`、`ghostWithdrawn` 等幽灵变量，不依赖测试框架专属入口。
3. 在 harness 中写属性函数：Echidna 用 `echidna_` 前缀，Medusa 用 `property_` 前缀；分别覆盖会计守恒（`totalShares == ghostDeposited - ghostWithdrawn`）、暂停期间不能新增仓位、非 owner 不能修改参数等性质。
4. 另写一个断言模式分支：在 `withdraw` 成功后加入 `assert(totalShares == ghostDeposited - ghostWithdrawn)`，确认 Echidna 的 `testMode: assertion` 能识别断言失败。
5. 安装 Echidna，编写 `echidna.yaml`（至少包含 `testMode`、`seqLen`、`testLimit`、`corpusDir`、`coverage`），运行 `echidna . --contract ShareLedgerFuzz --config echidna.yaml`；如果本机安装受限，记录安装阻塞点和替代方案。
6. 相隔一段时间运行两次，比较两次的 corpus 目录内容与输出，说明 corpus 是否被复用、覆盖是否有变化。
7. 故意在 `withdraw` 中注释掉 `totalShares -= amount`，确认 Echidna 报告反例并缩小序列；恢复后保存最小反例。
8. 安装 Medusa，运行 `medusa init` 生成 `medusa.json`，设置目标合约与合理的 `testLimit`、序列长度、worker 数，再运行 `medusa fuzz`；记录它与 Echidna 的差异。
9. 把两套引擎的输出整理成一张表：引擎、版本、配置、运行时长、发现的属性违反、最小反例长度、corpus 位置。
10. 把其中一个最小反例改写成 Foundry 单元测试，确保修复前失败、修复后通过。

## 交付物

1. 可编译的 `ShareLedger`、`ShareLedgerFuzz` harness 及其属性函数。
2. 一份 `echidna.yaml` 和一份 `medusa.json` 配置（敏感路径用占位符）。
3. 两次属性运行的输出摘要与 corpus 变化说明。
4. 一份故意注入 bug 的反例记录及对应的回归单元测试。
5. 一页多引擎对比报告：它们各自发现了什么、没发现什么、下一步补什么。
