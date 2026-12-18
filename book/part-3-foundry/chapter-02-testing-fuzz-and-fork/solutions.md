# 第 2 章练习题参考答案：Forge Test、Fuzz 与 Fork

## 概念题

1. **单元测试覆盖已知路径和回归，fuzz 覆盖输入空间与边界，fork 覆盖真实链状态和外部集成。** 三者分别应对「确定逻辑」「未知输入」「真实依赖」三类不确定性。
2. **fork 的价值在于使用真实字节码、余额、代理和配置，而不是工具看起来更高级。** 本地 mock 会把非标准 token、预言机价格和权限差异抹平。
3. **因为资金损失和越权通常出现在失败路径、边界值及多步组合，而不是理想输入。** 只测 happy path 只能证明顺利时能跑，不能证明系统守住了边界。
4. **当参数空间大、边界连续或组合多，手工枚举必然漏样例时，fuzz 更有价值。** 它把「几个例子」改写成「一条对合法输入恒成立的性质」，并自动缩小反例。

## 分析题

1. **只在本地 mock token 上测试，会把真实集成风险全部留到上线前。**
   - mock 往往返回标准 `bool`，测不出无返回值代币、返回 `false`、转账扣费和黑名单。
   - 没有真实池子、预言机、代理实现和权限配置，价格与流动性假设可能失真。
   - 未固定区块的真实状态无法复现，跨协议调用、授权和余额差异容易被低估。
   - 上线后第一次接触真实地址才知道接口不兼容，修复空间比开发期小得多。
2. **他的问题是把最慢、最依赖外部状态的验证放在开发循环最前面。**
   - fork 依赖 RPC 和固定区块，反馈慢且脆弱，每个小改动都跑会显著降低迭代速度。
   - 单步逻辑、算术和失败分支应先由单元测试与 fuzz 快速钉住，再验证集成。
   - fork 应集中在真实依赖、代理、非标准资产和发布前冒烟，而不是替代全部单测。
   - 合理顺序是「单测与 fuzz 常态跑，invariant 合并前跑，固定区块 fork 在集成点与发布前跑」。
3. **fuzz 的意义是把三个样例扩展为对输入区间的系统搜索。**
   - 先写清性质，例如「任意合法充值后余额恰好增加对应金额」。
   - 用 `bound` 收拢到业务合法范围，让工具生成大量边界与中段输入。
   - 一旦失败，Foundry 会缩小反例并保存；把反例固化成单测即可成为永久回归保护。
   - 性质写错时 fuzz 只会更快地验证错误结论，所以断言本身也要审查。

## 代码题

1. **同一功能分别写单元、fuzz，并保留 fork 集成用例。** 以 `Bank.deposit` 为例：
   ```solidity
   function test_DepositUpdatesBalance() public {
       vm.deal(alice, 1 ether);
       vm.prank(alice);
       bank.deposit{value: 1 ether}();
       assertEq(bank.balances(alice), 1 ether);
   }
   function testFuzz_DepositRecordsExactAmount(uint96 raw) public {
       uint256 amount = bound(uint256(raw), 1, 100 ether);
       vm.deal(alice, amount);
       vm.prank(alice);
       bank.deposit{value: amount}();
       assertEq(bank.balances(alice), amount);
   }
   ```
   fork 思路见本部分第 3 题：固定 RPC 与区块号，再用真实依赖地址做断言。
2. **用 fuzz 验证「存取后余额精确等于余数」的不变量。**
   ```solidity
   function testFuzz_WithdrawLeavesExactRemainder(
       uint96 rawDeposit,
       uint96 rawWithdraw
   ) public {
       uint256 deposit = bound(uint256(rawDeposit), 1, 100 ether);
       vm.deal(alice, deposit);
       vm.prank(alice);
       bank.deposit{value: deposit}();
       uint256 amount = bound(uint256(rawWithdraw), 0, deposit);
       vm.prank(alice);
       bank.withdraw(amount);
       assertEq(bank.balances(alice), deposit - amount);
   }
   ```
3. **在固定区块上 fork 主网 WETH 并断言真实状态。** 将 `WETH` 定义为主网地址常量，测试骨架为：
   ```solidity
   function setUp() public {
       vm.createSelectFork(
           vm.envString("MAINNET_RPC_URL"),
           vm.envUint("FORK_BLOCK")
       );
   }
   function testFork_WethDeposit() public {
       vm.deal(alice, 1 ether);
       vm.prank(alice);
       WETH.deposit{value: 1 ether}();
       assertEq(WETH.balanceOf(alice), 1 ether);
   }
   ```

## 实践验收清单

- [ ] 选定一个关键功能，列出它要验证的风险假设和对应测试层级。
- [ ] 至少包含 1 条正常单元测试、1 条失败路径测试、1 条 fuzz 测试。
- [ ] fuzz 使用明确性质与合法边界，失败反例已固化为普通回归测试。
- [ ] 涉及真实 token 或协议时，补有 1 条固定 RPC 与区块号的 fork 测试。
- [ ] 文档说明每条测试验证什么假设、没有覆盖什么风险。
- [ ] 在本地可稳定重复运行全部测试，结果不依赖运行当天链上状态。
- [ ] 一页复盘指出最容易遗漏的测试类型，以及下一轮补强计划。
