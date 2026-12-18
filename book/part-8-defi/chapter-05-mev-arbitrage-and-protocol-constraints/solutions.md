# 第 5 章练习题参考答案：MEV、套利与协议设计约束

## 概念题

1. **套利把不同池子或市场的偏离状态重新拉回一致，是 AMM 价格发现的一部分。** 当价差覆盖手续费和 gas 时，套利者会买入低估资产、卖出高估资产，利润归套利者，但价格和储备被推回均衡。
2. **公开可观察的交易意图会被搜索者和打包者重排，用户无法决定自己在区块中的位置。** 同一发送者的 nonce 只保证自身顺序，跨用户交易仍可被抢跑、背跑或三明治，最终结果取决于区块排序竞争。
3. **滑点、清算奖励和时间窗口都会改变参与者收益，因此属于博弈参数。** 滑点决定攻击者可提取空间，清算奖励决定是否有人执行，时间窗口决定报价过期和风险暴露，调整它们就会改变各方最优策略。
4. **链上状态、待处理交易和协议规则对所有参与者公开，任何利润机会都会被观察和竞争。** 协议不能假设“没人注意”或“用户先提交就先生效”，必须按最坏顺序、闪电贷和机器人参与来设计。

## 分析题

1. 容易遭遇三明治的 swap，通常暴露了参数与路径问题：
   - 滑点容忍度过高或 `amountOutMin = 0`，攻击者可在前后插单并吃掉几乎全部容忍空间；
   - 交易对池子较浅或单笔金额相对储备过大，价格容易被推动，攻击利润更高；
   - 缺少 `deadline`、直接走公开 mempool、路由单一且未提供保护通道，使意图长期可见且容易被复制。
2. 白板上合理但上链即被利用，是因为设计漏掉了公开博弈层：
   - 静态分析只考虑单用户按顺序调用，真实环境却允许同一笔交易内闪电贷、跨协议组合和任意排序；
   - 任何可预测的价差、赎回、铸造或清算资格都会吸引搜索者先行交易；
   - 如果缺少 `minOut`、冷却期、限额、批量结算或 commit-reveal，协议就可能向外部参与者免费送出期权。
3. 清算利润明确会同时带来正面和负面竞争：
   - 清算者会监控健康因子和价格更新，在 `HF < 1` 时抢先用 bundle 或高小费成交，维护协议偿付；
   - 清晰利润会引发 gas 战、区块拥堵和清算集中化，普通用户可能支付更高网络费；
   - 若奖励过高，借款人会被过度处置并加剧抛售；若奖励过低，又可能无人清算形成坏账，因此需要 close factor、上限和动态奖励平衡。

## 代码题

1. 选一笔真实 swap 后，可用区块浏览器或脚本检查同块相邻交易，标记潜在夹击：
   ```ts
   const block = await publicClient.getBlock({ blockNumber, includeTransactions: true });
   const near = block.transactions.filter((tx) => {
     const i = block.transactions.findIndex((t) => t.hash === userTxHash);
     const idx = block.transactions.indexOf(tx);
     return tx.to && (tx.to === poolAddress || tx.to === routerAddress) && Math.abs(idx - i) <= 2;
   });
   console.log(near.map((t) => ({ hash: t.hash, from: t.from, to: t.to, value: t.value })));
   // 若用户交易前后紧邻同一池子的反向交易，需进一步检查是否构成三明治。
   ```
2. MEV 从提交到重排的路径可以画成：
   ```mermaid
   graph LR
     U["用户签名：金额、minOut、deadline"] --> P["公开 mempool / 订单流"]
     P --> O["搜索者观察意图与池子状态"]
     O --> D{"是否存在价差或滑点利润？"}
     D -->|"是"| R["构造抢跑、三明治或 backrun bundle"]
     D -->|"否"| N["普通交易进入候选区块"]
     R --> B["Builder 模拟并按总收益排序"]
     N --> B
     B --> F["用户实际成交：更好、正常、更差或 revert"]
   ```
3. 用户保护参数可直接写进 swap 接口，核心是 `amountOutMin` 与 `deadline`：
   ```solidity
   function swapExactIn(
       address tokenIn, uint256 amountIn,
       uint256 amountOutMin, address to, uint256 deadline
   ) external returns (uint256 amountOut) {
       require(block.timestamp <= deadline, "expired");
       require(amountOutMin > 0, "no slippage protection");
       // 1. 转入 amountIn 并更新储备
       // 2. 按曲线计算 amountOut，手续费在输入侧扣除
       amountOut = _getAmountOut(tokenIn, amountIn);
       require(amountOut >= amountOutMin, "insufficient output");
       _transferOut(tokenOut, to, amountOut);
   }
   ```
   `amountOutMin` 限制三明治可榨取空间，`deadline` 防止过期报价被延迟执行；两者不能阻止正常价格影响或失败 gas，只能给用户退出权。

## 实践验收清单

- [ ] 选择了一个真实操作路径，例如大额 swap、清算、铸造赎回或奖励领取。
- [ ] 写清了理想情况下用户预期发生什么，包括预计输出、状态变化与完成条件。
- [ ] 列出了公开链环境里可能出现的额外参与者，例如搜索者、套利者、清算机器人或 Builder。
- [ ] 路径博弈分析分别判断了夹击、套利与清算竞争是否存在，以及触发条件。
- [ ] 参与者关系图标明了用户、协议、套利者、清算者或 Builder 之间的价值流。
- [ ] 分析指出哪些参数能够减轻问题，哪些只能转移或限制风险，而不是“彻底消除 MEV”。
- [ ] 给出了两到三条可执行设计改进，并区分了有益 MEV 与有害 MEV。
