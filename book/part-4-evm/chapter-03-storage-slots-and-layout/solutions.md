# 第 3 章练习题参考答案：存储布局与 Slot

## 概念题

1. **EVM storage 只认 32 字节槽号和 32 字节值，没有变量名，编译器负责把状态变量映射为槽号和槽内偏移。** 链上只能按位置读写，所以变量名只是源码约定。
2. **mapping 的声明槽只是锚点，不保存值；每个 key 的值位于 `keccak256(abi.encode(key, 锚点槽))`。** 因此 mapping 不能连续铺开，也不能链上枚举 key。
3. **代理升级继续使用代理的旧 storage，布局变化会把旧槽重新解释成新变量。** 调换顺序、改类型或继承关系都可能导致余额归零、owner 错位等状态损坏。
4. **理解 slot 能让你直接定位链上数据、判断打包和内存布局对 gas 的影响，并在升级前后对比布局。** 这也解释了为什么变量顺序、类型宽度和继承顺序不是风格问题。

## 分析题

1. **升级后旧数据读取异常，通常是新实现改变了已有槽位或槽内偏移。**
   - 在旧变量中间插入新字段，会把后续变量整体后移，旧槽被新类型重新解释。
   - 把 `uint128` 扩大为 `uint256` 或改变继承顺序，会改变同槽偏移和后续槽号。
   - 改变 struct 字段顺序、类型或将 mapping 改数组，也会让旧数据落到错误位置。
   - 修复方式是恢复兼容前缀，只允许在末尾追加变量；若必须修改，应使用预留 gap、命名空间或迁移设计，并用布局对比验证。
2. **变量顺序决定打包和槽位，也会成为升级兼容契约，因此不是纯风格问题。**
   - 例如 `uint128 a; uint256 x; uint128 b` 中，`x` 独占且打断打包，`a`、`b` 可能占 3 个槽。
   - 把 `x` 移到最后，`a` 与 `b` 可共享 slot 0，首次写入的槽数和 gas 随之变化。
   - 在已部署合约里调整顺序，则旧值会按新字段解释，造成状态错误。
   - 所以设计时既要看访问模式，也要把顺序视为不可随意更改的外部契约。
3. **不理解 slot 就做代理升级，风险集中在存储冲突、数据错位和不可逆状态损坏。**
   - 可能把业务变量写到代理保留的管理槽，或覆盖 EIP-1967 实现地址与 admin 地址。
   - 可能改掉既有字段类型、顺序、继承关系，导致旧余额、权限和配置被误读。
   - 可能忽略 struct、动态数组、mapping 的派生规则，误以为只要顶层变量数量一致就兼容。
   - 升级前缺少布局 diff、状态迁移测试与只读校验，出问题后旧存储不会自动恢复。

## 代码题

1. **给简单合约写出状态变量的槽号和偏移。**
   ```solidity
   contract LayoutDemo {
       uint256 public total; // slot 0
       address public owner; // slot 1，offset 0，20 字节
       bool public paused; // slot 1，offset 20，1 字节
       mapping(address => uint256) public balances; // 锚点 slot 2
       uint256[] public history; // slot 3 保存 length
   }
   ```
   可用 `forge inspect LayoutDemo storageLayout` 核对：`constant` 不占槽，`immutable` 写入 runtime code，也不参与 storage 布局。
2. **标出含 mapping 的合约里不能按连续表格理解的状态。**
   ```solidity
   contract MapDemo {
       mapping(address => uint256) public balance; // 锚点 slot 0
       mapping(address => mapping(address => uint256)) public allowance; // 锚点 slot 1
       uint256[] public history; // slot 2 保存 length
   }
   ```
   ```text
   balance[alice] = keccak256(abi.encode(alice, uint256(0)))
   inner = keccak256(abi.encode(alice, uint256(1)))
   allowance[alice][spender] = keccak256(abi.encode(spender, inner))
   history[0] = keccak256(abi.encode(uint256(2)))
   ```
   可用 `cast index address "$ALICE" 0` 复算单层 mapping；若用 `abi.encodePacked`，地址只占 20 字节，槽号必然不同。
3. **升级前后做布局兼容检查，而不是只看功能测试。**
   ```bash
   forge build
   forge inspect V1 storageLayout > /tmp/v1-layout.json
   forge inspect V2 storageLayout > /tmp/v2-layout.json
   diff -u /tmp/v1-layout.json /tmp/v2-layout.json
   forge test --match-test test_UpgradePreservesState -vvvv
   ```
   检查表应确认：旧变量槽号、偏移、类型完全一致；新变量只在末尾追加；继承顺序未变；gap 按规则缩减；代理保留槽与业务槽不重叠。升级测试再用 `vm.load` 或业务 getter 校验旧数据仍在原位。

## 实践验收清单

- [ ] 已列出项目全部状态变量，并分为简单值类型、mapping、struct/array 三类。
- [ ] 状态分类表标明每个变量的槽号、偏移或锚点，以及是否占槽。
- [ ] 一页布局说明解释普通变量、mapping、动态数组和 struct 的位置差异。
- [ ] 至少手算并用 `cast index` 或 `forge inspect` 核对过一个 mapping 槽位。
- [ ] 升级兼容性风险说明覆盖顺序、类型宽度、继承顺序、gap 和代理保留槽。
- [ ] 已比较升级前后 `storageLayout`，确认旧前缀完全兼容。
- [ ] 升级测试验证旧 owner、余额和关键配置在升级后仍可正确读取。
