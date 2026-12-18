# 第 1 章 交易心智模型 · 练习题参考答案

## 概念题

1. 签名只证明用户对这份交易对象作了密码学确认。它之后还要经过广播、交易池、打包和 EVM 执行，任一环节都可能失败、被替换或回滚，所以签名不等于链上成功。
2. `view` 调用是节点本地按某个区块快照进行的只读模拟，不广播、不持久化状态、不写日志，也不消耗真实 gas。真实交易则要经过签名、广播、打包和 EVM 执行，并承担实际费用。
3. event 是执行成功时写入 receipt 的日志，负责通知链下和保留变化记录。它不在状态树中，合约读不到，也可能漏发、延迟或被重组，因此不能替代 storage 中的主状态。
4. calldata 是按 ABI 编码的只读调用输入，前 4 字节选择器决定调用哪个函数，后续字节是参数。它把前端意图转换成 EVM 可解码、可执行的数据。

## 分析题

1. 按生命周期可从六层排查：
   - 签名/广播层：钱包未广播、链选错、RPC 拒绝或节点未传播；
   - 打包层：手续费过低、网络拥堵，或交易长期留在交易池；
   - 排序层：前序 nonce 卡住，后序交易只能排队，或同 nonce 被替换、取消；
   - 执行层：交易已经打包但执行回滚，页面未正确展示失败；
   - 查询层：已上链但 RPC 落后、未拉 receipt 或轮询逻辑失效；
   - 消费层：链上已成功，但索引器、事件监听或前端缓存未更新。
2. 问题通常是把事件当成了主状态：
   - 页面收到 `Deposit` 后直接本地加余额，没有回读 `balances`；
   - 没有确认数、去重和回滚机制，重复推送会多加，重组会让已加余额失效；
   - 只按 topic 监听、不校验合约地址时，还可能被同名事件误导；
   - 正确做法是事件只作刷新触发器，收到 receipt 后按 `status` 与确认数回读主状态，并按 `(txHash, logIndex)` 去重。
3. 两层成功不是同一件事：
   - RPC 层成功指 HTTP/JSON-RPC 请求正常返回，例如 `eth_sendRawTransaction` 返回哈希，或 `eth_getTransactionReceipt` 返回一份 `status = 0` 的回执；
   - EVM 层成功指交易被打包且执行没有回滚，即 `status = 1`，同时业务状态和事件符合预期；
   - RPC 成功只说明节点受理或返回了数据，不能证明执行成功，更不能证明业务目标已达成。

## 代码题

1. 思路：先编码 calldata，再发送并等待 receipt，分别打印输入、哈希、状态和实际 gas。
   ```ts
   import { encodeFunctionData, parseEther } from "viem";

   const data = encodeFunctionData({
     abi: bankAbi,
     functionName: "deposit",
     args: [parseEther("1")],
   });
   const hash = await walletClient.sendTransaction({ to: bankAddress, data });
   const receipt = await publicClient.waitForTransactionReceipt({ hash });

   console.log({ data, hash, status: receipt.status, gasUsed: receipt.gasUsed });
   ```
2. 思路：用带载荷的联合类型表达阶段，避免多个布尔值出现非法组合。
   ```ts
   type TxState =
     | { phase: "idle" }
     | { phase: "awaiting_signature" }
     | { phase: "broadcasted"; hash: `0x${string}`; nonce: number }
     | { phase: "confirmed"; hash: `0x${string}`; blockNumber: bigint }
     | { phase: "failed"; hash?: `0x${string}`; reason: string };
   ```
3. 开放题可按以下步骤验收：
   - 在区块浏览器打开测试网交易，记录 `chainId`、`to`、`value`、`data`；
   - 取 `data` 前 4 字节对照 ABI 找出函数，再解码其余参数；
   - 核对区块号、`status`、`gasUsed` 与 `logs`，并重新读取合约状态。
   - 示例说明：前端把参数编码成 calldata，钱包签名并广播；打包者选中交易后 EVM 执行 `deposit`，更新 storage 并发出事件；最后前端读取 receipt 并回读余额确认结果。

## 实践验收清单

- [ ] 保存了交易哈希或区块浏览器截图，并能看到所在链与区块号。
- [ ] 记录了交易对象的 `to`、`data`、`value`、`chainId` 四个关键字段。
- [ ] 复盘文档按输入、签名、广播、等待、打包执行、receipt、状态确认七个阶段展开。
- [ ] 在区块浏览器中核对了成功或失败状态、`gasUsed` 与发出的 logs。
- [ ] 交易确认后回读了主状态，并用新读数证明链上数据确实变化。
- [ ] 明确区分了“已广播 / 有哈希”和“已执行成功”，并说明两者之间隔着哪些环节。
- [ ] 若交易失败，能说明哪些状态会回滚、哪些成本仍会保留。
