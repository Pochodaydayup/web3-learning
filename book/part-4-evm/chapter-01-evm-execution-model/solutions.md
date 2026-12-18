# 第 1 章练习题参考答案：EVM 执行模型

## 概念题

1. **Stack 是当前运算的 256 位后进先出工作台，Memory 是本次调用可读写的线性临时区，Storage 是跨交易持久化的 32 字节槽表，Calldata 是外部调用传入的只读输入。** 四者的生命周期和可写性不同，决定了 Solidity 数据位置选择的成本与语义。
2. **Storage 写入需要全网节点长期保存并维护状态，而且 `SSTORE` 单价远高于内存和栈操作。** 更重要的是它会变成永久状态和升级契约，所以应优先判断「是否真的需要存」。
3. **外部函数参数天然来自 `calldata`，只读场景使用 `calldata` 可避免整块复制到 `memory` 和额外内存扩展。** 只有需要修改参数或构造临时对象时，才值得先拷到 `memory`。
4. **调用上下文决定当前执行的是谁的代码、读写谁的 storage、`msg.sender` 与 `msg.value` 是谁。** 上下文切换同时意味着控制权交给外部，因而直接影响重入、代理、权限和 trace 定位。

## 分析题

1. **把「storage 贵」当设计约束，应从长期状态层反推数据模型，而不是事后省几条指令。**
   - 先问字段是否必须跨交易存在，能由其他状态推导的就不重复存。
   - 只给链下看的信息优先用事件或链下索引，不占用永久存储。
   - 相邻小字段按打包规则排列，减少槽位，但避免为了省槽把未来会扩展的字段挤在一起。
   - 函数入口尽量让只读数组留在 `calldata`，循环中先缓存存储读取，减少冷访问和重复写入。
2. **把整个只读 `calldata` 数组复制进 `memory` 再遍历，是典型的无收益复制成本。**
   - 数组只在函数内读取，不需要修改，`memory` 版本却多出一次完整拷贝与内存扩展。
   - 对普通数组参数，`calldata` 直接按索引读取即可完成求和、校验或分发。
   - 只有在需要修改元素、返回可变结构或调用只接受 `memory` 的接口时，复制才合理。
   - 仍要注意 `calldata` 长度由调用者控制，循环和外部调用要设业务上限，避免 gas 拒绝服务。
3. **调用上下文解释了重入：外部调用把控制权交给对方，而当前合约状态仍可被再次进入。**
   - `CALL` 进入新帧后，对方可以回调当前合约，此时当前合约的 storage 尚未完成更新。
   - 如果状态更新放在外部调用之后，回调会看到旧余额并再次通过检查。
   - 代理中的 `DELEGATECALL` 又保留当前 storage 和 `msg.sender`，使「代码归属」与「状态归属」分离。
   - 按「检查—更新状态—外部交互」顺序设计并识别上下文边界，才能从根上缩小重入窗口。

## 代码题

1. **把真实合约变量标到 storage、calldata、memory 和单次运算层。**
   ```solidity
   contract Bank {
       mapping(address => uint256) public balance; // storage：长期余额

       function batchDeposit(uint256[] calldata amounts) external payable {
           uint256 total; // 栈上的临时累计
           for (uint256 i; i < amounts.length; ++i) total += amounts[i];
           require(total == msg.value, "value mismatch");
           balance[msg.sender] += total; // storage：持久化写入
       }

       function preview(uint256[] calldata amounts) external pure returns (uint256[] memory out) {
           out = new uint256[](amounts.length); // memory：本次调用临时数组
           for (uint256 i; i < amounts.length; ++i) out[i] = amounts[i] + 1;
       }
   }
   ```
2. **对只读数组分别使用 `calldata` 与 `memory`，用 gas 报告验证理解。**
   ```solidity
   function sumCalldata(uint256[] calldata xs) external pure returns (uint256 s) {
       for (uint256 i; i < xs.length; ++i) s += xs[i];
   }
   function sumMemory(uint256[] memory xs) external pure returns (uint256 s) {
       for (uint256 i; i < xs.length; ++i) s += xs[i];
   }
   ```
   分别写测试并运行 `forge test --gas-report`；通常 `sumMemory` 多出 `calldata` 到 `memory` 的复制和内存扩展，数组越大差异越明显。
3. **结合失败交易 trace，说明执行在哪个阶段触发 revert。**
   ```text
   [FAIL] test_BatchDeposit()
     ├─ Bank::batchDeposit{value: 2 ether}([1 ether])
     │  └─ ← [Revert] Error("value mismatch")
     └─ ← [Revert] Error("value mismatch")
   ```
   例如用 `forge test --match-test test_BatchDeposit -vvvv` 或 `cast run <txhash> --rpc-url ...` 复现。trace 显示入口分发和参数读取已完成，循环算出 `total = 1 ether`，在 `require(total == msg.value)` 检查失败，尚未执行后面的 storage 写入。

## 实践验收清单

- [ ] 已列出所选合约全部状态变量，并区分长期主状态与可推导或仅链下可见的数据。
- [ ] 已逐个标注外部函数参数的数据位置，说明哪些适合 `calldata`。
- [ ] 已说明至少一段内部逻辑中只在执行期存在 `memory` 或栈上的中间数据。
- [ ] 已写出外部调用的路径说明，指出哪一步切换了调用上下文与控制权。
- [ ] EVM 视角走查笔记只讲资源、生命周期、调用上下文和失败回滚，不写成业务介绍。
- [ ] 用一个失败样例说明 revert 发生在哪一阶段，以及此前和此后的状态边界。
- [ ] 走查结论能对应到一个具体设计改进，例如减少 storage 写入或避免数组复制。
