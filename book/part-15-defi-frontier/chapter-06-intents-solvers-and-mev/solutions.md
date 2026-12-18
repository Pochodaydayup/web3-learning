# 第 6 章练习题参考答案

## 概念题

1. Transaction 是“怎么做”的命令：指定合约、calldata、gas 与 nonce，用户或 paymaster 付 gas，失败会 revert。Intent 是“要什么结果”的声明：用户签名输入输出、最小数量、截止时间、收款人等约束，通常是链下订单；由 solver 竞价、选择路径并执行，结算合约验证并完成资产划转与退款。用户签名后，solver 及 filler／relayer 负责把意图变成真正的链上交易。
2. Solver 为订单寻找路径、报价并承担库存与成交风险；Relayer 通常负责把成交或消息提交上链；Filler 在目标链垫付资产完成订单（不同协议用词略有差异）。Solver 需要库存与风险能力，是因为用户希望立即在目标链或最优价格拿到资产，而源链结算、跨链回补和价格波动都需要有人先垫资并承担失败风险。
3. OFA 试图把订单流价值从公开泄露／抢跑转为拍卖竞价，让部分收益回流用户、钱包或应用，减少三明治攻击。新问题包括：拍卖商可能集中订单流，偏袒关联搜索者；钱包可能为了返点而非最优价格选择 solver；订单内容可能与拍卖商共享，带来隐私与审查风险；返点不透明时用户无法验证是否被公平对待。
4. MEV-Boost 改的是链外区块市场：验证者通过 relay 向 builder 购买区块，属于链外 PBS。ePBS（EIP-7732）改的是共识协议层：把 builder 与 payload 交付、PTC 投票写进协议，减少对 relay 的信任。截至 2026-12-17，ePBS 已在 Glamsterdam 的 Sepolia（2026-10-06）与 Hoodi（2026-12-15）测试网激活，主网目标 2027-01-26，尚未上主网；主网仍按现行规则运行。

## 分析题

1. 可能原因：订单没有真正提交到拍卖；价格偏离市场，solver 认为无利可图；目标链或源链流动性不足；拍卖底价／最小输出设置过高；订单广播失败或 API 限流；网络拥堵或订单过期时间过短。用户应看到 `quoted / signed / submitted / open` 等状态与剩余有效期；若超时进入 `expired`，说明输入资产是否仍在钱包、退款进度或如何重试。
2. 利益冲突：钱包既是用户代理又是订单流卖家，可能优先选择返点最高而非执行最优的搜索者；只展示“最优执行”掩盖了返点来源与拍卖过程。改进：公开订单流去向与拍卖规则；展示返点金额或比例并说明是否影响排序；提供不参与 OFA 的选项；公开成交价格与基准的差异；引入第三方审计或可验证的拍卖记录。
3. 这句话不成立。按版本注记，Glamsterdam 的 ePBS 目前只在测试网激活（Sepolia 2026-10-06、Hoodi 2026-12-15），主网目标 2027-01-26，截至 2026-12-17 尚未上主网；主网仍使用现行规则与 MEV-Boost 等链外通道。测试网激活说明设计可运行、进入验证阶段，不代表主网已生效，也不代表主网马上不需要 relay，仍要等主网升级和生态迁移。
4. 风险：无限额 Permit2 授权会让结算合约或 solver 被攻破时转走用户该代币全部余额，用户却以为只授权本单；允许部分成交会使签名后的实际成交量与余额变化不易预期；失败退款路径若不清晰，资金可能卡在结算合约或长期挂单。改进：只授权本单金额或设置限额与到期时间；在签名内容与钱包界面明确展示授权额度和部分成交标志；结算合约验证 deadline、minOutput、nonce 并支持取消／超时退款；过期与部分成交在 UI 上明确展示剩余数量与资产位置。

## 代码题

1. 类型与校验函数：

```ts
type IntentOrder = { inputToken: `0x${string}`; inputAmount: bigint; outputToken: `0x${string}`; minOutputAmount: bigint; sourceChainId: number; destinationChainId: number; recipient: `0x${string}`; deadline: number; nonce: bigint; allowPartialFill: boolean };
function validateIntent(o: IntentOrder, ctx: { chainId: number; now: number; usedNonces: Set<string>; quotedOutput: bigint }) {
  if (o.sourceChainId !== ctx.chainId) return { ok: false, reason: "wrong chainId" };
  if (ctx.now >= o.deadline) return { ok: false, reason: "expired" };
  if (o.minOutputAmount <= 0n || o.minOutputAmount > ctx.quotedOutput) return { ok: false, reason: "bad minOutput" };
  if (ctx.usedNonces.has(o.nonce.toString())) return { ok: false, reason: "nonce used" };
  if (o.recipient === "0x0000000000000000000000000000000000000000") return { ok: false, reason: "bad recipient" };
  return { ok: true };
}
```

2. EIP-712 签名骨架：

```ts
const signature = await walletClient.signTypedData({
  account,
  domain: { name: "MyIntent", version: "1", chainId: order.sourceChainId, verifyingContract: settlementAddress },
  types: { IntentOrder: [ /* 与合约字段完全一致的类型列表 */ ] },
  primaryType: "IntentOrder",
  message: order,
});
// 钱包必须展示：输入资产与数量、最小输出资产与数量、目标链与收款人、截止时间、授权额度／是否允许部分成交
```

3. 状态机 reducer（伪代码）：

```text
quoted --signSuccess--> signed --submitSuccess--> submitted --> open
open --solverAccepted--> filling --fillConfirmed--> filled
open --partialFill--> partially_filled --restFilled--> filled
partially_filled --deadlinePassed--> expired --refundConfirmed--> refunded
open --deadlinePassed--> expired --refundConfirmed--> refunded
open --userCancel--> cancelled
submitted --rejected--> failed
```

每个转换绑定可验证事件：签名结果、订单 ID、订单状态 API、链上成交 receipt、到期时间与退款事件；状态应与持久化存储和区块确认状态保持一致。

## 实践验收清单

- [ ] `IntentOrder` 覆盖输入／输出资产与数量、最小输出、源／目标链、收款人、截止时间、nonce、允许部分成交。
- [ ] EIP-712 的 domain、types、message 与校验合约一致，签名可被测试或钱包正确验证。
- [ ] 状态机至少包含 6 个状态，覆盖全额、部分成交、过期退款、提交失败四条路径。
- [ ] mock solver 四种场景都有可复现的测试结果或运行日志。
- [ ] 校验函数检查签名者、chainId、deadline、nonce 是否已使用以及最小输出。
- [ ] 签名前页面清楚展示授权额度、资金何时离开钱包、失败如何退款与部分成交规则。
- [ ] README 中对 ePBS／Glamsterdam 的描述标注来源与日期，明确主网尚未生效。
