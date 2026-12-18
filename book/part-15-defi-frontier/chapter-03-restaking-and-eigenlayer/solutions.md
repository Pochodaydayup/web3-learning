# 第 3 章练习题参考答案

## 概念题

1. 普通质押是一份 ETH 主要为一个验证者、为主链共识提供担保，收益主要来自共识奖励；Restaking 把同一份 ETH 或 LST 再次存入 Strategy 并委托给 Operator，为多个 AVS 提供担保。同一份资本同时要满足主链和多个 AVS 的规则，多个 AVS 又常常在同一行情、同一批 Operator 下相关，所以风险不是线性相加，而是可能在极端行情中同时触发。
2. Operator 运行软件、代表委托者向 AVS 提供服务；AVS 是需要经济安全性的服务，定义任务、验证方式与罚没条件；Delegation 是质押者把 Strategy 份额委托给 Operator 并分享收益／承担罚没；Operator Set 是按服务或规则划分的 Operator 集合。一个 AVS 的安全预算大致等于委托给其 Operator Set 的质押价值（扣除罚没上限等约束），并要和作恶收益、罚没上限一起评估。
3. 客观罚没的违规事实可以在链上或通过密码学证据直接验证（如签名冲突），执行相对确定；主观罚没需要判断“服务是否报错、条款是否被违反”，通常依赖仲裁、委员会或治理，因此有争议空间、流程延迟，也可能被质疑中心化。
4. 兑换汇率是 1 个 LRT 理论上能赎回的底层资产，随收益和罚没变化；市价是二级市场成交价，受供需、恐慌和盘口深度影响，所以可能折价或溢价。借贷协议若用汇率估值，会滞后于脱锚、在高估抵押品时放大坏账；若用市价估值，又可能被薄盘口操纵。常见做法是取更保守的一方，并加上偏差与停更保护。

## 分析题

1. 传导链：第一步 ETH 下跌 25% 使抵押品与债务的美元价值同时变化，保证金率下降；第二步某 AVS 罚没使 LRT 汇率下降，借贷协议若按汇率或市价重新估值，抵押价值进一步下降；第三步二级市场 LRT 折价 8%，清算人卖出 LRT 又压低价格。最先触发清算的通常是按协议预言机价格计算后保证金率跌破清算阈值的那一层循环仓位；最外层仓位触发后，卖出压力可能让内层更快跌破阈值，形成连锁。
2. 至少要求补充：底层资产构成与占比；委托的 Operator 和 AVS 名单；收益中真实服务费与代币补贴各占多少；有无杠杆循环及系统总杠杆；罚没规则与历史罚没事件；提款延迟与赎回队列；LRT 合约是否可升级、权限在谁手里。判断可持续性：如果真实 AVS 付费扣除费用后远低于展示 APY，且靠补贴或循环杠杆支撑，就不可持续；还要看 AVS 是否有真实用户和收入。
3. 建议：预言机同时参考汇率与市价，采用更保守值并设置偏差、停更保护；把 LTV 从 85% 降到更保守水平，设置供应上限与隔离市场；限制或监控借出资产再买回同一 LRT 的循环，必要时提高该资产的借款成本；披露提款延迟与罚没风险，并在罚没／脱锚事件时允许快速降额或暂停；对清算人做压力演练，确保折价时仍有承接能力。
4. 不成立。首先，原生 ETH 被再质押后，若被 AVS 罚没，验证者的有效余额可能下降，反而削弱主网安全边际；其次，多个 AVS 与 Operator 高度重叠会带来相关性风险，一次故障可能同时影响多个服务；再次，质押和 LRT 发行向少数运营者集中会增加单点故障与治理风险。共享安全是“租用经济安全”的商业产品，需要逐项评估，不是主网安全的自动增益。

## 代码题

1. 类型与估值函数示例：

```ts
type RestakingPosition = { stakedEth: number; shares: number; exchangeRate: number; lrtMarketPrice: number; operatorRisk: "low" | "medium" | "high"; avsExposure: string[] };
function estimateLrtValue(p: RestakingPosition) {
  const lrtAmount = p.shares * p.exchangeRate; // 简化：shares 与 LRT 数量按 1:1 展示，真实协议需按各自精度处理
  return { byExchangeRate: lrtAmount, byMarketPrice: lrtAmount * p.lrtMarketPrice, discount: 1 - p.lrtMarketPrice };
}
```

2. 杠杆循环计算器（简化模型）：

```ts
function leverageLoop(principalEth: number, ltv: number, rounds: number, lrtPriceEth: number, lrtDiscount = 0) {
  let lrtCollateral = principalEth / lrtPriceEth;
  let debtEth = 0;
  for (let i = 0; i < rounds; i++) {
    const borrowable = lrtCollateral * lrtPriceEth * ltv - debtEth;
    if (borrowable <= 0) break;
    debtEth += borrowable;
    lrtCollateral += borrowable / lrtPriceEth;
  }
  const collateralEth = lrtCollateral * lrtPriceEth * (1 - lrtDiscount);
  const liquidationPriceEth = ltv > 0 ? debtEth / (lrtCollateral * ltv * (1 - lrtDiscount)) : Infinity;
  return { lrtCollateral, debtEth, collateralEth, liquidationPriceEth };
}
```

3. APY 拆解示例：

```ts
type ApyParts = { staking: number; avsFees: number; subsidies: number; leverageBoost: number; fees: number };
function splitApy(p: ApyParts) {
  const warnings: string[] = [];
  if (p.subsidies > p.staking + p.avsFees) warnings.push("收益主要依赖补贴，需评估退坡风险");
  if (p.leverageBoost > p.staking + p.avsFees) warnings.push("收益主要来自杠杆放大，清算风险显著");
  const net = p.staking + p.avsFees + p.subsidies + p.leverageBoost - p.fees;
  return { net, realYieldRatio: net > 0 ? (p.staking + p.avsFees - p.fees) / net : 0, warnings };
}
```

## 实践验收清单

- [ ] 产品卡片列出底层资产、发行方、提款延迟、罚没规则与 Operator／AVS 来源，并标注查阅日期与链接。
- [ ] 同时记录并解释 LRT 的兑换汇率与市场价格，计算折价／溢价。
- [ ] APY 拆解区分真实服务费、补贴／积分与杠杆，未披露项明确写“未披露”。
- [ ] 杠杆计算器覆盖至少 4 个测试用例，包含无杠杆、单次循环和多次循环。
- [ ] 压力场景给出 ETH 下跌 25%、LRT 折价 8%、罚没 3% 下的保证金率变化与清算顺序。
- [ ] 风险提示文案用非技术语言说明 APY 不等于无风险、高 LTV 循环抵押的危险。
- [ ] 所有协议机制与数字均能追溯到官方文档或公开数据，未把测试网／计划功能写成已上线。
