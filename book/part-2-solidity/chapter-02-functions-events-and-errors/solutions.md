# 第 2 章 Function、Event、Error 与边界设计 · 练习题参考答案

## 概念题

1. `external` 只能从合约外部调用，不能直接内部调用，是明确的 ABI 入口，引用类型参数可直接从 calldata 读取；`public` 既可从外部调用也可在合约及继承合约内部调用，引用类型参数按 memory 处理。对外能力应默认从最窄可见性开始。
2. event 是执行成功时写入回执的链下通知与可观察性接口，方便前端、索引器和历史分析；主状态是 storage 中的当前事实，供合约后续校验。合约不能读取历史事件，所以二者不能互换。
3. custom error 由 4 字节选择器和可选 ABI 参数组成，比字符串更省字节和 gas；测试可以精确断言错误选择器，前端也能解码结构化参数并分支处理，不依赖文本匹配。
4. 当规则是稳定、重复、可命名的横切边界，如 `onlyOwner`、`whenNotPaused` 或非重入时值得用 modifier。若其中包含状态修改、外部调用或复杂嵌套流程，会隐藏执行顺序和失败点，应改为显式检查或内部函数。

## 分析题

1. 所有函数都写成 `public` 的风险：
   - 内部辅助或结算函数也可能进入 ABI，变成任何人都能直接调用的入口，绕过前置检查；
   - 外部调用与内部调用的上下文混在一起，引用类型参数还会多一次 memory 拷贝；
   - 审计面变大、接口文档更难维护；应默认 `internal`/`private`，只在确有外部需求时暴露 `external`。
2. 完全依赖事件更新 UI 的局限：
   - 事件可能漏发、升级后改签名、被索引器延迟处理，或在重组中消失；
   - 页面断线会漏事件，重复订阅又会多加或重复展示，关键余额与仓位会长期漂移；
   - 只按 topic 过滤还可能被其他合约发出的同名事件误导，必须结合合约地址、receipt 和状态回读。
3. 全部使用 `"error"` 字符串的影响：
   - 用户无法判断是余额不足、权限失败还是合约暂停，只能看到同一条提示；
   - 测试无法精确断言失败类型，容易出现过宽断言或漏测新分支；
   - 前端无法给出下一步动作，维护时字符串语义也容易漂移，应定义结构化错误词汇表和参数。

## 代码题

1. 思路：为 Bank 定义两个事件与至少两个 custom error，并在成功路径和失败路径中正确使用。
   ```solidity
   pragma solidity ^0.8.24;
   contract Bank {
       mapping(address => uint256) public balances;
       error ZeroAmount(); error InsufficientBalance(uint256 available, uint256 required);
       event Deposited(address indexed user, uint256 amount);
       event Withdrawn(address indexed user, uint256 amount);
       function deposit() external payable {
           if (msg.value == 0) revert ZeroAmount();
           balances[msg.sender] += msg.value;
           emit Deposited(msg.sender, msg.value);
       }
       function withdraw(uint256 amount) external {
           uint256 available = balances[msg.sender];
           if (available < amount) revert InsufficientBalance(available, amount);
           balances[msg.sender] = available - amount;
           (bool ok,) = payable(msg.sender).call{value: amount}("");
           require(ok, "ETH transfer failed");
           emit Withdrawn(msg.sender, amount);
       }
   }
   ```
2. 思路：把重复的权限判断抽成 `onlyOwner`，让多个管理入口共享同一检查，而不是各写一遍 `if`。
   ```solidity
   address public immutable owner;
   uint256 public feeBps;
   error NotOwner();
   modifier onlyOwner() {
       if (msg.sender != owner) revert NotOwner();
       _;
   }
   function setFee(uint256 bps) external onlyOwner { feeBps = bps; }
   function sweep(address payable to) external onlyOwner {
       (bool ok,) = to.call{value: address(this).balance}("");
       require(ok, "ETH transfer failed");
   }
   ```
3. 思路：用 Foundry 的 `vm.expectRevert` 精确断言错误选择器与参数。
   ```solidity
   import {Test} from "forge-std/Test.sol";
   import {Bank} from "../src/Bank.sol";
   contract BankTest is Test {
       Bank bank;
       function setUp() public { bank = new Bank(); vm.deal(address(this), 10 ether); }
       function test_RevertWithStructuredError() public {
           bank.deposit{value: 1 ether}();
           vm.expectRevert(
               abi.encodeWithSelector(Bank.InsufficientBalance.selector, 1 ether, 2 ether)
           );
           bank.withdraw(2 ether);
       }
   }
   ```

## 实践验收清单

- [ ] 接口清单逐项列出了外部函数、可见性、用途以及是否真正需要对外暴露。
- [ ] 重构后的合约至少包含两个关键事件，字段与 `indexed` 选择能支撑查询。
- [ ] 至少两个字符串错误已替换为带参数的 custom error。
- [ ] 重复的权限或前置条件已抽成命名清晰的 modifier，且 modifier 不承担核心业务流程。
- [ ] 新增测试覆盖正常路径、权限失败和业务前置条件失败。
- [ ] 测试能精确断言 custom error 类型，而不是只断言“发生了 revert”。
- [ ] 复盘说明了哪些边界最值得前置定义，以及为什么事件不能替代主状态。
