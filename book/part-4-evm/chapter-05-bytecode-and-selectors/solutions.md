# 第 5 章练习题参考答案：字节码、部署代码与函数选择器

## 概念题

1. **选择器只取函数名和参数类型的规范签名哈希前 4 字节，因为调用入口只需按输入区分函数。** 返回值不参与 calldata 编码，也不用于 Solidity 重载，不能帮助 EVM 决定跳转到哪个函数。
2. **部署字节码在创建交易时执行一次，负责 constructor、初始化并返回运行时代码；运行时代码常驻地址，响应之后的每次调用。** 前者是安装程序，后者才是最终留在链上的程序。
3. **因为 calldata 前 4 字节就是选择器，运行时代码开头要比较 selector 并跳到对应函数体。** 未命中再走 `receive`、`fallback` 或直接 revert，这是所有合约入口的共同分发机制。
4. **ABI 是链下与链上的调用约定，规定如何编码选择器和参数、如何解释返回值；selector dispatch 是链上运行时代码按选择器路由的实际逻辑。** ABI 描述接口，分发器执行入口选择。

## 分析题

1. **`fallback`、代理和选择器碰撞都围绕「selector 命中谁」这一入口问题。**
   - 没有普通函数匹配时进入 `fallback`，代理正利用它把原始 `msg.data` 继续 `delegatecall` 给实现。
   - 实现合约收到同一 selector 后再由自己的分发器命中业务函数，因此调用方要使用实现的 ABI。
   - 若代理自己的管理函数与实现业务函数 selector 相同，代理会先截走调用，导致业务入口劫持或不可达。
   - 透明代理、UUPS 和 Beacon 的差异，本质上是在管理函数放在哪里以及如何避免与业务 selector 冲突。
2. **只知道 ABI 而不懂运行时分发，会在所有涉及真实链入口的场景里失去判断力。**
   - 调代理时不知道该用代理 ABI 还是实现 ABI，也不知道 `fallback` 如何转发 calldata 与返回值。
   - 函数存在却 revert 时，无法区分 selector 错误、非 payable 检查、calldata 太短、无 fallback 或代理截获。
   - 读反编译结果、追踪 trace 跳转和排查 selector 碰撞时，只靠 ABI 看不到实际比较分支。
   - 升级新增函数、管理员入口共存和最小代理克隆，都要求理解分发器而非只看接口定义。
3. **反编译输出里一堆 selector 比较分支，正是运行时代码的分发器结构。**
   - 编译器为每个外部或公开函数生成 `PUSH4 selector`、`EQ`、`JUMPI` 的比较链。
   - 每个命中分支跳到对应函数体，全部未命中则进入 fallback 或空数据 revert。
   - 反编译工具没有源码，只能从这些比较和跳转恢复对外入口，因此会出现密集分支。
   - 看到这组比较应先提取 selector 并和 ABI 对照，再读后面的业务逻辑，避免把分发器误当业务判断。

## 代码题

1. **用 `cast sig` 计算几个常见函数的 selector。**
   ```bash
   cast sig "transfer(address,uint256)"             # 0xa9059cbb
   cast sig "transferFrom(address,address,uint256)" # 0x23b872dd
   cast sig "balanceOf(address)"                    # 0x70a08231
   cast sig "approve(address,uint256)"              # 0x095ea7b3
   cast sig "allowance(address,address)"            # 0xdd62ed3e
   ```
   差异来自函数名和参数类型序列；`uint` 必须写成规范的 `uint256`，参数名、可见性和返回值都不参与计算。
2. **编译最小合约，区分创建字节码与运行时代码。**
   ```bash
   forge inspect Counter bytecode > /tmp/creation.hex
   forge inspect Counter deployedBytecode > /tmp/runtime.hex
   wc -c /tmp/creation.hex /tmp/runtime.hex
   cast selectors "$(cat /tmp/runtime.hex)"
   cast code "$DEPLOYED_ADDR" --rpc-url "$RPC_URL" > /tmp/onchain.hex
   ```
   `bytecode` 是部署时发送的创建字节码，包含 init code、构造函数逻辑和内嵌 runtime；`deployedBytecode` 与 `cast code` 是地址上长期执行的 runtime。当前主网（Osaka）runtime 上限为 24 KiB、initcode 上限为 48 KiB；Glamsterdam 计划提高上限但尚未上主网。
3. **把函数入口链路画成流程图。**
   ```text
   "transfer(address,uint256)"
     -> Keccak-256 -> 取前 4 字节：0xa9059cbb
     -> calldata = selector + ABI 编码参数
     -> runtime 分发器：CALLDATALOAD 读取前 32 字节，SHR 取高 4 字节
     -> PUSH4 0xa9059cbb / EQ / JUMPI
        ├─ 命中 -> transfer 函数体
        ├─ 空 calldata 且有 receive -> receive
        ├─ 未命中且有 fallback -> fallback
        └─ 都不满足 -> revert
   ```

## 实践验收清单

- [ ] 已编写只含 2～3 个函数的最小合约，并保证每个函数可独立调用。
- [ ] 已列出每个函数的规范签名与 selector，并与源码 `.selector` 或 `cast sig` 对上。
- [ ] 已编译并记录创建字节码和运行时代码的大小，说明两者关系。
- [ ] 已在运行时代码中找到至少一组 selector 比较与跳转模式。
- [ ] 已核对链上 `cast code` 对应的确实是 runtime，而不是部署交易输入。
- [ ] 已画出「签名 → selector → calldata → dispatch → 函数体」流程图。
- [ ] 一页说明能区分部署阶段、长期驻留代码和 selector 分发各自负责什么。
