# 第 4 章练习题参考答案：Gas Limit、Base Fee 与打包激励

## 概念题

1. **gas limit 是允许消耗的上限，实际收费按 `gasUsed` 计算。** 未用完的 gas 会退回；设得过低会在执行中耗尽并回滚，但仍扣除已消耗的 gas，设得过高则会影响 `gasLimit × maxFeePerGas + value` 的余额预检。
2. **base fee 负责按区块拥堵自动调节基础成本并销毁，priority fee 负责给打包者排序激励。** 前者决定交易是否具备被包含的最低价格，后者决定容量竞争中的优先级；两者作用不同，不能互相替代。
3. **同一外部账户的 nonce 唯一，两笔同 nonce 交易只能有一笔生效。** 钱包用同 nonce、更高费用重发即可竞争原交易位置，因此可以加速或取消，节点通常会要求新费用高于旧费用一定比例。
4. **包含取决于有效小费、nonce 顺序、区块容量与可执行性，而不只是用户填写的总费用。** 只有 `effectiveGasPrice = min(maxFee, baseFee + priority)`，其中超过 base fee 的部分才给打包者；max fee 只是保护上限，且前序 nonce 或 bundle 竞争也会影响打包。

## 分析题

1. 调用逻辑无误但长期 pending，应依次检查：
   - `maxFeePerGas` 是否低于当前 `baseFeePerGas`，或 `maxFee - baseFee` 截断了小费，导致有效小费几乎为零；
   - 前序 nonce 是否卡住、是否被同 nonce 交易替换，或发送账户余额不足以覆盖最大预扣；
   - 区块容量是否被更高收益交易或 bundle 占满，交易是否被节点丢弃或只在私有通道流传；
   - 还要检查 gas limit 与模拟是否会执行失败，因为失败交易仍可能被包含，但低小费失败交易通常没人愿意打包。
2. 钱包“加速”不是再发一笔独立交易，而是做 replacement：
   - 新交易与原交易使用同一 `(sender, nonce)`，提高 `maxPriorityFeePerGas` 并给 `maxFeePerGas` 留足空间；
   - 节点按客户端的加价幅度规则接受替换，两笔竞争同一个 nonce，只有先被区块包含的一笔生效；
   - 因此旧哈希可能永远没有 receipt，前端必须以 `(sender, nonce)` 关联新旧哈希；“取消”也是用同 nonce 向自己发送零金额交易占位。
3. 拥堵时 base fee 上升会把成本压力同时传给不同角色：
   - 普通用户面对更高手续费或更长等待，低价值操作变得不经济，钱包低估 max fee 时交易会卡住或失败；
   - 协议机器人和清算者需要动态加价、替换和预算上限，否则关键清算或套利会输给竞争者；
   - 机器人之间竞价会推高 priority fee，失败交易也消耗成本；同时要区分 L1 执行 gas、blob gas 与 L2 自身费用，不能混为一谈。

## 代码题

1. 对比三笔不同交易的费用字段，并推算有效价格：
   ```ts
   for (const hash of [fastHash, slowHash, replaceHash]) {
     const tx = await publicClient.getTransaction({ hash });
     const rc = await publicClient.getTransactionReceipt({ hash });
     const block = await publicClient.getBlock({ blockNumber: rc.blockNumber! });
     const effectiveTip = rc.effectiveGasPrice - block.baseFeePerGas!;
     console.log({
       hash, gasLimit: tx.gas, maxFee: tx.maxFeePerGas, tip: tx.maxPriorityFeePerGas,
       baseFee: block.baseFeePerGas, effectiveTip,
       gasUsed: rc.gasUsed, effectiveGasPrice: rc.effectiveGasPrice,
       blockNumber: rc.blockNumber,
     });
   }
   ```
   示例推理：快速确认的交易通常有效小费更高或赶上低拥堵块；long pending 交易可能 `maxFee` 接近 base fee，实际小费被截断；replacement 交易应表现为同 nonce、两个费用字段都上调。
2. 验证 speed up 样本的两笔交易关系：
   - 分别用两个哈希读取交易，确认 `from` 与 `nonce` 相同、`to` 和 calldata 相同或符合取消语义；
   - 对比 `maxFeePerGas`、`maxPriorityFeePerGas`，应看到替换交易更高；
   - 查询最终 receipt，只有其中一个哈希上链，另一个返回空或报找不到；
   - 示例：原交易 `nonce=42, maxFee=40 gwei, tip=1 gwei`，替换交易 `nonce=42, maxFee=60 gwei, tip=3 gwei`，最终 receipt 属于后者。
3. 前端交易面板文案应明确区分五个阶段：
   ```ts
   const TX_COPY = {
     awaitingSignature: "等待钱包签名，尚未广播",
     broadcasting: "正在发送到节点，尚未确认受理",
     pending: "已广播，正在等待打包",
     replaced: "原交易已被同 nonce 的替换交易覆盖",
     confirmed: "交易已执行成功，请根据金额判断是否等待最终确认",
   } as const;
   // 若 receipt.status === 0，另显示“执行失败，gas 已扣除”，不要显示成功。
   ```

## 实践验收清单

- [ ] 收集了三笔真实交易：一笔快速确认、一笔较慢或曾 pending、一笔 replacement 或 speed up。
- [ ] 样本对比表包含 gas limit、max fee、priority fee、实际 gas used、所在区块与确认耗时。
- [ ] 用 receipt 的 `effectiveGasPrice × gasUsed` 计算了实际费用，并解释 max fee 不是实际单价。
- [ ] 包含路径分析涵盖了 base fee、有效小费、nonce 依赖与区块容量，而非只写“网络拥堵”。
- [ ] 能从交易字段或同一 nonce 关系证明哪一笔是替换交易，并指出最终赢家。
- [ ] 面向产品或前端同事的解释稿把“等待签名、待广播、pending、被替换、已确认”分开表述。
- [ ] 解释稿没有把加速说成撤销原交易，也没有把 base fee 说成支付给验证者。
