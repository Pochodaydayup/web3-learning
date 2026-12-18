# 第 2 章练习题参考答案：OpenZeppelin 阅读法

## 概念题

1. **因为它既真实又足够小，是标准边界的“教科书”。** 模块短、接口清晰、继承树和 Hook 结构统一，能让你在不被业务复杂度淹没的前提下练熟“状态、入口、事件、权限、Hook”这一整套模板。
2. **因为它们分别代表从最小权限到标准代币再到角色系统的最短台阶。** `Ownable` 只有一个状态和一个 modifier，适合练四格笔记；`ERC20` 是标准语义与 Hook 的典型；`AccessControl` 引入角色与管理员关系，复杂度递增且互相复用。
3. **因为标准约束的是语义，而状态和事件正是语义的载体。** 函数签名对上只能说明能编译，真正被钱包、索引器和 DEX 依赖的是 `_balances`、`_allowances`、`_totalSupply` 的变化规则，以及 `Transfer`、`Approval` 在转账、铸币、销毁时如何发出。
4. **指一套可复用的结构骨架：核心状态、外部入口、事件与错误、权限与 Hook。** 任何 OpenZeppelin 模块都可以先填这四格，区别只在扩展新增了哪些状态和风险面；例如 `Pausable` 只负责 `_paused` 与检查，权限留给上层组合。

## 分析题

1. **他卡在“接口使用层”，没有进入“状态与权限边界层”。**
   - 只会调用 `onlyOwner`，说不清 `_owner` 存在哪、由谁读写、何时变化；
   - 不清楚 `transferOwnership` 会先检查新 owner 非零并发事件，`renounceOwnership` 会把控制权永久放弃；
   - 不知道 `Ownable2Step` 需要接收方 `acceptOwnership`，也不清楚 `_checkOwner` 这个 Hook 的扩展点；
   - 根因是没画状态流和权限流，只记了函数名。
2. **因为 DeFi 协议大量建立在同一套标准边界之上。**
   - 代币、权限、暂停、升级、签名授权都沿用或组合 OpenZeppelin 模块；
   - 先熟悉标准层，后面看到 `ERC20Permit`、`AccessControl`、`SafeERC20` 等就能识别“模板 + 业务定制”；
   - 继承树、Hook、事件语义和存储布局已经有底，读协议时只需追问业务新增了什么状态和边界。
3. **会漏掉标准真正的语义契约和风险面。**
   - 忽略余额表与授权表是两张独立的表，`transferFrom` 会同时改两张表并调用 `_spendAllowance`；
   - 忽略 `_totalSupply` 守恒和 `_update` 这个核心 Hook，不知道 `mint`、`burn`、`transfer` 都经过它；
   - 忽略 `Transfer`、`Approval` 事件（含 `address(0)` 的铸币和销毁约定），导致集成与索引器判断错误；
   - 忽略无限授权、暂停检查加错层、Hook 漏调 `super` 等真实风险。

## 代码题

1. `Ownable` 结构笔记（v5）：

   ```text
   核心状态：_owner（当前所有者）；Ownable2Step 增加 _pendingOwner
   外部入口：owner()、transferOwnership(newOwner)、renounceOwnership()；2Step 增加 acceptOwnership()
   内部 Hook：_checkOwner()，默认比较 msg.sender == owner() 并抛 OwnableUnauthorizedAccount
   事件：OwnershipTransferred(previousOwner, newOwner)
   权限：onlyOwner → _checkOwner；无 owner 时所有受保护入口都不可调用
   边界：构造函数校验 initialOwner != address(0)；放弃所有权不可逆
   ```
2. `ERC20` 状态与事件笔记（v5）：

   ```solidity
   // 状态：mapping(address => uint256) _balances; 总量 _totalSupply;
   //       mapping(address => mapping(address => uint256)) _allowances;
   // 入口：transfer(to, value) → _transfer；approve(spender, value) 直接改授权并 emit Approval；
   //       transferFrom(from, to, value) → _spendAllowance + _transfer
   // 核心中枢：_update(from, to, value) 同时处理余额、总量、Transfer 事件
   // 事件：Transfer(from, to, value)（mint 的 from、burn 的 to 为 address(0)）、Approval(owner, spender, value)
   // Hook：_update internal virtual，覆盖 transfer / mint / burn 全部余额变化路径
   ```
3. 用四格模板分析 `Pausable`：

   | 维度 | 内容 |
   | --- | --- |
   | 核心状态 | `_paused`（bool），只表示当前是否暂停 |
   | 外部入口 | `paused()` 查询；`_pause()` / `_unpause()` 为 internal，由子合约暴露 |
   | 事件与错误 | `Paused(account)`、`Unpaused(account)`、`EnforcedPause`、`ExpectedPause` |
   | 权限与 Hook | 本身不决定谁能暂停；通过 `whenNotPaused` / `whenPaused` modifier 供上层组合并配合 `onlyOwner` 或角色使用 |

## 实践验收清单

- [ ] 选定了一个 OpenZeppelin 模块，并注明版本（如 v5.x）与是否 Upgradeable。
- [ ] 有一页结构图或结构说明，画出接口、实现、扩展与继承关系。
- [ ] 有一页状态和入口说明，列出核心状态变量及其读写者。
- [ ] 记录了关键事件、错误类型与权限边界，而不只是函数列表。
- [ ] 指出至少一个 Hook 及其覆盖的执行路径（含是否调用 `super`）。
- [ ] 有一页工程边界总结，说明最值得记住的风险点和修改时的注意事项。
- [ ] 能把一次 `transfer` 或 `transferFrom` 从入口经 Hook 追到状态变化与事件。
