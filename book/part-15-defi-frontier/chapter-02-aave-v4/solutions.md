# 第 2 章练习题参考答案

## 概念题

1. 资本效率上，V3 的隔离市场和不同池子各自吸储，同一种资产分散后利用率低；流动性碎片化上，多链、多池、多隔离模式让深度不足，借款利率和清算滑点变差；风险隔离上，新资产进主池会稀释所有人的安全边际，放进完全隔离池又缺少共享流动性。V4 的 Hub／Spoke 结构就是在这三者之间寻找平衡。
2. Liquidity Hub 集中持有资产、维护共享流动性与总账，并在限额内给各 Spoke 提供资金；Spoke 面向具体市场，定义支持的资产、抵押参数、利率、预言机、清算与准入规则，并记录用户仓位。Spoke 不托管底层资金，而是作为用户交互和风控入口调用 Hub；因此它决定“谁能借、拿什么抵押、风险参数多少”，Hub 决定“钱在哪、总量怎么记”。
3. 共享流动性让新 Spoke 不必先吸储就能获得深度，同一笔钱服务更多市场，资本效率提高；但一个 Spoke 的坏账或流动性挤兑也可能通过 Hub 传导给其他 Spoke。限额（cap、隔离额度、LTV）限制单个市场的最大损失敞口；坏账归属明确损失由 Spoke 储备、保险还是 Hub 吸收，决定风险是否被隔离。
4. 因为每个 Spoke 有自己的抵押资产、价格来源、LTV、清算阈值和清算规则。把不同 Spoke 的抵押价值与债务相加，会掩盖某个高风险 Spoke 的低清算阈值或流动性问题，算出偏高的“总健康因子”。正确做法是按 Spoke 分别计算和展示，总资产可以汇总，风险必须分域。

## 分析题

1. 可能原因：V4 不再以单一 Pool 地址承载全部市场；用户的仓位记录在 Spoke 上；前端配置表仍指向 V3 Pool 或漏掉某些 Spoke；用户实际在另一个 Spoke 或另一条链上有仓位。改造方案：建立按链、Hub、Spoke 分层的市场注册表；先解析用户可能使用的 Spoke 列表，逐个读取仓位；用多调用合并请求，并在 UI 上分区展示每个 Spoke 的健康因子；保留 V3 读取逻辑用于迁移期。
2. 建议：第一，价格源采用 NAV／持牌数据商报价并设置心跳与偏差检查，休市或停更时冻结借款与提高清算保护；第二，给代币化股票设定更低 LTV 与更高清算阈值，并针对休市跳空设置保守折扣和供应上限；第三，清算人采用白名单并预先做流动性演练，必要时引入协议做市或拍卖机制；第四，增加公司行动（拆股、分红）处理与暂停开关；第五，限制准入地区与投资者类型，链上白名单与链下合规共同校验。
3. 传导链：新 Spoke 借款需求上升 → Hub 中 USDC 被借出更多 → Hub 的 USDC 利用率上升 → 按利率策略，借款利率上升、存款利率也随之上升 → 核心 Spoke 的借款成本和存款收益一起变化；若利用率过高，还可能触发借款上限或流动性不足。治理层可以降低新 Spoke 的 borrow cap、设置隔离额度、调整利率策略曲线、提高储备因子或暂停部分借款。
4. 不成立。拆小合约只改变了代码组织，不自动降低系统性风险；如果 Hub 权限过大、可升级或治理可随意改参数，拆小反而增加攻击面与协调成本。模块化的风险取决于：Hub 的权限与审计、各 Spoke 的限额是否有效、坏账归属是否清晰、治理是否有时间锁和独立风险审查。要评价它，应追问“谁有权改哪个参数、损失先由谁承担”，而不是只看合约数量。

## 代码题

1. 可接受的类型与校验：

```ts
type AssetConfig = { address: `0x${string}`; ltv: number; liquidationThreshold: number; supplyCap: bigint; borrowCap: bigint; priceOracle: `0x${string}`; paused?: boolean };
type SpokeConfig = { chainId: number; spoke: `0x${string}`; hub: `0x${string}`; assets: AssetConfig[] };
type Position = { collateral: bigint; debt: bigint; price: bigint; priceUpdatedAt: number };
function isBorrowAllowed(asset: AssetConfig, supplyUsed: bigint, borrowUsed: bigint, collateralUsd: bigint, debtUsd: bigint, now: number, priceUpdatedAt: number, maxStaleness = 3600) {
  if (asset.paused) return { ok: false, reason: "asset paused" };
  if (supplyUsed >= asset.supplyCap) return { ok: false, reason: "supply cap" };
  if (borrowUsed >= asset.borrowCap) return { ok: false, reason: "borrow cap" };
  if (now - priceUpdatedAt > maxStaleness) return { ok: false, reason: "stale oracle" };
  if (collateralUsd * asset.ltv < debtUsd) return { ok: false, reason: "ltv exceeded" };
  return { ok: true };
}
```

2. 健康因子函数示例（小数精度实际用 `bigint`／定点库处理）：

```ts
function calculateHealthFactor(spoke: SpokeConfig, position: Position, prices: Record<string, bigint>) {
  if (position.debt === 0n) return { status: "safe" as const, hf: null };
  const collateralUsd = position.collateral * prices[spoke.assets[0].address]; // 真实多抵押品需逐资产累加
  const weighted = (collateralUsd * BigInt(Math.round(spoke.assets[0].liquidationThreshold * 1e4))) / 10_000n;
  const hf = Number(weighted) / Number(position.debt);
  return { status: hf < 1 ? ("liquidatable" as const) : ("safe" as const), hf };
}
```

3. 读取与分组摘要（伪代码）：

```ts
async function loadSpokeRisk(client: any, abi: any, spoke: `0x${string}`, user: `0x${string}`) {
  const assets = await client.readContract({ address: spoke, abi, functionName: "getReserveList" }); // 按官方 ABI 替换
  const positions = await Promise.all(assets.map((a: any) => client.readContract({ address: spoke, abi, functionName: "getUserAccountData", args: [user] })));
  return { spoke, assets, positions, summary: await client.readContract({ address: spoke, abi, functionName: "getUserHealth", args: [user] }) };
}
```

## 实践验收清单

- [ ] 配置文件覆盖两条链、至少两个 Spoke、四种资产，并记录官方来源与核对日期。
- [ ] 健康因子按 Spoke 分别计算，多抵押品加权正确，无债务状态有明确返回值。
- [ ] `isBorrowAllowed` 检查 LTV、supplyCap、borrowCap、暂停状态与预言机过期。
- [ ] 测试覆盖 ETH 抵押正常借款与代币化股票下跌 35% 且预言机停更两个场景。
- [ ] 风险摘要 JSON 包含资产列表、LTV、清算阈值、限额、预言机来源与更新时间。
- [ ] V3→V4 差异说明覆盖地址、读状态、写交易、事件索引四个方面。
- [ ] 风险披露文案明确说明“不同 Spoke 的健康因子不能相加”，且未编造未核实的链上地址或 ABI。
