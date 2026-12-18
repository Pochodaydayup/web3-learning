# 第 7 章 ETH 流转、`receive` 与 `fallback` · 练习题参考答案

## 概念题

1. 因为 ETH 进入可能命中 `payable` 业务函数、空 calldata 的 `receive`、无匹配选择器的 `fallback`，也可能通过协议强制入账绕过合约入口。不同路径的 `msg.sender`、`msg.value`、记账和失败行为并不相同。
2. `receive` 适合无参数、无返回值的纯 ETH 转账入口，明确按统一规则入账或拒绝；`fallback` 适合未知选择器、代理转发或泛化兜底，可处理 calldata。不打算支持未知调用时，fallback 应明确 revert。
3. 因为发送 ETH 是一次外部调用，会把控制权交给对方。接收方可能是合约，可以 revert、消耗大量 gas、回调重入，甚至在状态尚未更新时重复提现，所以风险不只在余额是否足够。
4. 因为如果在更新内部状态前把 ETH 发出去，接收方回调会看到旧余额或旧阶段并重复执行。先检查、再更新状态、最后外部交互，才能让失败回滚安全并关闭重入窗口。

## 分析题

1. 任意地址直接转 ETH 都成功但系统不记账，风险包括：
   - 实际余额 `address(this).balance` 增加，内部负债和用户余额却不变，资金没有归属，可能永久锁死；
   - 若校验写成 `address(this).balance == totalDeposited`，强制入账会让提现或结算永久失败；
   - 应以内部账本决定用户权益，检查实际余额是否覆盖负债，而非要求二者恒等；不想被动收款就移除 payable receive 并能安全处理强制入账。
2. 先发 ETH 再更新内部余额是典型重入顺序错误：
   - 接收合约可在 `receive` 中再次调用 `withdraw`，此时余额尚未扣减，检查仍会通过并反复提款；
   - 即使不重入，其他读取函数也可能在回调中看到未完成状态；
   - 应使用 Checks-Effects-Interactions：先检查份额、先扣账或置一次性标记、再 `call` 发送，并检查返回值，必要时加 `nonReentrant`。
3. Marketplace 同时有显式购买和模糊兜底收款，会带来：
   - 入口语义务重叠：审计者和调用方难以判断哪条路径允许收钱、对应哪个订单、如何记账与退款；
   - payable fallback 可能默默接收误转 ETH 和未知 calldata，留下无归属资金或意外改变余额；
   - 应只保留语义明确的显式 payable 业务入口，receive 仅按固定规则处理或 revert，fallback 明确拒绝或只做代理。

## 代码题

1. 思路：按入口、记账和出口三层画出 Vault 的资金流。
   ```text
   入口：deposit() payable → 检查 msg.value → balances[msg.sender] += msg.value → Deposited
         receive() → 仅明确规则入账，否则 revert；fallback() → 拒绝未知调用
   记账：内部负债 balances / totalDeposited；address(this).balance 表示实际持有
   出口：withdraw(amount) → 检查份额 → 先扣余额/标记 → call{value: amount}("")
         → 检查 ok 与失败数据 → emit Withdrawn；失败则整笔回滚
   ```
2. 开放题审查示例与修复：
   - 问题一：写了 payable `receive` 却不记账，导致被动转入 ETH 无归属；改为 receive 中 revert，或按统一规则记账并限制来源。
   - 问题二：先 `call` 发钱再扣余额，存在重入窗口；改为先检查并扣账，后再发送。
   ```solidity
   function withdraw(uint256 amount) external nonReentrant {
       uint256 available = balanceOf[msg.sender];
       require(available >= amount, "insufficient");
       balanceOf[msg.sender] = available - amount;
       (bool ok, bytes memory err) = payable(msg.sender).call{value: amount}("");
       if (!ok) {
           assembly { revert(add(err, 32), mload(err)) }
       }
   }
   ```
   `nonReentrant` 可由 OpenZeppelin `ReentrancyGuard` 或自定义锁提供；CEI 状态顺序仍是第一道防线。
3. 思路：收款合约设计说明可包含以下决策。
   - 是否允许被动收款：若每笔钱必须对应订单或用户，则只开放 `deposit(memo)` 等显式函数，`receive` 直接 revert，`fallback` 不设为 payable 或明确 revert。
   - 如何记账：每笔成功入账写内部余额并发出事件；对无法阻止的强制入账，只作为合约盈余，不自动记给任何用户。
   - 不变量与测试：要求 `address(this).balance >= totalLiabilities`，测试未知 calldata、空 calldata 转账和回调重入，确认不会改变用户账本。

## 实践验收清单

- [ ] 资金流图标出了所有入口、内部记账位置、权限、外部调用点和出口。
- [ ] 入口与出口清单逐一说明是否为显式函数、是否 `payable`、可能如何被误用。
- [ ] 明确区分了 `receive` 与 `fallback` 的分发场景及拒绝策略。
- [ ] 提现流程按检查、更新状态、外部交互的顺序描述，并说明如何检查 `call` 返回值。
- [ ] 说明了实际余额与内部负债的区别，以及强制入账不会改变用户余额。
- [ ] 至少给出一个把 push 改为 pull 或收紧入口边界的重构建议。
- [ ] 测试计划覆盖非预期直接转账、接收方回调重入和发送失败回滚。
