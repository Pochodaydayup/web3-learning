# 第 4 章练习题参考答案：Aave 借贷主线阅读法

## 概念题

1. **因为借贷协议本质是一套风险管理系统，状态和风险控制决定资金能否收回。** 每个 Reserve 的索引与配置、用户的缩放余额、LTV、清算阈值、预言机价格共同决定可借额度与健康因子；先建“Reserve + 用户账户”地图，函数名才有落点。
2. **清算路径是风险从出现到被处置的完整闭环。** 它把价格输入、健康因子跌破 1、外部清算者偿还部分债务、按奖励拿走抵押物、健康度恢复或形成坏账串在一起，是超额抵押体系能持续运转的风险出口。
3. **风险参数把协议的风险偏好写进合约，是连接资产与风险的旋钮。** LTV 决定最多借多少，清算阈值决定何时可清算，清算奖励与 close factor 决定清算者动力与单次处置规模，caps、reserve factor、eMode / 隔离模式限制敞口；它们本身就是风险面，且可由治理修改。
4. **因为三者各自只给出真相的一部分，对照后数字才能和状态对上。** 产品界面告诉你用户实际看到 Supply APY、Health Factor、可借额度；文档解释规则；源码给出这些数字的链上来源和检查顺序，排障时能快速定位是哪一层拒绝或计算。

## 分析题

1. **会缺少“风险读数从哪来”的主线，读每个函数时都容易迷路。**
   - 不知道存款和债务是 `scaledBalance × index`，会把 `balanceOf` 与 `scaledBalanceOf` 混用；
   - 分不清 LTV（借款上限）与清算阈值（清算边界），把健康因子当成写死的账户字段；
   - 不理解价格来自 Oracle，HF 是跨多个 Reserve 聚合出来的派生值；
   - 以为 HF < 1 会自动清算，不知道要外部清算者调用 `liquidationCall`，也不清楚 close factor、奖励和坏账。
2. **因为借贷协议的风险是“状态 × 参数 × 外部价格 × 外部参与者”的组合，维度远多于 AMM。**
   - AMM 主要维护 `k` 不变量与份额比例，风险集中在储备、手续费和滑点；
   - 借贷要同时追踪时间累积的索引、多资产抵押、每个资产的参数、预言机输入和清算激励；
   - 任何一个参数或价格异常都会改变所有仓位的健康度，读源码时必须带着“哪里可能产生坏账”的视角。
3. **会暴露一组相互放大的结构性问题。**
   - 低流动性或高波动资产可作抵押时，价格易被操纵，借款人可借走优质资产形成坏账；
   - 没有 caps、隔离模式或合理的 LTV / 阈值梯度，单一资产敞口和相关性风险会无限累积；
   - 清算奖励不足或阈值过高，清算者没有动力，坏账留给协议；
   - 参数管理权集中或缺少延迟，治理可一夜改变风险画像；预言机来源与过期处理若不稳健，同样会击穿系统。

## 代码题

1. 借贷协议的 5 类关键状态信息：

   ```text
   A. Reserve 配置：LTV、清算阈值、清算奖励、reserve factor、caps、是否激活/冻结
   B. 存款账本：aToken 地址、liquidityIndex、scaledBalanceOf → balanceOf = scaled × index
   C. 债务账本：variableDebtToken（及旧版 stableDebtToken）、variableBorrowIndex、缩放债务
   D. 利率与状态：利率策略地址、利用率、liquidityRate / variableBorrowRate、lastUpdateTimestamp
   E. 用户风险视图：各抵押与债务聚合出的 totalCollateral、totalDebt、availableBorrows、healthFactor 及 Oracle 价格
   ```
2. “供给 → 借款 → 健康度变化 → 清算”主线图：

   ```mermaid
   graph LR
     S["supply(asset, amount)"] --> A["aToken：scaledBalance += amount / liquidityIndex"]
     A --> B["borrow(asset, amount)"] --> D["debtToken：scaledBalance += amount / borrowIndex"]
     D --> H["getUserAccountData：Σ(抵押 × 清算阈值) ÷ 债务 = HF"]
     O["Oracle 价格变化"] --> H
     H -->|"HF < 1"| L["liquidationCall(debtToCover, receiveAToken)"]
     L --> R["偿还债务、按 bonus 拿走抵押；HF 回升或产生坏账"]
   ```
3. 以 `liquidationCall` 为例说明输入、检查与目标：

   ```solidity
   function liquidationCall(
       address collateralAsset,
       address debtAsset,
       address user,
       uint256 debtToCover,
       bool receiveAToken
   ) external {
       // 依赖输入：collateralAsset / debtAsset / user / debtToCover / receiveAToken
       //            + Oracle 价格 + reserve 风险参数 + 用户 HF 与 close factor
       // 检查：资产已激活且未冻结、用户 HF < 1、debtToCover 不超过 close factor 上限
       // 计算：按 liquidation bonus 折算出应转移的抵押物数量
       // 动作：销毁相应债务、转出 aToken 或底层抵押、更新索引与状态
       // 目标：把仓位拉回安全区，同时避免过度清算并控制系统坏账
   }
   ```
   核心保护的是“清算只在风险越界时发生、激励足够且不放大单次市场冲击”。

## 实践验收清单

- [ ] 选择了 Aave 或结构类似的借贷协议，并写明版本（如 V3）与所读仓库。
- [ ] 有一份借贷协议结构图，覆盖 Reserve、aToken / debtToken、Oracle 与清算路径。
- [ ] 状态与风险主线笔记列清了 LTV、清算阈值、索引、利用率与健康因子的关系。
- [ ] 写清了 `supply` / `borrow` / `repay` / `withdraw` 各自改动哪些状态。
- [ ] 用一条主线解释了“HF < 1 后由谁、以什么激励、按什么规则清算”。
- [ ] 写出了至少一条核心不变量（如风险调整后抵押覆盖债务）及维护它的入口。
- [ ] 有一份 800～1500 字的阅读总结，能先讲清三件事：账本在哪、风险怎么算、风险如何退出。
