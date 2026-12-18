# 第 3 章练习题参考答案

## 概念题

1. Fuzz 是抽样执行，证据是「试过的输入里没有反例」；形式化验证在模型与规格内检查所有合法输入或路径，给出证明或反例。它不等于无漏洞，因为规格可能漏项、模型可能简化外部调用、假设可能与现实不符，部署配置、经济激励、编译器和运营风险也不在证明范围内。
2. 符号执行沿程序分支前进时，会为每条路径收集「到达这里需要满足的条件」，即路径条件；约束求解把路径条件与「断言被否定」的条件合在一起，判断是否存在满足条件的输入。可满足就得到反例，不可满足则该路径安全。
3. 超时或 `unknown` 表示工具在预算内既没证明也没证伪，不能当成没有反例。应记录为未得出结论，分析是循环、哈希、外部调用还是约束规模导致，尝试拆分性质、缩小模型、增加预算，或明确列为残余风险。
4. Halmos 适合从 Foundry 测试出发，对单函数或短路径的输入边界、算术和舍入做符号检查，上手快、反馈直接；Certora 的参数化规则可以量化任意函数与 calldata，配合不变量检查跨函数、跨调用序列和协议级状态关系，建模成本更高。

## 分析题

1. 至少包括：规格只覆盖了算术而没覆盖权限、暂停、初始化和重入；模型可能简化了外部代币、预言机或 ETH 转账行为；循环或状态空间被截断，未覆盖完整路径；工具版本或编译配置与部署字节码不一致；部署参数、管理员密钥和升级权限属于证明范围外；经济攻击和真实市场条件下的行为未建模。
2. 更适合 Certora 的参数化规则与状态不变量，因为它需要覆盖任意调用者和任意调用序列。假设至少要建模：`owner` 的初始值与合法转移入口、任意 `msg.sender` 作为调用者、外部调用与回滚语义、是否允许 owner 主动转移权限。结果可能是证明通过、找到违规序列反例，或因状态空间／超时返回未知。
3. 三种思路：把循环上界写成业务上限并显式说明结论只在该上界内成立；把遍历改写成对单个元素的归纳不变量（例如总和等于幽灵累计值），避免显式循环；把数组操作抽成纯函数或缩减输入规模。前两者改变模型边界，必须在报告中写清假设，第三种可能简化真实路径。
4. 先确认反例中的调用者、参数和调用序列，判断是否是预期内的 owner 转移入口被规则误判；再检查规格是否遗漏了允许修改 owner 的合法方法或条件；再检查模型假设（例如外部调用、回滚、初始状态）是否让非法路径变得可达。若是真实越权路径，则修复代码并把反例写成回归测试。

## 代码题

1. Halmos 检查函数示例：

```solidity
function check_DepositIncreasesShares(uint256 amount) public {
    vm.assume(amount > 0 && amount <= 100 ether);
    vm.deal(address(this), amount);
    uint256 beforeShares = vault.shares(address(this));
    vault.deposit{value: amount}();
    assertEq(vault.shares(address(this)), beforeShares + amount);
}
```

2. CVL 规则示意（语法以 Certora 文档为准）：

```text
rule transferPreservesTotalSupply(address to, uint256 amount) {
    env e;
    uint256 supplyBefore = totalSupply();
    transfer(e, to, amount);
    assert totalSupply() == supplyBefore;
}
```

3. 参数化规则示意，要求调用前调用者不是 owner，调用后 owner 不变：

```text
rule nonOwnerCannotChangeOwner(method f) {
    env e;
    address ownerBefore = owner();
    require e.msg.sender != ownerBefore;
    calldataarg args;
    f(e, args);
    assert owner() == ownerBefore;
}
```

还需补充一条正向可达性规则：在合法条件下存在某条路径能成功把 owner 改成新地址（可用 `satisfy` 表达），避免规格把「owner 永远不可变」证明成了死代码。

## 实践验收清单

- [ ] 两条核心性质写清了自然语言描述、作用域和假设。
- [ ] Halmos 检查函数可运行，并记录了证明结果或超时原因。
- [ ] CVL 规格草稿包含规则或参数化规则，且注明了建模假设。
- [ ] Kontrol 测试或安装阻塞说明已记录，命令与版本清晰。
- [ ] 注入 bug 后至少一套工具给出具体反例或明确失败信号。
- [ ] 形式化验证报告表写清了结论类型、模型边界和残余风险。
- [ ] 至少一条反例已转成 Foundry 回归测试。
