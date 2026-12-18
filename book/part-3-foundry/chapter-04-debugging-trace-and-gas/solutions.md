# 第 4 章练习题参考答案：调试、Trace 与 Gas 报告

## 概念题

1. **最小失败样本能把假设空间和输出噪声压到最低。** 只保留触发问题所需的调用、状态和输入，才能稳定复现并看清真正失败的帧。
2. **trace 核心回答入口是什么、沿哪条调用链走到最深失败帧、失败前最后成功动作是什么、错误如何向上传播。** 同时还能看到上下文切换和 gas 消耗，而不只是最终 revert 文本。
3. **gas report 应尽早作为回归基线使用，而不是最后才优化。** 它能及时发现重构、循环或多余存储写入带来的成本变化，避免把设计问题拖到上线前。
4. **调试是提出一个可证伪的最小假设，只改一处并重跑验证。** 盲改多处即使碰巧变绿，也不知道根因是什么，之后仍可能复发。

## 分析题

1. **多合约调用链回滚时，应按「缩小—读树—分类—验证」定位，而不是只看最外层报错。**
   - 先用 `--match-test` 只跑失败用例并加 `-vvvv`，去掉无关 setup 和日志。
   - 从缩进找最深 revert 帧，记录入口、每层 `CALL`、`DELEGATECALL`、`STATICCALL` 与最后成功状态变化。
   - 判断错误是原样冒泡、被包装成新错误、被上层 catch，还是前置 caller、余额或时间不满足。
   - 提出一句最小假设，只改一处重跑；确认根因后补精确的 `expectRevert` 或回归测试。
2. **重构后测试仍绿但 gas 上升，先确认差异位置、幅度和用户影响，再决定是否处理。**
   - 用 `forge test --gas-report` 比较函数 min、avg、max 和部署成本，用 `forge snapshot --diff` 对照基线。
   - 查看热路径是否新增存储写入、外部调用、数组拷贝、循环或字节码体积。
   - 若只涨极小数值且不改变复杂度，可能不值得用可读性换优化；若热路径从数万涨到更高量级，应修复。
   - 结论写入基线说明，并规定超过阈值需要解释，而不是把 gas 报告当盲目优化令。
3. **只会加日志难以持续，因为日志依赖猜位置，无法展示未知调用路径。**
   - 合约里的 `console.log` 是 Foundry 测试辅助，不能用于真实交易排障，且 revert 后中间日志不代表最终状态。
   - 深层调用、包装错误和上下文切换不会因为多加几句日志自动显现。
   - 日志噪声大、改代码后要反复清理，还可能影响测试执行和 gas 观察。
   - trace、精确 revert data 和必要时 debugger 才是可重复的定位手段。

## 代码题

1. **把失败测试缩到唯一入口和最小前置条件。** 例如只保留：
   ```solidity
   function test_MinimalWithdrawRevert() public {
       vm.prank(alice);
       vm.expectRevert(Vault.InsufficientBalance.selector);
       vault.withdraw(1 ether);
   }
   ```
   运行 `forge test --match-test test_MinimalWithdrawRevert -vvvv`。若仍失败，再逐项删除无关断言、部署和交互，直到输入与调用链最短且能稳定复现。
2. **用完整 trace 记录调用层级与最深回滚点。**
   ```text
   [FAIL] test_WithdrawAfterExternalCall()
     ├─ Vault::withdraw(1 ether)
     │  ├─ Token::transfer(alice, 1 ether)
     │  │  └─ ← [Revert] ERC20InsufficientBalance(vault, 0, 1 ether)
     │  └─ ← [Revert] TransferFailed()
     └─ ← [Revert] TransferFailed()
   ```
   记录时写明：入口是 `Vault.withdraw`，中间调用是 `Token.transfer`，最深失败帧是余额不足，`TransferFailed` 只是上层包装后的症状。
3. **比较「直接读 `calldata`」与「先拷到 `memory`」两种实现。**
   ```solidity
   function sumCalldata(uint256[] calldata xs) external pure returns (uint256 s) {
       for (uint256 i; i < xs.length; ++i) s += xs[i];
   }
   function sumMemory(uint256[] memory xs) external pure returns (uint256 s) {
       for (uint256 i; i < xs.length; ++i) s += xs[i];
   }
   ```
   为两者各写测试并运行 `forge test --gas-report`。预期 `sumMemory` 因整段数组从 `calldata` 复制进 `memory` 且产生内存扩展而更贵，数组越大差异越明显；这说明成本来自数据区域选择，而不是循环本身。

## 实践验收清单

- [ ] 已选一个失败测试，并缩成最短、可稳定复现的样本。
- [ ] 使用高 verbose 模式取得 trace，记录入口、关键中间调用与最深回滚点。
- [ ] 写出失败分类：断言、caller、权限、前置状态、外部调用或算术边界。
- [ ] 调试记录包含第一个修复假设、实际只改的最小位置及重跑结果。
- [ ] 修复后原失败测试变绿，并新增或保留精确的回归断言。
- [ ] 已检查修复后的 gas report 或 snapshot，解释是否出现显著成本变化。
- [ ] 交付简化调用链图，以及「遇到类似问题先看哪里」的复盘总结。
