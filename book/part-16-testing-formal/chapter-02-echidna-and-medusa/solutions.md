# 第 2 章练习题参考答案

## 概念题

1. 属性模式适合表达系统级、只读的状态关系，例如会计守恒与偿付能力；断言模式适合在动作内部检查某一步执行后的局部条件，失败位置更精确。输入校验表示调用者违反了前置条件，应使用 `require` 回滚；`assert` 表示「不成立就是 bug」，在断言模式下会被工具当成反例。
2. `seqLen` 太短，工具无法到达需要多步组合才能出现的状态，深层漏洞很难被发现；`seqLen` 太长，状态空间和单条序列成本迅速上升，失败序列也难以缩小和阅读。应按协议状态深度和覆盖反馈调整。
3. Corpus 保存了已经触达新覆盖的序列，下一次运行可以从这些状态继续变异，而不是每次从零随机游走。但旧语料可能依赖旧代码、旧配置或旧工具版本，代码重构或升级后需要清理、重跑和校验，不能把语料存在当成永久保证。
4. Foundry invariant 适合本地开发和 PR 门禁，反馈快、和单测同一命令；Echidna 适合审计前的长时间覆盖引导探索和 corpus 累积；Medusa 适合需要并行 worker、JSON 配置、面向 Foundry 项目的夜间长跑。发布前可以两者都跑一轮做交叉验证。

## 分析题

1. 无符号整数的 `balance[msg.sender] >= 0` 恒真，不能被任何合理 bug 推翻。应改成与状态关系有关的属性，例如：`totalShares == ghostDeposited - ghostWithdrawn`；`totalShares` 不小于任意单用户余额；暂停期间调用 `deposit` 后总份额不变；非 owner 修改参数后参数保持不变。
2. 团队把输入校验写成了 `require`，Echidna 在属性模式下通常把 `require` 导致的普通 revert 视为无效交易并忽略；同时属性函数也没有断言状态关系。正确做法是把余额合法性写成属性函数或断言模式下的 `assert`，并把「调用者余额不足」继续保留为 `require` 作为前置条件。
3. 写一个不依赖测试框架的共享 harness 合约，包含公开动作、幽灵变量和内部 `_checkInvariants()`；Foundry 测试合约只做 `setUp`、`targetContract` 和 `invariant_*` 薄包装，Echidna／Medusa 在同一 harness 上提供 `echidna_*` 与 `property_*` 薄包装。动作和性质只维护一份，CI 运行同一提交即可避免漂移。
4. 遗漏了把外部 fuzzer 发现的反例沉淀成仓库内可重复运行的回归证据。正确流程是：保存最小反例和运行配置，把反例改写成确定的 Foundry 单元测试或回归序列；修复后重新跑本地测试、Foundry invariant 以及 Echidna／Medusa；在 bug 记录中关联配置、工具版本和提交哈希。

## 代码题

1. 核心片段如下；`transfer` 只需校验 `to` 非零且不是自己，用 `bound` 限制金额不超过余额，再同步扣减和增加双方余额，不改变 `totalShares`：

```solidity
function deposit(uint256 rawAmount) external {
    uint256 amount = bound(rawAmount, 1, 1000 ether);
    balanceOf[msg.sender] += amount;
    totalShares += amount;
    ghostDeposited += amount;
}

function withdraw(uint256 rawAmount) external {
    uint256 owned = balanceOf[msg.sender];
    if (owned == 0) return;
    uint256 amount = bound(rawAmount, 1, owned);
    balanceOf[msg.sender] -= amount;
    totalShares -= amount;
    ghostWithdrawn += amount;
}
```

2. 两条守恒／状态约束属性（若补充 `pause` 或 `owner`，可把第二条替换为对应权限或暂停属性）：

```solidity
function echidna_accounting() public view returns (bool) { return totalShares == ghostDeposited - ghostWithdrawn; }
function echidna_noOverWithdraw() public view returns (bool) { return ghostDeposited >= ghostWithdrawn; }
function property_accounting() public view returns (bool) { return totalShares == ghostDeposited - ghostWithdrawn; }
function property_noOverWithdraw() public view returns (bool) { return ghostDeposited >= ghostWithdrawn; }
```

3. 最小 Echidna 配置：

```yaml
testMode: property
seqLen: 100
testLimit: 50000
corpusDir: "corpus"
coverage: true
shrinkLimit: 5000
```

接入 CI 夜间任务时应固定工具版本、Solidity 版本、依赖锁文件、配置文件和可复现的随机种子（若工具支持），缓存 corpus 并保存运行日志，把 `testLimit`、超时和失败退出码写进流水线。

## 实践验收清单

- [ ] `ShareLedgerFuzz` 能编译，动作不依赖测试框架专属入口。
- [ ] 至少实现会计守恒、权限与暂停状态三类属性，注入 bug 时能失败。
- [ ] Echidna 在属性模式和断言模式下都能运行，并输出反例或记录阻塞。
- [ ] Medusa 能完成一次运行，配置、目标和运行时间被记录。
- [ ] corpus 在两次运行之间被复用，报告说明了覆盖变化。
- [ ] 最小反例已改写成确定的回归单元测试。
- [ ] 对比报告写清版本、配置、结果与下一步补的证据。
