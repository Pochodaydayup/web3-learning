# 第 6 章 Intents、Solver 与 Chain Abstraction

用户不想知道自己在哪条链上，也不想手动 approve、切网、过桥、再 swap。Intents、solver 和 chain abstraction 就是为这个体验目标服务的；本章帮你看懂它们怎么工作，以及复杂度被藏到了哪里。

## 本章要解决什么

本章解决「intent 和 transaction 到底差在哪」「solver 与拍卖怎么运转」「ERC-7683 想统一什么」「chain abstraction 的体验目标背后有哪些信任取舍」这些问题，并把这些概念落到前端的状态机和签名安全上。

## 读完后你应该会什么

- 说清 intent 与 transaction 的区别、用户签名授权了什么，以及 solver、relayer、filler 与拍卖在订单流里的角色
- 谨慎表述 ERC-7683 的作用与当前状态，不把草案当成品
- 设计 intent 前端的状态机，并识别 chain abstraction 的信任取舍

## 本章核心概念

- **Intent（意图）**：用户只声明期望结果与约束的签名请求，具体执行路径交给 solver 决定。
- **Solver（求解者）**：为 intent 寻找执行路径、承担资金与风险并完成成交的角色。
- **拍卖（Auction）**：把用户订单交给多个 solver 竞价或按规则选择的机制，如荷兰拍、批次拍。
- **ERC-7683**：提出中的跨链意图接口标准，定义跨链订单与源链/目标链结算合约的交互方式。
- **Chain Abstraction（链抽象）**：让用户不必感知多条链、手动切网或过桥的产品与基础设施目标。
- **Paymaster**：账户抽象体系中替用户支付 gas 的角色或合约，是 gas 抽象的关键组件。

## 本章目录

1. [Intents、Solver 与 Chain Abstraction：从签名到成交](./intents-and-chain-abstraction) ｜ [练习题](./exercises)
2. [项目实践](./practice) ｜ [延伸阅读](./reading) ｜ [参考答案](./solutions)

## 练习与实践入口

读主文时把一次跨链 intent 拆成「报价、签名、竞价、填充、结算、退款」几步，并写下每一步用户看到什么。实践会要求你实现一个可测试的 intent 状态机与签名校验。

## 延伸阅读入口

延伸阅读包含 ERC-7683 原文与 GitHub、EIP-712、EIP-4337、EIP-7702、Permit2，以及 UniswapX、Across、CoW Swap、1inch 的官方文档与仓库入口。
