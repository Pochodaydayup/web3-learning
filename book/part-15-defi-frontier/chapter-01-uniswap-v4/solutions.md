# 第 1 章练习题参考答案

## 概念题

1. 部署成本上，V4 不再为每个池子部署独立合约，所有池子共享一个 `PoolManager`，开池只需初始化状态并计算 `PoolId`。查询方式上，池子没有独立地址，需要用包含 `hooks`、`tickSpacing` 等字段的 `PoolKey` 计算 `PoolId` 再查询。信任边界上，所有池子共享核心代码与资产托管，单个池子的额外信任主要来自它挂载的 Hook；Hook 越可升级、权限越大，该池子的信任边界就越大。
2. `PoolKey` 是描述池子的结构体，通常包含 `currency0`、`currency1`、`fee`、`tickSpacing`、`hooks`；`PoolId` 是 `keccak256(abi.encode(poolKey))`。两个池子即使代币对和费率相同，只要 `tickSpacing` 或 `hooks` 不同就是不同池子，所以只凭 token0、token1、fee 不能唯一确定池子。
3. 权限位是 Hook 地址低位编码的声明，PoolManager 在初始化时校验地址声明的权限与 Hook 实际实现的回调是否匹配，避免声明错回调或误挂 Hook。它不保证 Hook 安全：只做接口匹配检查，不检查业务逻辑、升级权限、重入、乱收费或扣留资金；安全性仍靠审计、不可升级设计、权限时间锁和调用方审查。
4. delta 表示同一个 `unlock` 窗口内每个地址／币种的应收应付净额。操作只更新池子状态和 delta，不立即转账；回调结束时若某币种 delta 不为零，说明资产没有结清（少付或多取），PoolManager 必须 revert，否则池子会损失资产。归零校验是 Flash Accounting 的核心不变量。

## 分析题

1. 可能原因：V4 没有按 V3 的 Factory `getPool` 模型提供独立池地址；查询漏了 `hooks` 或 `tickSpacing`；拿到的是旧 V3 部署地址；池子尚未初始化。修复：确认目标链 PoolManager 地址；从官方文档、索引器或链上事件收集完整 `PoolKey`；本地复算 `PoolId` 与链上状态比对；自动发现改为事件索引加配置表。
2. 可能原因：`beforeSwap` 返回了费率覆盖值或 `BeforeSwapDelta`，实际成交价和费用不再等于 `PoolKey.fee` 与 V3 公式；Hook 拒单或把部分成交转给自己；前端传入的 `hookData` 与执行时不一致；读到了过期流动性状态。调整：改用与目标 PoolManager／Hook 兼容的 Quoter 做 `eth_call` 模拟，带上完整 `PoolKey`、`hookData` 与当前状态；展示基础费率与实际费率；设置滑点保护并记录报价来源。
3. `CurrencyNotSettled` 说明回调结束时仍有 delta 不为零。依次检查：swap 后哪些币种出现正负 delta；欠池子的币种是否调用了 `settle`／`settleFor` 且金额足够；应收币种是否只 `take` 了不超过 delta 的数量；原生 ETH 是否用 `value` 结算；非标准 ERC-20 是否先 `sync` 再转账再 `settle`。常见修复：按“先 settle 欠款、再 take 应收”的顺序结清，并在测试中加断言确认所有币种 delta 为零。
4. 可能是应收 USDC 被记成了 PoolManager 内部的 ERC-6909 claim，而不是转入钱包，所以交易成功但 ERC-20 `balanceOf` 不变。前端应同时读取钱包 ERC-20 余额与 PoolManager 的 ERC-6909 claim 余额，合并展示并提供“提取到钱包”的操作；若为路由行为，应在确认页说明结算方式与提取步骤。

## 代码题

1. 可接受的类型与计算：

```ts
import { encodeAbiParameters, keccak256, parseAbiParameters } from "viem";
type PoolKey = { currency0: `0x${string}`; currency1: `0x${string}`; fee: number; tickSpacing: number; hooks: `0x${string}` };
const getPoolId = (key: PoolKey) => keccak256(encodeAbiParameters(parseAbiParameters("address,address,uint24,int24,address"), [key.currency0, key.currency1, key.fee, key.tickSpacing, key.hooks]));
```

2. 回调骨架（伪代码，接口以 v4-core 为准）：

```solidity
function unlockCallback(bytes calldata data) external returns (bytes memory) {
    require(msg.sender == address(poolManager)); // 回调里 msg.sender 是 PoolManager，收款人必须从 data 传入
    (PoolKey memory key, uint256 amountIn, address recipient) = abi.decode(data, (PoolKey, uint256, address));
    BalanceDelta delta = poolManager.swap(key, SwapParams({zeroForOne: true, amountSpecified: -int256(amountIn), sqrtPriceLimitX96: MIN_SQRT_PRICE + 1}), "");
    poolManager.settle{value: amountIn}();                         // currency0 为原生 ETH
    poolManager.take(key.currency1, recipient, uint256(int256(delta.amount1())));
    return ""; // unlock 结束时 PoolManager 校验全部 delta 归零，非零则 revert
}
```

3. 检查函数示例：

```ts
type HookRisk = { upgradeable: boolean; audited: boolean; chargesFee: boolean; permissions: string[] };
function scoreHookRisk(h: HookRisk) {
  const reasons: string[] = [];
  if (h.upgradeable) reasons.push("Hook 可升级，规则可能被随时替换");
  if (!h.audited) reasons.push("缺少公开审计报告");
  if (h.chargesFee) reasons.push("Hook 可能额外收费，报价需模拟");
  if (h.permissions.some((p) => p === "beforeSwap" || p === "beforeAddLiquidity")) reasons.push("Hook 能干预 swap 或流动性行为");
  const level = h.upgradeable && !h.audited ? "high" : reasons.length >= 2 ? "medium" : "low";
  return { level, reasons };
}
```

## 实践验收清单

- [ ] 本地测试覆盖池子初始化、加流动性、带 Hook 的 swap、结算失败回滚和 ERC-6909 claim 五条路径。
- [ ] 测试中打印并核对 `PoolKey`、`PoolId`、Hook 地址与权限位。
- [ ] 负向测试能稳定复现 `CurrencyNotSettled` 或同类结算错误。
- [ ] 记录原生 ETH 路径与 ERC-20 路径的差异，并解释 `value` 的用法。
- [ ] 记录至少三次 swap 的 gas 与代币转账次数，并说明与 V3 的差异原因。
- [ ] 配置说明标注了官方地址来源、核对日期和目标链。
