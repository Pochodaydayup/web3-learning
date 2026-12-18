# 第 3 章练习题

## 概念题

1. UserOperation 与普通交易至少有哪些区别？为什么它不能直接进区块？
2. EntryPoint 的 `validateUserOp` 返回的 `validationData` 可以表达哪些信息？
3. Bundler 的模拟、验证、执行三个阶段分别在做什么？
4. Paymaster 的 `validatePaymasterUserOp` 与 `postOp` 各自负责什么？

## 分析题

1. 用户第一次使用智能账户，地址已由 CREATE2 算出但尚未部署。为什么必须把 Factory 部署和 `validateUserOp` 放在同一笔操作里？
2. 前端错误地把 userOpHash 传给了 `waitForTransactionReceipt`，会发生什么？请写出正确的跟踪流程。
3. 一笔 UserOperation 在 Bundler 模拟时通过，上链后却失败了。列出两种可能原因，并给出排查顺序。

## 代码题

1. 写出 EntryPoint v0.7 的 `PackedUserOperation` 结构要点，并说明 `accountGasLimits`、`gasFees` 为什么被「打包」成一个字。
2. 用 JSON-RPC 伪代码写出 `eth_estimateUserOperationGas`、`eth_sendUserOperation`、`eth_getUserOperationReceipt` 的调用顺序（参数以你使用的 Bundler 文档为准）。
3. 写出一个 Solidity `validateUserOp` 骨架：检查调用者、验签、处理 prefund，并在签名无效时返回失败标记。
