# 第 4 章练习题参考答案

## 概念题

1. 永续没有到期交割，缺少把价格拉回现货的强制力量，因此用资金费率让溢价一方支付费用：永续价格高于现货时资金费率为正，多头向空头付费，降低做多吸引力；低于现货时为负，空头向多头付费。资金费会周期性改变保证金，长期高杠杆持仓可能被资金费耗尽。
2. 指数价是外部现货市场的聚合锚，标记价是协议内部结合指数价与永续市场溢价、订单簿中位数等平滑得到的风险价格。用最新成交价容易在薄盘口被一笔异常成交“插针”操纵，触发不公平清算；标记价更接近公允价格，所以用于未实现盈亏、保证金率和清算判断。
3. CLOB 的价格由买卖盘撮合发现，对手方是其他交易者，预言机主要用于标记价与风险锚；AMM／预言机永续的对手方是流动性池，价格主要来自预言机或池子曲线，不进行订单簿价格发现。CLOB 要处理撮合、订单签名与排序信任；AMM 永续要处理 LP 风险、预言机依赖与持仓上限。
4. 顺序通常是：保证金 → 清算平仓 → 穿仓亏损由保险基金吸收 → 保险基金不足时触发 ADL。ADL 减掉盈利对手方仓位，是因为盈利方的未实现盈利对应系统负债，如果不减仓，协议会资不抵债。它不是“没收”，而是把系统从不可偿付状态拉回平衡；但会破坏用户的持仓预期，因此必须公开排序规则和历史触发记录。

## 分析题

1. 标记价按“指数价 + 平滑溢价”计算，可能不同于最新成交价；资金费会在结算时扣减保证金；手续费和开平仓成本降低了实际权益；全仓模式下同一账户其他仓位的亏损也会占用保证金；此外强平价计算还会随抵押品折价和维持保证金率变化。应提示用户看标记价、资金费倒计时和账户整体保证金率，而不是只看最新成交价。
2. 信任假设：用户信任撮合方按价格—时间优先撮合、不泄露订单、不插队、不审查；停机时用户可能无法撤单或平仓。MEV：撮合方可以看到未成交订单并提前交易，或优先处理自己的策略；链下订单与链上结算之间还存在状态不同步。缓解建议：提供可验证的撮合顺序或承诺、批量拍卖／定期结算、支持用户直接撤单的链上通道、公开停机与应急平仓流程，并引入独立审计与监控。
3. LP 承担交易者净盈利时的亏损，净敞口接近上限说明方向性风险集中；负资金费率可能反映永续价格低于现货，做空方需付费，或池子在激励对手方平衡敞口。交易者承担资金费与强平风险；预言机滞后或被操纵会影响开平仓与清算。协议措施：降低持仓上限或暂停开仓、提高价差与资金费上限、增加动态抵押要求、多源预言机与偏差检查、引入保险缓冲。
4. ADL 必要，是因为穿仓亏损已经超过保险基金，如果不止损盈利仓位，协议会出现资不抵债并伤害所有存款人和 LP。提高透明度与公平性：提前公开 ADL 排序规则（如按盈利比例、杠杆或仓位大小）、实时展示 ADL 队列与触发条件、在 UI 上给高杠杆用户预警、限制极端杠杆与净敞口、事后披露触发数据与保险基金余额，并允许用户用 reduce-only 主动降杠杆。

## 代码题

1. 近似强平计算：

```ts
type Side = "long" | "short";
function liquidationPrice(entry: number, side: Side, leverage: number, mmr: number) {
  const move = 1 / leverage - mmr; // 可承受价格反向变动比例
  return side === "long" ? entry * (1 - move) : entry * (1 + move);
}
// 用例：entry=2000, long, leverage=10, mmr=0.005 → 1810；short → 2190
```

2. 订单状态机 reducer（伪代码）：

```ts
type OrderState = "signed" | "submitted" | "open" | "partially_filled" | "filled" | "cancelled" | "expired" | "rejected" | "failed";
function reduceOrder(state: OrderState, ev: { type: string; filled?: number; size?: number }): OrderState {
  if (state === "signed" && ev.type === "submit") return "submitted";
  if (state === "submitted" && ev.type === "accepted") return "open";
  if (state === "submitted" && ev.type === "rejected") return "rejected";
  if (state === "submitted" && ev.type === "error") return "failed";
  if (state === "open" && ev.type === "fill") return ev.filled === ev.size ? "filled" : "partially_filled";
  if (state === "partially_filled" && ev.type === "fill") return ev.filled === ev.size ? "filled" : "partially_filled";
  if ((state === "open" || state === "partially_filled") && ev.type === "cancel") return "cancelled";
  if (state === "open" && ev.type === "expire") return "expired";
  return state;
}
```

3. 清算前检查：

```ts
type LiqCheck = { mark: number; equity: number; maintenance: number; now: number; indexUpdatedAt: number; maxStaleness: number };
function canLiquidate(c: LiqCheck) {
  if (c.now - c.indexUpdatedAt > c.maxStaleness) return { ok: false, reason: "stale oracle" };
  if (c.mark <= 0 || !Number.isFinite(c.mark)) return { ok: false, reason: "invalid mark" };
  if (c.equity < 0) return { ok: false, reason: "negative equity needs insurance/ADL path" };
  if (c.equity < c.maintenance) return { ok: true, reason: "below maintenance margin" };
  return { ok: false, reason: "healthy" };
}
```

## 实践验收清单

- [ ] 风险计算器覆盖多单／空单、不同杠杆和 MMR，临界点前后 1 USDC 的测试通过。
- [ ] 10x 多单在 2,000 入场、MMR 0.5% 时计算结果约为 1,810，且代码注释说明忽略的费用项。
- [ ] 标记价跳到 1,750 时能算出穿仓缺口，并输出保险基金与 ADL 处理顺序。
- [ ] 订单 reducer 覆盖正常成交、部分成交、撤单、过期、拒绝、提交失败六类路径。
- [ ] 每个状态转换都绑定可验证事件来源（receipt、API 状态或链上事件）。
- [ ] 真实协议对比表包含标记价公式、资金费频率、清算罚金、ADL 规则四项，并标注官方链接与查阅日期。
- [ ] 前端文案明确区分最新成交价、指数价、标记价和强平价，并提示全仓与资金费风险。
