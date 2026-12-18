# 第 1 章 Solidity 与状态基础 · 练习题参考答案

## 概念题

1. `storage` 是链上持久存储，跨交易保留、可读写但写入很贵；`memory` 是当前调用内的临时区，可读写、调用结束即消失；`calldata` 是外部调用传入的只读输入区，不可修改。Cancun 之后还有交易级 `transient` 存储，但它只在一笔交易内存在，不替代三者。
2. `mapping` 通过 key 直接计算存储槽，点查高效且无需遍历，适合余额和权限查询；但它不保存 key 列表和插入顺序，没有 `.length`，因此无法列出所有账户，完整列表需额外数组、索引或链下事件。
3. `public` 状态变量会自动生成同名只读 getter 并进入 ABI，成为合约对外可读接口的一部分。外部工具和其他合约会依赖其函数签名与返回值，改变类型或删除它就属于接口破坏性变更。
4. 因为 event 只写入 receipt 的 logs，合约代码无法读回，也不进入状态树。余额、权限和状态机等必须写入 storage，才能被后续逻辑检查和其他合约读取；event 只负责链下通知与历史记录。

## 分析题

1. 最小 Bank 合约的状态选择：
   - 必须进 storage：每个地址的余额映射、需要长期统计的总存款，以及若存在权限控制则包括 `owner` 和必要状态标记；
   - 不必进 storage：函数内的临时计算值、仅用于前端展示的备注或说明，以及能从余额推导且链上不常读取的汇总；
   - 判断标准是“未来有没有合约逻辑要读它”，有则进 storage，只给链下看则交给 event。
2. 同时保存余额列表又用事件重复记录，有利也有弊：
   - 利：storage 支持链上校验和最终对账，事件提供低成本的实时通知、历史流水和索引来源；
   - 弊：双写增加 gas 与代码复杂度，事件漏发、顺序错误或升级改签名时会造成状态与外部视图不一致；
   - 应保留最小充分的主状态，事件只补充变化上下文，并在文档与测试中明确“状态为准、事件为派生线索”。
3. 若函数参数只读且函数是 `external`，改成 `calldata` 通常更合适：
   - 这样不需要把整个数组、字符串或结构体从 calldata 复制到 memory，可省 gas；
   - 语义会从“函数内可修改的副本”变成“只读输入”，函数内部不能再改这些参数；
   - 若未来需要内部调用或修改副本，应保留 `memory` 版本，或让外部入口转发到接受 `memory` 的内部函数。

## 代码题

1. 思路：用 `Todo[]` 保存每个用户的待办列表，`Todo` 结构只存必要字段，并让外部入口读取 `calldata`。
   ```solidity
   pragma solidity ^0.8.24;

   contract TodoList {
       struct Todo { string text; bool done; }
       mapping(address => Todo[]) private todos;

       function createTodo(string calldata text) external {
           Todo storage todo = todos[msg.sender].push();
           todo.text = text;
       }
       function toggleTodo(uint256 id) external {
           Todo storage todo = todos[msg.sender][id];
           todo.done = !todo.done;
       }
       function getTodos(address owner) external view returns (Todo[] memory) {
           return todos[owner];
       }
   }
   ```
2. 思路：补上待办创建通知，`owner` 与 `id` 用 indexed 服务按用户查询，`text` 放 data 供解码。
   ```solidity
   event TodoCreated(address indexed owner, uint256 indexed id, string text);
   emit TodoCreated(msg.sender, todos[msg.sender].length - 1, text);
   ```
   它不能替代 `todos` 主状态，因为下一个函数要读取、切换或返回待办时只能读 storage，无法查历史事件；事件只是通知，漏发或索引延迟不会改变链上事实。
3. 思路：用最小权限合约保留 owner 概念，并用 custom error 表达权限和余额失败。
   ```solidity
   pragma solidity ^0.8.24;

   contract OwnableBank {
       address public immutable owner;
       mapping(address => uint256) public balances;
       error NotOwner();
       error InsufficientBalance(uint256 available, uint256 required);
       constructor() { owner = msg.sender; }

       function deposit() external payable { balances[msg.sender] += msg.value; }
       function withdraw(uint256 amount) external {
           uint256 available = balances[msg.sender];
           if (available < amount) revert InsufficientBalance(available, amount);
           balances[msg.sender] = available - amount;
           (bool ok,) = payable(msg.sender).call{value: amount}("");
           require(ok, "ETH transfer failed");
       }
       function sweep(address payable to) external {
           if (msg.sender != owner) revert NotOwner();
           (bool ok,) = to.call{value: address(this).balance}("");
           require(ok, "ETH transfer failed");
       }
   }
   ```

## 实践验收清单

- [ ] 状态设计说明列出了核心状态、必须持久化的字段和仅作展示辅助的信息。
- [ ] 合约可编译，至少实现存款与取款或创建与切换两类核心操作。
- [ ] 合约包含必要事件和基础错误处理，权限入口有明确检查。
- [ ] 测试覆盖正常路径、权限失败、余额不足或状态非法时的回滚。
- [ ] 逐一判断了哪些参数可用 `calldata`，哪些结构适合用 `memory` 临时处理。
- [ ] 复盘解释了 `storage`、`memory`、`calldata` 的选择依据，并指出可避免的冗余状态写入。
- [ ] 能说明如果重写一次，哪些状态结构或函数边界会调整及原因。
