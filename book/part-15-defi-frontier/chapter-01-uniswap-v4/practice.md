# 第 1 章项目实践

## 实践目标

在本地 Foundry 环境里用 Uniswap v4-core 走通一条最小链路：初始化一个池子、加流动性、挂一个最小 Hook、执行一次 swap 并观察 Flash Accounting 的 settle／take 过程；最后输出一份 V4 池子接入检查清单。

## 操作步骤

1. 新建一个 Foundry 项目，引入官方 `uniswap/v4-core`（以及需要的 `v4-periphery`），锁定 commit 并记录版本。
2. 部署或实例化 `PoolManager`，构造一个 `PoolKey`（例如 ETH／USDC，设置 fee、tickSpacing 与 `hooks` 地址），调用 `initialize` 并打印 `PoolId`。
3. 实现一个最小 Hook：至少覆写 `beforeSwap`，返回一个固定费率覆盖值或记录调用次数；用测试验证权限位与 Hook 地址匹配。
4. 写一个 Router 或测试合约，实现 `unlockCallback`：在回调里完成一次 swap，按顺序调用 `settle`（原生 ETH 用 `value`）与 `take`，并断言解锁结束后没有非零 delta。
5. 增加一个负向测试：故意少 settle 或多 take，确认交易以 `CurrencyNotSettled` 或同类错误回滚。
6. 再测试 ERC-6909 路径：把应收资产留作 claim，读取 claim 余额，再在下一次操作中使用或提取。
7. 记录三次 swap 的 gas 与代币转账次数，和 V3 的单池 swap 做对比，写下差异原因。
8. 对照官方文档和部署表，把目标链的 `PoolManager`、Router、Quoter 地址与核对日期写进配置说明。
9. 选一个主网真实 V4 池子做只读分析：记录它的 `PoolKey`、Hook 地址、权限位、近期 swap 频率与费用，补充到检查清单中。

## 交付物

1. 可运行的 Foundry 测试（至少覆盖：初始化、加流动性、带 Hook 的 swap、负向结算失败、ERC-6909 claim）。
2. 一份 `PoolKey`／`PoolId`／Hook 地址／权限位的配置记录。
3. 一页对比说明：V4 相对 V3 在部署、报价、结算与余额展示上的变化。
4. 一份可直接用于接入评审的 V4 池子检查清单。
5. 一份只读分析记录：所选主流 V4 池子的 PoolKey、Hook 风险评述与数据核对时间。
