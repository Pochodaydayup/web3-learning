# 第 5 章练习题参考答案

## 概念题

1. 法币储备型靠发行方持有现金／短期国债等储备并按面值赎回，配合套利维持锚定；典型失败是储备不足或期限错配、托管银行倒闭、赎回暂停导致脱锚。超额抵押型靠高于债务价值的链上抵押、清算和稳定费维持；典型失败是抵押品暴跌叠加清算拥堵与预言机滞后，产生坏账。合成型靠现货抵押＋永续空头等对冲与资金费维持；典型失败是资金费长期转负、交易所／托管对手方故障或反射性挤兑。
2. 鉴证通常是对某一时点储备的快照，不是实时保证；储备可能期限错配、托管不独立、审计范围有限，或发行方有其他负债未被覆盖。前端应标注鉴证机构、报告日期、储备构成（现金／国债／回购占比）、是否覆盖流通负债、赎回规则与冻结权限，而不是只显示“已审计”。
3. 通常包括：法律载体（SPV／信托／基金）、资产与托管人／管理人、链上代币（ERC-20＋白名单、ERC-4626 份额或 ERC-3643 证券型代币）、NAV 估值与预言机、申购赎回规则、收益分配。NAV 是周期估值，反映底层资产净值，不含实时市场供需和流动性折价；成交价可能因恐慌或薄盘口偏离 NAV，所以两者不能直接等同。
4. 许可型池用于满足 KYC、反洗钱、合格投资者和证券法要求，使受监管资金可以参与链上借贷或流动性。代价是：代币不能在无需许可的 AMM／借贷协议自由流通；清算人、借款人和 LP 都受限，流动性更窄；可组合性下降，包装成普通 ERC-20 可能引入法律风险。

## 分析题

1. 可能原因：发行方暂停或限制赎回，套利链条断开；赎回有最低金额、费用或 KYC 门槛，散户无法套利；储备或银行通道出现问题，市场担心兑付；DEX 流动性不足或交易对本身深度差，少量卖单就打穿价格；链上 gas 高或跨链桥拥堵，套利资金进不来；市场恐慌导致持有者集中卖出，套利者不敢接。先查赎回公告、储备披露、链上赎回交易和 DEX 深度，再判断是机制问题还是流动性问题。
2. 风险点：NAV 延迟更新无法反映利率或信用变化；5% 折扣过小，无法吸收波动和赎回滑点；清算人若受限，价格下跌时无法及时处置；预言机停更或偏差没有暂停机制；缺少供应上限与集中度限制。改进：降低 LTV、提高折扣，设置 NAV 最大陈旧时间与偏差阈值，停更时暂停借款；引入独立复核与多源数据；清算人白名单内做流动性演练；设置供应上限、隔离市场和坏账储备。
3. 监管分类：支付型稳定币与生息型产品可能适用不同规则，货币基金份额可能被视为证券／基金份额；身份校验：稳定币按地区做发行与营销限制，货币基金需要合格投资者或基金账户 KYC；储备披露：稳定币披露储备与赎回保障，基金按法规披露净值、持仓和费用；赎回规则：稳定币追求按面值赎回，货币基金按 NAV 和 T+n 结算，可能有赎回窗口与费用。前端应分别展示，不用同一套文案。
4. 不成立。ERC-20 只解决余额和转账接口，不解决法律所有权、合格投资者、转让限制和托管。RWA 代币通常带白名单和冻结权限，普通用户无法自由转让；清算人必须满足合规要求，否则清算无法执行；NAV 预言机周期性更新，滞后于市场；法律上代币持有人可能只是 SPV 或基金的受益权人，权利受发行文件和托管安排约束。包装成 ERC-20 反而可能造成“看起来可自由交易”的误导。

## 代码题

1. 稳定币风险配置与评估示例：

```ts
type StablecoinRiskConfig = { kind: "fiat" | "overcollateralized" | "synthetic"; issuer: string; reserves: string[]; canFreeze: boolean; attestationAt: number; depegThreshold: number; currentPrice: number };
function assessStablecoinRisk(c: StablecoinRiskConfig, now: number) {
  const reasons: string[] = [];
  if (now - c.attestationAt > 90 * 86400) reasons.push("鉴证超过 90 天");
  if (c.canFreeze) reasons.push("发行方保留冻结／黑名单权限");
  if (c.currentPrice < c.depegThreshold) reasons.push("价格低于脱锚阈值");
  if (c.kind === "synthetic") reasons.push("合成型依赖资金费与交易所对手方");
  if (c.reserves.length < 2) reasons.push("储备构成披露不足");
  return { level: reasons.length >= 3 ? "high" : reasons.length >= 1 ? "medium" : "low", reasons };
}
```

2. RWA 抵押估值与停更保护：

```ts
type RwaParams = { navStaleSeconds: number; haircut: number; maxLoanToValue: number };
function valueRwaCollateral(shares: number, nav: number, navUpdatedAt: number, now: number, p: RwaParams, debt: number) {
  const stale = now - navUpdatedAt > p.navStaleSeconds;
  const collateralUsd = shares * nav * (1 - p.haircut);
  const hf = debt > 0 ? collateralUsd / debt : null;
  return { stale, collateralUsd, hf, pauseBorrow: stale || (hf !== null && hf < 1 / p.maxLoanToValue) };
}
```

3. 许可型金库前置检查（伪代码）：

```text
function checkDeposit(user, amount, now):
  if !allowlist.isAllowed(user): return "NOT_ALLOWLISTED"
  if kyc.expiry(user) < now: return "KYC_EXPIRED"
  if restrictedRegion(user): return "REGION_RESTRICTED"
  if vault.paused(): return "VAULT_PAUSED"
  if vault.locked(user): return "LOCKED"
  if amount < vault.minDeposit(): return "BELOW_MINIMUM"
  return "OK"
```

前端按错误码展示可执行提示：未通过 KYC 时给申诉／认证入口，KYC 过期时给续期入口，地区限制时说明不可参与，暂停时显示原因与恢复公告；不要只弹一个通用 “transaction failed”。

## 实践验收清单

- [ ] 配置文件包含 NAV 来源、最大陈旧时间、抵押折扣、LTV、清算阈值、限额、白名单与地区限制。
- [ ] 估值与健康因子函数覆盖 NAV 过期、NAV 下跌 3%、折扣生效、无债务四种情况。
- [ ] 测试覆盖正常估值、停更暂停、白名单拒绝、借款超限至少四类场景。
- [ ] 压力场景输出健康因子、可清算金额与预计缺口，并能解释清算人受限的影响。
- [ ] 保守与激进两组参数有对比表，选择理由与风险披露一致。
- [ ] 用户披露文档说明底层资产、托管人、NAV 更新时间、赎回窗口与许可限制。
- [ ] 稳定币数据核对记录标注来源与查阅日期，未把鉴证快照说成实时保证。
