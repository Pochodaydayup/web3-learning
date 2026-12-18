# 第 6 章练习题参考答案

## 概念题

1. Transaction 是「怎么做」的指令：指定调用目标、参数、gas 并直接上链执行，失败会 revert。Intent 是「要什么结果」的声明：写明输入输出、最小数量、截止时间等约束并签名，通常是链下订单。用户签名后，由 solver（以及 filler/relayer）竞价、选择路径并完成成交与结算。
2. Solver 负责为订单寻找路径、报价并承担成交风险；Relayer 通常负责把成交或消息提交上链；Filler 是在目标链填充订单、垫付资产的角色（不同协议用词略有差异）。Solver 需要目标链流动性，是因为用户希望立刻在目标链拿到资产，而源链资产要等结算或跨链完成后才能回补。
3. ERC-7683 试图标准化跨链订单的结构，以及源链结算合约与目标链结算合约的接口，让不同协议的 solver 能识别和填充订单。它解决了订单格式与结算接口不统一的问题；没有解决 solver 信用、流动性、桥安全、订单流公平性等实现风险；它是草案，不是成品协议。
4. Chain abstraction 想改善多链地址与余额的统一视图、无需手动切网和过桥、用任意资产付 gas、一次签名完成跨链结果。它不意味着底层不需要桥和信任假设：资产仍要跨链流动，只是信任被转移到了智能账户、solver、paymaster、结算合约和桥身上。

## 分析题

1. 可能原因：没有 solver 认为价格有利可图；目标链或源链流动性不足；订单价格偏离市场；订单广播失败或前端没有真正提交；截止时间过短；网络拥堵或目标链成交未确认。用户应看到 `signed` 或 `submitted`、`open`（等待成交）、剩余有效期；超时后转为 `expired`，并说明输入资产仍在自己钱包或退款进度。
2. 风险：无上限授权意味着结算合约或 solver 被攻破时，攻击者可以转走用户该代币的全部余额；用户可能以为只授权这一单，实际授权范围远大于预期。改进：只授权本单金额；设置授权与订单截止时间；使用 Permit2 的限额与过期字段并在前端清晰展示；允许一键撤销；合约侧限制单次划转不超过订单金额。
3. 不成立。跨链原子性取决于排序域与消息协议：两条 Rollup 各自排序时，A 链成交和 B 链成交无法天然同时成功或失败；共享排序可在同一排序域内提供原子性，跨链消息协议通常是异步消息并需要处理失败与补偿。Chain abstraction 是用户体验层，能隐藏步骤，但不能凭空创造跨链原子性；用户仍可能遇到部分成交、目标链先行垫付、源链延迟结算。
4. 因为「订单已提交」只表示订单进入系统，solver 还没成交、资产还没到账，甚至可能过期退款。状态设计：`quoted`（报价返回）、`signed`（签名完成）、`submitted`（订单广播成功）、`open`（等待撮合）、`filled`（目标链成交交易已确认），以及失败分支 `expired`、`cancelled`、`refunded`、`partially_filled`。判断依据分别是报价接口、签名结果、订单 ID、订单状态 API 或链上事件、成交 receipt、到期时间与退款事件。

## 代码题

1. 可接受的类型与函数：

```ts
type IntentOrder = {
  inputToken: `0x${string}`; inputAmount: bigint;
  outputToken: `0x${string}`; minOutputAmount: bigint;
  sourceChainId: number; destinationChainId: number;
  recipient: `0x${string}`; deadline: number;
  nonce: bigint; allowPartialFill: boolean;
};
const isExpired = (o: IntentOrder, now = Math.floor(Date.now() / 1000)) => now >= o.deadline;
```

2. 简化签名示例：

```ts
const signature = await walletClient.signTypedData({
  account,
  domain: { name: "MyIntent", version: "1", chainId: sourceChainId, verifyingContract },
  types: { IntentOrder: [/* 与合约一致的类型字段 */] },
  primaryType: "IntentOrder",
  message: order,
});
```

   钱包应突出展示：输入资产与数量、最小输出资产与数量、目标链与收款人、截止时间、授权额度（如果是 Permit 授权）。

3. 状态机示例（伪代码）：

```text
quoted --signSuccess--> signed --submitSuccess--> submitted --> open
open --solverAccepted--> filling --fillConfirmed--> filled
open --deadlinePassed--> expired --> refunded
open --userCancel--> cancelled
open --partialFill--> partially_filled --> filled / refunded
```

   每个转换都应绑定可验证事件（交易 receipt、订单 API 状态或链上事件），并把状态持久化，以便刷新后恢复。

## 实践验收清单

- [ ] `IntentOrder` 覆盖输入/输出资产与数量、最小输出、源/目标链、收款人、截止时间、nonce、部分成交标志。
- [ ] EIP-712 的 domain、types 与 message 字段一致，签名能被测试或钱包正确验证。
- [ ] 状态机至少包含 6 个状态，并覆盖正常成交、过期退款、部分成交三条路径。
- [ ] mock solver 的三种场景都有可复现的测试结果或录屏/日志。
- [ ] 校验函数检查了签名者、chainId、deadline、nonce 是否已使用、最小输出是否满足。
- [ ] 签名前文案清楚说明了「签的是什么、资金何时动、失败如何退款」，并标注了 ERC-7683 草案状态与查阅日期。
