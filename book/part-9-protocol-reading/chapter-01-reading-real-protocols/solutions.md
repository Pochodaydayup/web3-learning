# 第 1 章练习题参考答案：如何读真实协议

## 概念题

1. **因为合约本质是状态机，函数只是修改状态的入口。** 先看结构和状态能先画出“有哪些模块、记住哪些钱和权限”的地图，再从入口顺着状态流走；一上来读最长函数会被实现细节淹没，合上代码讲不出主干。
2. **权限决定“谁能推动状态变化”，事件决定“链下如何感知变化”。** 权限帮你识别谁能改核心状态、风险由谁控制；事件是链下重建状态和追踪主流程的路标，也暴露协议的对外承诺。
3. **因为笔记把“眼熟”变成“能复述、能验证”的产出。** 读源码很容易产生看懂的错觉，写一页结构笔记会强迫你压缩信息、暴露没懂的点，并沉淀为面试、审计可复用的资产。
4. **当陌生词卡住的是“主干”时，就应停下来补到能继续读为止。** 判断标准只有一条：不知道它就看不懂主流程，属于主干，当场补；只是数学近似、gas 技巧这类细节，先记进“停车位”，读完主线再回头清空。

## 分析题

1. **这属于典型的“从最大最复杂文件开始”反模式。**
   - 最复杂的实现往往依赖大量前置状态和库，先读它会被细节淹没，看不到模块边界；
   - 测试最少的文件缺少“作者亲自写的使用说明书”，你无法从调用示例反推正确用法；
   - 没有结构图和状态清单，读完后只能记住零散函数名，讲不清系统；
   - 正确做法是按六步法：目录与 README → 画模块地图 → 抄核心状态 → 列外部入口 → 看权限、事件和错误 → 跟一条主流程 → 问不变量与风险。
2. **因为函数只是手段，状态才是系统记住并维护的东西。**
   - 不知道 `_balances`、`_allowances`、`_totalSupply`，就讲不清转账和授权是“两张独立的表”；
   - 不知道 `reserve0/reserve1` 与 `totalSupply`，就无法解释价格、份额和手续费归谁；
   - 状态之间还有约束（总量守恒、储备乘积不减），函数和 `require` 都是在保护这些约束；
   - 结果是一提状态就答不上“谁改它、何时改、改错会怎样”，也就无法定位问题。
3. **会失去至少四个理解维度。**
   - **链下可见性**：别人靠事件重建状态，跳过事件就不知道外部如何观察协议；
   - **主流程路标**：事件发出的位置往往对应状态确认的时点，是追踪调用链的锚点；
   - **边界与集成契约**：哪些变化必须通知外部、是否先改状态再发事件，关系到索引器与组合协议；
   - **时序与审计视角**：事件缺失、重复或顺序异常往往正是漏洞和排障线索。

## 代码题

1. 以 OpenZeppelin v5 的 `Ownable` 为例，一页结构笔记可写成：

   ```text
   模块：Ownable（权限边界模板）
   职责：维护单一 owner，并通过 onlyOwner 保护受控入口
   核心状态：_owner（private）；Ownable2Step 另加 _pendingOwner
   入口：owner() 查询；transferOwnership(newOwner) 转移；renounceOwnership() 放弃
   事件：OwnershipTransferred(previousOwner, newOwner)
   错误：OwnableUnauthorizedAccount(account)、OwnableInvalidOwner(owner)
   Hook：_checkOwner() internal view virtual，供子合约扩展检查逻辑
   版本差异：v5 构造函数 Ownable(initialOwner) 会校验非零地址
   ```
2. 以 `UniswapV2Pair.swap` 为例，标出读写与事件：

   ```solidity
   // 读取：reserve0 / reserve1、token0 / token1、balance0() / balance1()
   // 修改：reserve0 / reserve1、price0CumulativeLast / price1CumulativeLast（经 _update）
   // 事件：Sync(reserve0, reserve1)、Swap(sender, amount0In, amount1In, amount0Out, amount1Out, to)
   function swap(uint amount0Out, uint amount1Out, address to, bytes calldata data) external lock {
       (uint112 _reserve0, uint112 _reserve1,) = getReserves(); // 读旧储备
       if (data.length > 0) IUniswapV2Callee(to).uniswapV2Call(msg.sender, amount0Out, amount1Out, data);
       // 读取实际余额并反推 amount0In / amount1In，检查 K 后：
       _update(balance0, balance1, _reserve0, _reserve1); // 写储备与累计价，发 Sync
       emit Swap(msg.sender, amount0In, amount1In, amount0Out, amount1Out, to);
   }
   ```
3. 一页文档回答本章 5 个固定问题（可按此骨架填写）：

   ```markdown
   1. 它负责什么：一句话职责与在系统里的位置。
   2. 核心状态是什么：变量名、单位、谁可以改、彼此约束。
   3. 外部入口有哪些：用户入口 / 管理入口 / 回调入口。
   4. 边界在哪里：权限、错误条件、关键事件、外部调用。
   5. 主流程与风险：入口 → 状态变化 → 事件；一条不变量与最危险的边界。
   ```

## 实践验收清单

- [ ] 选定了一个真实开源模块（如 `ERC20` 或 `Ownable`），并写明仓库与版本。
- [ ] 有一页结构图或结构说明，标出核心合约、接口、库和模块边界。
- [ ] 有一页状态与入口函数笔记，区分用户入口、管理入口和回调。
- [ ] 列出了关键事件、错误表达与权限边界，而不是只抄函数签名。
- [ ] 写出了一条从入口到状态变化再到事件的主流程。
- [ ] 至少写出一条不变量和一个最需要小心的风险点。
- [ ] 能合上资料回答“它负责什么、最重要状态是什么、要改它最该小心什么”。
