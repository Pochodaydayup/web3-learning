# 第 5 章 合约设计中的状态机思维 · 练习题参考答案

## 概念题

1. 很多合约事故是动作在错误阶段、由错误角色或重复执行造成的，语法和算术完全正确。状态机缺少阶段守卫、终态封闭和一次性标记时，非法路径会在正常编译下生效。
2. 先列出阶段、每条转换的守卫（谁、何时、金额、次数、终态），再把函数映射到转换表，就能发现越权和非法时序。权限检查因此从零散 `if` 变成可审查的生命周期规则。
3. 因为失败和非法路径决定系统能否回滚、终态后是否封闭、能否重复领取以及如何重试。不设计这些路径会留下跳过结算、结束后继续修改等漏洞，也让前端提示和负例测试无从下手。
4. 状态机本质是状态、转换、守卫和不变量清楚，表达形式可以是 `enum`、受约束的字段、时间条件或位图。关键不是写出某个类型，而是保证状态互斥、转换完整、非法路径可被拒绝。

## 分析题

1. “结束后仍可调用核心函数”属于终态封闭缺失或守卫不完整：
   - 修改函数可能只检查了管理员或参数，没有检查 `phase == Closed`；
   - 也可能依赖前端隐藏按钮或时间自动变，忽略了合约必须自己拒绝；
   - 修复方式是为所有核心入口补阶段守卫，显式定义终态，并为终态后的调用写负例测试。
2. 用多个布尔值拆散生命周期会带来：
   - 阅读问题：`isOpen`、`isClosed`、`isCancelled` 可能出现同时为真或全为假的非法组合，读者必须自行推导状态空间；
   - 测试问题：要组合测试所有布尔组合，容易漏测；修改一个标记时也难确认与其他标记一致；
   - 升级问题：字段含义分散，后续增加阶段容易产生隐式冲突，应用单一 `enum` 表达全局阶段。
3. 显式化状态后，测试可以直接按转换表生成：
   - 每个合法转换写一条成功路径，断言状态、事件和效果；
   - 每个非法转换写负例，例如终态后调用、重复领取、非管理员关闭；
   - 不变量如“每人只领一次”“成功态必须已达目标”也能对应到明确断言，覆盖更系统。

## 代码题

1. 思路：用转换表写清拍卖每个阶段的允许动作与守卫。
   | 当前阶段 | 动作 | 守卫条件 | 下一阶段 |
   |---|---|---|---|
   | `Open` | `bid()` | 截止时间前且出价更高 | `Open`（自环） |
   | `Open` | `close()` | 已到截止时间 | `Closed` |
   | `Closed` | `settle()` | 已到结算条件 | `Settled` 或 `Cancelled` |
   | `Settled` | `claim()` | 赢家且未领取 | `Settled`（自环） |
   | `Cancelled` | `refund()` | 出价人且未退款 | `Cancelled`（自环） |
   | 终态 | 任意核心写操作 | 一律拒绝 | 无转换 |
2. 思路：用枚举表达互斥阶段，用集中的阶段检查表达守卫，转换只允许按表发生。
   ```solidity
   enum Phase { Open, Closed, Settled, Cancelled }
   Phase public phase;
   uint256 public immutable deadline;
   error WrongPhase(Phase current, Phase expected);

   constructor(uint256 deadline_) { deadline = deadline_; }
   function _requirePhase(Phase expected) internal view {
       if (phase != expected) revert WrongPhase(phase, expected);
   }
   function close() external {
       _requirePhase(Phase.Open);
       require(block.timestamp >= deadline, "too early");
       phase = Phase.Closed;
   }
   function settle() external {
       _requirePhase(Phase.Closed);
       phase = address(this).balance > 0 ? Phase.Settled : Phase.Cancelled;
   }
   ```
3. 开放题可按以下方式找出风险并改进：
   - 高风险位置通常是 `claim()`、`refund()` 和 `finalize()`：容易漏掉 `phase`、重复领取标记或时间条件；
   - 改进是在函数入口先检查阶段，再用 `mapping(address => bool) claimed` 记录一次性状态，并在外部转账前更新；
   - 升级时保持已有 `enum` 数值含义不变，新阶段只追加在末尾并设计迁移，避免旧 storage 状态被重排解释。

## 实践验收清单

- [ ] 状态转移图列出了全部关键阶段，并覆盖结束、失败、取消或退款等异常路径。
- [ ] 生命周期分析笔记标出了每个阶段允许与禁止的动作，以及不可逆的转换。
- [ ] 每个外部写函数都能对应到转换表中的一行，没有无处安放的核心入口。
- [ ] 明确区分了全局阶段与每个用户的局部一次性状态。
- [ ] 至少为两个非法转换设计了负例测试，例如终态后再调用、同一地址重复领取。
- [ ] 说明了时间条件不会自动触发状态变化，需要显式交易推进或视图判断。
- [ ] 重构方案说明了如何用显式状态和不变量替代分散布尔值，并考虑升级兼容。
