# 第 3 章 Gas Fee、Receipt 与 Revert · 练习题参考答案

## 概念题

1. `gas limit` 是发送前设置的最大 gas 预算上限，未用完会退回；`gasUsed` 是执行实际消耗的 gas。最终费用还要乘以实际结算单价 `effectiveGasPrice`，所以二者不能混为一谈。
2. `base fee` 是协议按区块拥堵自动调整并销毁的每 gas 底价；`priority fee` 是给打包者的小费；`max fee` 是用户愿意支付的每 gas 总价上限。有效单价为 `min(maxFeePerGas, baseFeePerGas + maxPriorityFeePerGas)`，部分 L2 还会另收 L1 数据费。
3. 回滚会撤销本次执行的状态修改和日志，但不会撤销已经消耗的计算资源。交易被区块执行后，已用 gas 照常扣除，发送者 nonce 也会增加。
4. receipt 是执行层的结果摘要，证明交易是否被区块收录、执行成功还是回滚、用了多少 gas 及产生了哪些日志。它不保证业务结果一定正确，也不代表已经达到最终性，关键业务仍需回读状态并等待确认。

## 分析题

1. 钱包显示的数字往往不是最终账单：
   - 它可能是按 `gasLimit × maxFeePerGas` 算出的最坏上限，也可能是按当前 base fee 估算的典型值；
   - 实际扣费是 `gasUsed × effectiveGasPrice`，未用完的 gas 会退回；
   - 实际执行路径可能比估算更省，因此最后花费通常低于最高上限。
2. 这说明交易已经进入区块并被执行过，但执行阶段触发了回滚：
   - receipt 中 `status = 0`，业务状态没有改变，日志也被丢弃；
   - gas 已扣除且发送者 nonce 已增加，区块浏览器仍会保留这笔交易；
   - 它属于“已上链但执行失败”，而不是“交易不存在”。
3. 因为不同失败的原因、成本与下一步完全不同：
   - 钱包拒绝没有哈希也不扣 gas；RPC 拒绝要修参数、nonce 或余额；
   - pending 要考虑加速或取消；执行回滚要解码错误或查 trace；
   - `status = 1` 也可能业务不符，统一提示会让用户重复提交或掩盖真实问题。

## 代码题

1. 思路：先取交易再看 receipt，分别输出预算与实际结算字段。
   ```ts
   const tx = await publicClient.getTransaction({ hash });
   const receipt = await publicClient.waitForTransactionReceipt({ hash });

   console.log({
     gasLimit: tx.gas,
     maxFeePerGas: tx.maxFeePerGas,
     maxPriorityFeePerGas: tx.maxPriorityFeePerGas,
     status: receipt.status,
     gasUsed: receipt.gasUsed,
     effectiveGasPrice: receipt.effectiveGasPrice,
   });
   // 实际花费（wei）= receipt.gasUsed * receipt.effectiveGasPrice
   ```
2. 思路：把回滚作为独立状态，保留哈希与可解码原因，避免和广播失败混在一起。
   ```ts
   type TxState =
     | { phase: "idle" }
     | { phase: "awaiting_signature" }
     | { phase: "pending"; hash: `0x${string}` }
     | { phase: "confirmed"; hash: `0x${string}` }
     | { phase: "reverted"; hash: `0x${string}`; reason?: string }
     | { phase: "rejected"; reason?: string };

   const nextState = (
     status: "success" | "reverted",
     hash: `0x${string}`,
   ): TxState =>
     status === "reverted"
       ? { phase: "reverted", hash }
       : { phase: "confirmed", hash };
   ```
3. 开放题可按以下清单验收：
   - 失败交易会留下交易哈希、区块号与区块哈希、from/to、nonce、value、calldata；
   - receipt 中 `status = 0`，并记录 `gasUsed` 与 `effectiveGasPrice`；
   - 发送者 nonce 增加、手续费被扣除，本次状态修改与日志全部回滚；
   - 若存在 revert 数据或 trace，还能定位失败函数与条件，但链上不会留下成功业务记录。

## 实践验收清单

- [ ] 费用字段对照表解释了 `gasLimit`、`maxFeePerGas`、`maxPriorityFeePerGas`、`baseFeePerGas`、`gasUsed`、`effectiveGasPrice`。
- [ ] receipt 字段对照表包含 `status`、`gasUsed`、`effectiveGasPrice`、`blockNumber`、`logs` 与费用计算。
- [ ] 记录了发送前的费用估算，并与实际花费进行了比较。
- [ ] 复盘明确区分了钱包拒绝、RPC 拒绝、链上回滚和业务结果不符四种失败层。
- [ ] 至少分析了一笔成功交易和一笔失败交易，说明状态结果与成本结果的差异。
- [ ] 对失败交易说明了 `gasUsed` 与 `gasLimit` 的关系，并尝试解码了 revert 原因。
- [ ] 能用自己的话解释为何 `status = 1` 也不等于业务一定符合预期。
