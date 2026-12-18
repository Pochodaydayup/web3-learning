# 第 3 章练习题参考答案

## 概念题

1. 总费用通常由两部分组成：
   - L2 执行费：由 L2 gasUsed 和 L2 的 base fee、优先费决定，主要受本地执行与拥堵影响；
   - L1 数据费：由压缩后要发布到 L1 的数据量、发布方式（calldata 或 blob）以及 L1 数据市场价格决定。
   少数链还有附加费或不同的收费结构，以官方文档为准。
2. L2 的 base fee 只调节 L2 本地执行空间，按 L2 区块调整，且各链可能设置下限、采用不同的费用去向；L1 的 base fee 调节主网执行空间，并影响 calldata 成本与 blob 市场情绪。
   把 L1 的 `baseFeePerGas` 当 L2 总价，会忽略 L2 本地执行费和与之独立的 L1 数据费。
3. calldata 是交易输入数据，长期存在于区块历史中，按 L1 执行 gas 计价，贵且与主网交易抢空间；blob 是 EIP-4844 引入的专用数据空间，有独立的 blob gas 与费用市场，按 blob gas 计费，保留时间有限（约 18 天，以规范为准），更适合 Rollup 发布批量数据。
4. EIP-7918 给 blob base fee 设置与执行成本挂钩的下限，避免需求低迷时 blob 价格无限跌到 1 wei，从而稳定数据费底线并减少资源分配扭曲。
   它不意味着 blob 免费：blob 仍按市场供需付费，需求高时价格仍会上涨。

## 分析题

1. 可能原因包括：
   - `estimateGas` 只算了 L2 执行 gas，没有把 L1 数据费算进去；
   - 估算是基于旧的 L1 base fee / blob 价格，发送时价格已经上涨；
   - 实际执行消耗的 gas 超过了估算（例如状态变化、路径分支）；
   - 交易发生了 revert，仍消耗了已执行的 gas；
   - 前端把不同链或不同代币的精度弄混。
2. 收益：合并交易减少一笔交易的固定字段与固定开销（签名、nonce、地址、gas 参数等），在 L1 数据费占主导时通常更明显；EIP-7702 批处理还能减少往返等待。
   代价：合并后的单笔交易 gas 更高、失败时回滚范围更大；授权与委托目标需要额外校验；calldata 中的逐项数据仍然存在，压缩效果取决于编码；部分链对单笔交易有 gas 上限。
3. blob 需求超过目标时，blob base fee 按市场机制上升，L2 的 L1 数据费随之上涨：
   - 用户会感到手续费变贵，尤其是数据占比高的交易；
   - 排序者的数据发布成本上升，可能调整批处理频率或批量大小；
   - 前端应立即刷新 L1 费估算、增加缓冲并在 UI 上说明「费用随 L1 数据市场波动」，避免用过期的低价承诺。
4. 这句话只说对了一半。blob 的保留窗口约为 18 天，足够 Rollup 在这个窗口内完成数据可用性检查、挑战和状态重建；但长期归档、新节点同步历史、以及需要永久可查的数据不能只依赖 blob，需要 L2 节点、归档服务或其他存储方案。
   因此「可以用 blob」不等于「不用考虑长期数据可用性」。

## 代码题

1. 参考步骤：读取交易 receipt，取 `gasUsed` 与 `effectiveGasPrice`，相乘得到 L2 执行费；从 receipt 的 `l1Fee`（OP Stack 常见）或其他 L1 费字段读取 L1 数据费；比例 = `l1Fee / (l2Fee + l1Fee)`。不同链字段名不同，若字段缺失可用链上 oracle 重新估算。
2. 伪代码示例：

```ts
const gas = await publicClient.estimateGas({ account, to, data });
const { maxFeePerGas } = await publicClient.estimateFeesPerGas();
const l2Fee = gas * maxFeePerGas * 110n / 100n; // 10% 缓冲
const l1Fee = await oracle.getL1Fee(data);         // 接口名因链而异
const total = l2Fee + l1Fee;
```

3. 可接受的定义：

```ts
type FeeBreakdown = {
  l2ExecutionFee: bigint;   // gasUsed × effectiveGasPrice
  l1DataFee: bigint;        // oracle 估算或 receipt 的 l1Fee 字段
  totalFee: bigint;         // 两者之和
  estimatedAt: number;      // 估算时的 Unix 时间戳
  sources: {
    gas: "eth_estimateGas";
    l2Fees: "eth_feeHistory" | "estimateFeesPerGas";
    l1Fee: "oracle" | "receipt";
  };
};
```

## 实践验收清单

- [ ] 两笔交易都记录了交易哈希、区块号、`gasUsed`、`effectiveGasPrice` 与 L1 费字段或估算值。
- [ ] 费用拆分表明确写出了公式与字段来源，且 L2 执行费、L1 数据费相加等于总费用。
- [ ] 估算脚本真实调用了目标链的 L1 费接口（或明确说明为何使用 receipt 反推）。
- [ ] 脚本包含缓冲逻辑，并在注释中说明缓冲比例与刷新时机。
- [ ] 对比了不同时间段的两笔同类交易，能解释 L1 数据费波动的原因。
- [ ] 解释了区块浏览器结果与脚本结果是否一致；若不一致，给出了可核查的原因。
- [ ] 结论明确回答了「执行费与 L1 数据费谁占主导」以及对应的优化建议。
