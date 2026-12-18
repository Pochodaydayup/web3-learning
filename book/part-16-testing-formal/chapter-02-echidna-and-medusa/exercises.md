# 第 2 章练习题

## 概念题

1. 属性模式和断言模式各自适合表达什么性质？为什么输入校验应该用 `require` 而不是 `assert`？
2. 一条调用序列的 `seqLen` 太短或太长分别会带来什么问题？
3. Corpus 为什么能提高长跑效率？又为什么不能把 corpus 里的旧序列当成永久保证？
4. Echidna 和 Medusa 与 Foundry invariant 相比，各自更适合放在工程流程的哪个位置？

## 分析题

1. 某团队在 Echidna 的 `property` 模式下写了一条全真属性 `return balance[msg.sender] >= 0;`，跑了很久没有失败。请指出问题，并改写为至少两条有意义的属性。
2. 一个合约的 `withdraw` 在余额不足时会 revert。团队把「余额永远不为负」写成 `require(balance >= amount)` 的断言，结果 fuzzer 没有报错。请解释为什么，并说明正确的写法。
3. 你用 Foundry 已经写了一组不变量，现在要接入 Medusa。请给出一种不需要复制粘贴业务逻辑的共享 harness 设计方案，并说明如何避免两套属性漂移。
4. 某次夜间 Echidna 运行报告了一个 18 步的反例，但团队修复后只跑了本地 `forge test`。请说明遗漏了什么，以及正确的回归沉淀流程。

## 代码题

1. 写一个 `ShareLedgerFuzz` harness 的 `deposit`、`withdraw` 和两个金额/地址相关的合法动作，使用 `bound` 约束参数，并维护 `ghostDeposited` 与 `ghostWithdrawn`。
2. 为上面的 harness 写两条 Echidna 属性和两条 Medusa 属性：一条检查会计守恒，一条检查权限或状态约束（可自行补充一个 `pause` 或 `owner` 字段）。
3. 写一段 Echidna YAML 配置，设置属性模式、序列长度、测试上限、corpus 目录和覆盖开关；再说明接入 CI 夜间任务时你会固定哪些东西。
