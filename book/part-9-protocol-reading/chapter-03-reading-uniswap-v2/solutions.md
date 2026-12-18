# 第 3 章练习题参考答案：阅读 Uniswap V2

## 概念题

1. **因为 Pair 才是唯一持有资金、维护储备与 LP 会计的合约。** Router 不持有资金，只做路径编排，函数虽多但大多是参数组合；先把 Pair 的储备、份额、`k` 不变量和三条入口读透，再看 Router 怎么调用 Pair，主线就清楚了。
2. **身份、储备、份额、累计价与协议费结算点。** 具体是 `token0` / `token1`（按地址排序）、`reserve0` / `reserve1`（上次确认的储备快照）、`totalSupply` 与 `balanceOf` / `allowance`（LP 份额）、`price0CumulativeLast` / `price1CumulativeLast`（TWAP 累计价）以及 `kLast`（协议费结算点）。
3. **它是协议的核心不变量：每次 swap 后，扣除 0.3% 手续费后的调整余额乘积不能小于上次储备乘积。** `x * y = k` 让池子不被掏空、价格随储备比例移动，也是反推真实输入、闪电贷先转出后检查、手续费自动留池的共同基础。
4. **因为读源码的目标是看穿系统维护什么、怕什么，而不是翻译代码。** 不变量告诉你所有函数和检查的共同目标；失败路径（`require` 与报错）是作者写下的边界清单，反过来揭示攻击面和设计取舍；逐行翻译只能得到“代码说了什么”，得不到“为什么这样设计”。

## 分析题

1. **容易把“参数”“储备”和“真实余额”混为一谈，产生多处误判。**
   - 以为 `swap` 的输入金额来自参数，实际是由 `balance - (reserve - out)` 反推；
   - 把 `reserve` 当 `balanceOf`，看不懂直接转账、`sync` / `skim` 和 fee-on-transfer 代币为何让 `K` 检查失败；
   - 不理解手续费通过“输入打折”留在池里、让 `k` 变大，于是说不清 LP 收益从哪来；
   - 把 LP 的 `mint` / `burn` 当固定价格兑换，忽略按比例、取整、`MINIMUM_LIQUIDITY` 和 `_mintFee` 协议费；
   - 无法解释闪电贷为什么能先转出、后检查，以及 `data` 非空时回调的作用。
2. **结构图先回答“谁负责什么、资金落在哪”，避免在实现细节里迷路。**
   - V2 的四个角色（Factory 造池、Pair 记账、Router 编排、Library 算价）分工明确，先画出来才知道每个函数属于哪一层；
   - Router 函数很多但大多只是参数变体，没有结构图很容易把时间耗在 Router 上；
   - 先看模块边界再看实现，也符合卷九第 1 章“先广度后深度、先状态后实现”的方法。
3. **先讲四个概念加三条入口就够了。**
   - 池子是什么：Pair 保存 `token0/token1`、`reserve0/reserve1` 与 LP 份额，是真正的账本；Router 只是编排器；
   - 价格从哪来：储备比决定价格，`getAmountsOut` 只是基于当前储备的纯计算、不锁价；
   - 一笔 swap 怎么发生：先转出、可选回调、按余额差反推输入、检查 `k`、`_update` 写储备并发 `Swap`；
   - 三条入口：`mint`（按余额差铸 LP）、`burn`（按比例赎回）、`swap`（兑换与闪电贷）；再补 `deadline` / `amountOutMin` 是用户保护。

## 代码题

1. Pair 的 5 个关键状态变量与职责：

   ```solidity
   address public factory;                       // 所属工厂，权限与池子身份
   address public token0;                        // 地址较小的代币，决定储备顺序
   address public token1;                        // 地址较大的代币
   uint112 private reserve0;                     // 上次确认的 token0 储备（uint112）
   uint112 private reserve1;                     // 上次确认的 token1 储备（uint112）
   uint256 public totalSupply;                   // LP 份额总量；另有 balanceOf / allowance
   uint256 public kLast;                         // 上次结算协议费时的 k，用于 _mintFee
   uint256 public price0CumulativeLast;          // token0 累计价，TWAP 预言机基础
   ```
2. 以 `swap` 为中心的调用与状态变化图：

   ```mermaid
   graph TD
     U["用户 / Router"] -->|"先转入输入资产"| P["Pair"]
     U -->|"swap(amount0Out, amount1Out, to, data)"| P
     P --> C["检查输出 > 0 且 < 对应储备、to 非代币合约"]
     C --> T["乐观转出输出资产；data 非空则回调 uniswapV2Call"]
     T --> B["读取 balance0 / balance1，反推 amount0In / amount1In"]
     B --> K{"调整乘积 >= reserve0 × reserve1 × 1000² ?"}
     K -->|"否"| R["revert UniswapV2: K"]
     K -->|"是"| W["_update 写新储备与累计价，emit Sync"]
     W --> E["emit Swap(...)"]
   ```
3. 以 `INSUFFICIENT_OUTPUT_AMOUNT` 与 `K` 检查为例：

   ```solidity
   // 保护 1：不能把池子掏空，输出必须严格小于对应储备
   require(amount0Out > 0 || amount1Out > 0, 'UniswapV2: INSUFFICIENT_OUTPUT_AMOUNT');
   require(amount0Out < _reserve0 && amount1Out < _reserve1, 'UniswapV2: INSUFFICIENT_OUTPUT_AMOUNT');
   // 保护 2：扣掉 0.3% 手续费后，两种资产乘积不得小于原储备乘积
   require(
       balance0Adjusted.mul(balance1Adjusted) >= uint(_reserve0).mul(_reserve1).mul(1000**2),
       'UniswapV2: K'
   );
   ```
   前者保护“不能兑空池子”，后者保护 `k` 不变量与手续费路径：输入不够或闪贷未还清时整笔回滚。

## 实践验收清单

- [ ] 找到了 Uniswap V2 Core 的 `Factory` 与 `Pair` 源码，并注明所读版本或提交。
- [ ] 有一份结构图，说明主要文件职责及资产如何进入、离开池子。
- [ ] 有一份 Pair 核心状态笔记，列出储备、LP 份额、`kLast` 与累计价。
- [ ] 有一份 `swap` 解释文档，讲清输入如何由余额差反推、`k` 如何检查。
- [ ] 说明了 `reserves` 何时更新、`Sync` / `Swap` 事件何时发出。
- [ ] 写清 `mint` / `burn` 的份额计算、取整方向与 `_mintFee` 的作用。
- [ ] 有一页“从零实现最小 AMM 我会优先保留什么”的总结，并给出理由。
