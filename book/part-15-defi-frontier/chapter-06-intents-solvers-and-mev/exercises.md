# 第 6 章练习题

## 概念题

1. Intent 和 transaction 的核心区别是什么？用户签名后，谁负责把意图变成真正的交易？
2. Solver、relayer、filler 在 intent 流程里分别做什么？为什么 solver 需要库存与风险承担能力？
3. OFA 试图解决什么问题？拍卖订单流可能带来哪些新的中心化或利益冲突？
4. MEV-Boost 和 ePBS 各改的是哪一层？截至 2026-12-17，ePBS 的链上状态是什么？

## 分析题

1. 用户签了一个“用 1,000 USDC 在 Base 换至少 0.284 ETH，截止到今天 23:59”的订单，但两小时后仍未成交且没有报错。请列出至少四个可能原因和用户应看到的状态。
2. 某钱包把用户订单流拍卖给搜索者，自己拿返点，但页面只显示“最优执行”。请分析这其中的利益冲突，并给出至少三条透明度改进建议。
3. 某产品宣传“ePBS 已经上线主网，relay 不再必要”。请根据版本注记纠正这句话，并解释测试网激活与主网生效的区别。
4. 一个 intent 协议要求用户签无限额 Permit2 授权并允许部分成交。请分析签名安全、失败退款和部分成交展示三方面的风险，并给出改进建议。

## 代码题

1. 用 TypeScript 定义 `IntentOrder`（输入输出资产、数量、最小输出、源／目标链、收款人、截止时间、nonce、允许部分成交），写 `validateIntent()` 校验 chainId、deadline、minOutput 与 nonce。
2. 用 viem 写出 EIP-712 `signTypedData` 的伪代码，并列出钱包界面必须展示的五个关键字段。
3. 写一个 reducer 或状态机：处理 `quoted → signed → submitted → open → partially_filled → filled`，以及 `expired`、`cancelled`、`refunded`、`failed` 分支，并说明每个转换的触发事件。
