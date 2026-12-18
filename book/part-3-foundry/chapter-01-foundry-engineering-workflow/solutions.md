# 第 1 章练习题参考答案：Foundry 工程工作流

## 概念题

1. **Foundry 是验证系统，因为它把假设变成可重复执行的证据。** 编译、测试、trace、fuzz、fork 和脚本共同组成「写—验—改」的反馈闭环，而不只是零散命令。
2. **`src/` 放要部署的系统本体，`test/` 放验证系统本体的测试合约，`script/` 放部署、初始化与部署后检查。** 三者平级进入仓库，才能让验证和交付成为工程的一部分。
3. **「写完再测」会让反馈周期过长，发现设计问题时已难以修改。** 合约不可随意热修，越早用测试固定假设，越能避免把架构错误带到上线阶段。
4. **trace 能显示真实调用路径、最深 revert 帧、状态变化和 gas 消耗。** 最终报错往往只是包装后的症状，只有执行轨迹能说明「实际走了哪条路」。

## 分析题

1. **只在前端点按钮上线，本质是把核心验证交给手工抽查。**
   - 覆盖不全：正常点击很难触达权限错误、余额边界、重入和多步组合。
   - 不可重复：每次输入、账户和链上状态不同，失败难以复现，也没有回归保护。
   - 不可追溯：没有测试断言、trace 和部署脚本，无法解释状态变化和上线参数。
   - 后果不可逆：主网部署后地址和状态永久存在，资金损失与错误代码无法靠刷新撤回。
2. **部署脚本是项目资产，因为它编码了上线所需的顺序、参数、权限和校验。**
   - 它可被 review、版本控制和重放，减少对个人记忆与聊天记录的依赖。
   - 它可在本地、测试网和主网复用，差异落在显式配置而不是临时改命令。
   - 它把模拟、广播、部署后断言和地址记录串起来，支持排障、审计与交接。
3. **只写单测、不写脚本、不看 trace，交付阶段会同时失去可重复性和可诊断性。**
   - 部署与初始化靠手工拼命令，容易出现错链、错参数、错 owner 和漏记录。
   - 外部依赖与真实链状态没有被 fork 验证，本地 mock 全绿也可能上链失败。
   - 出现失败时只知道断言红了，难以定位深层调用和环境前置条件。
   - 每次交付都依赖作者本人，团队协作、审计和事故复盘成本都会上升。

## 代码题

1. **初始化项目并建立最小合约。** 运行 `forge init counter-lab` 后，在 `src/Counter.sol` 中写入：
   ```solidity
   // SPDX-License-Identifier: MIT
   pragma solidity ^0.8.24;

   contract Counter {
       uint256 public count;
       error InvalidCount();

       function increment() external { count += 1; }
       function setCount(uint256 next) external {
           if (next == 0) revert InvalidCount();
           count = next;
       }
   }
   ```
2. **用三类测试覆盖初始值、正常递增和失败路径。** `test/Counter.t.sol` 可写为：
   ```solidity
   import { Test } from "forge-std/Test.sol";
   import { Counter } from "../src/Counter.sol";

   contract CounterTest is Test {
       Counter counter;
       function setUp() public { counter = new Counter(); }
       function test_InitialValue() public view { assertEq(counter.count(), 0); }
       function test_Increment() public { counter.increment(); assertEq(counter.count(), 1); }
       function test_RevertWhen_SetZero() public {
           vm.expectRevert(Counter.InvalidCount.selector);
           counter.setCount(0);
           assertEq(counter.count(), 0);
       }
   }
   ```
3. **部署脚本读取链上状态并打印地址。** `script/Counter.s.sol` 示例：
   ```solidity
   import { Script } from "forge-std/Script.sol";
   import { console2 } from "forge-std/console2.sol";
   import { Counter } from "../src/Counter.sol";

   contract CounterScript is Script {
       function run() external returns (Counter counter) {
           vm.startBroadcast();
           counter = new Counter();
           vm.stopBroadcast();
           require(counter.count() == 0, "bad init");
           console2.log("Counter", address(counter));
       }
   }
   ```
   先运行 `anvil`，再模拟并广播：`forge script script/Counter.s.sol:CounterScript --rpc-url http://127.0.0.1:8545 --broadcast`，最后用 `cast call <地址> "count()(uint256)" --rpc-url http://127.0.0.1:8545` 复核初始状态。

## 实践验收清单

- [ ] 项目可运行 `forge build`，且 `src/`、`test/`、`script/` 目录职责清楚。
- [ ] 合约至少包含 1 个状态变量、2 个外部函数和 1 个事件或自定义错误。
- [ ] 测试覆盖初始值、正常路径、回滚路径和关键状态变化，`forge test` 全绿。
- [ ] 至少修正过一次断言不合理或设计不清的问题，并保留修复前后记录。
- [ ] 部署脚本在本地 `anvil` 上完成模拟与广播，输出合约地址。
- [ ] 部署后通过脚本或 `cast` 读取状态，确认初始化逻辑正确。
- [ ] 复盘写明最先写错的层次、测试或 trace 如何定位，以及缺失闭环时的风险。
