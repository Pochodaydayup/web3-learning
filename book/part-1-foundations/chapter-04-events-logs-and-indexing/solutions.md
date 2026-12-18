# 第 4 章 Event、Log 与链下索引 · 练习题参考答案

## 概念题

1. 状态是当前快照，保存在 storage 中，可被合约读取、覆盖并参与后续判断；事件是执行时产生的变化记录，写在 receipt 的 logs 里，只回答“发生过什么”，不进入状态树。
2. receipt 是包含 `status`、`gasUsed` 和 `logs` 的执行结果摘要；log 是 receipt 中的一条日志对象，含 `address`、`topics`、`data` 与区块定位；topic 是日志中的 32 字节检索槽，`topics[0]` 通常是事件签名哈希；`indexed` 决定参数放入 topics 还是 data，便于过滤但会增加 gas，动态类型放入时只保存哈希。
3. 因为日志不属于状态树，EVM 没有读取历史日志的指令。合约要判断某个事实，只能读取当前 storage 或调用其他合约的 `view` 函数；历史日志只供链下查询。
4. 因为事件可能漏发、在升级后改变签名，索引器可能延迟、重启或漏扫，短期重组可能让日志消失，订阅还可能重复推送。若只按事件更新关键余额或仓位，页面会长期漂移；应以事件提速、以状态回读收敛。

## 分析题

1. 只把积分写入 event，会在链上和链下同时失效：
   - 链上：后续函数读不到历史 event，无法验证积分余额、领取资格或防止重复领取，其他合约也不能引用这份积分；
   - 链下：事件不保证完整，索引器漏扫、重组或解析错误都会让积分缺失，而且任何合约都能发出同名日志；
   - 修正：积分主状态必须写入 storage，事件只作为变化记录和查询线索。
2. 前端只依赖事件时，UI 与真实仓位不同步可能来自：
   - 收到的是未达确认数的区块日志，随后发生重组；
   - 页面断线漏掉事件，或索引器落后、尚未追到确认高度；
   - 重复推送未按 `(txHash, logIndex)` 去重，或事件地址、topic 过滤不一致；
   - 改进方式：显示索引同步高度、按确认数推进、断线后补拉，并在关键仓位变化后直接读取合约状态核对。
3. 因为 ERC20 最常用的查询是“某地址作为发送方或接收方的转账记录”：
   - 把 `from`、`to` 设为 `indexed` 后可以直接作为 topic 过滤，效率和可用性最高；
   - `value` 通常只用于展示和汇总，不需要按数值过滤，放在 data 中更省 topic 成本；
   - 地址是定长类型，可从 topic 还原，不存在动态类型只存哈希的问题。

## 代码题

1. 思路：选标准 ERC20 合约，列出最常被消费的三个事件并对应到具体系统。
   - `Transfer(address indexed from, address indexed to, uint256 value)`：供钱包刷新余额、区块浏览器展示历史、索引器构建持币与流水视图。
   - `Approval(address indexed owner, address indexed spender, uint256 value)`：供钱包、授权管理页面和安全监控追踪 allowance 变化。
   - `OwnershipTransferred(address indexed previousOwner, address indexed newOwner)`（若合约使用 `Ownable`）：供治理面板、监控和审计系统追踪管理权迁移。
2. 思路：打开任一已确认交易的 receipt，按顺序标记三个字段：
   - `status` 表示执行成功还是回滚，是判断交易是否生效的第一入口；
   - `gasUsed` 表示实际消耗的 gas，用于和 `gasLimit` 对比及算费；
   - `logs` 是执行成功时保留的事件列表，每条含 `address`、`topics`、`data`，供前端或索引器解码；若交易回滚，`status = 0` 且 logs 为空。
3. 思路：同时覆盖状态变化、历史追踪、过滤和运营配置，主状态仍由 mapping 保存。
   ```solidity
   event Staked(address indexed user, uint256 indexed poolId, uint256 amount, uint256 shares);
   event Unstaked(address indexed user, uint256 indexed poolId, uint256 amount, uint256 shares);
   event RewardClaimed(address indexed user, uint256 indexed poolId, uint256 reward);
   event RewardRateUpdated(uint256 indexed poolId, uint256 oldRate, uint256 newRate);
   ```
   `user` 与 `poolId` 作为高频过滤字段；`amount`、`shares`、`reward` 放 data 供解码；`RewardRateUpdated` 服务配置审计和离线重算，`Staked` 与 `Unstaked` 服务索引器重建历史，`RewardClaimed` 服务前端通知与对账。

## 实践验收清单

- [ ] 状态与事件映射表列出了合约的关键状态变量、对应事件以及各自消费方。
- [ ] 真实交易分析笔记写明了调用函数、被修改的状态和发出的日志。
- [ ] 区分了只存在于状态里的信息与主要通过事件广播的信息。
- [ ] 至少检查了一条日志的 `address`、`topics[0]`、`indexed` 参数和 `data` 编码。
- [ ] 说明若索引器漏掉该事件，如何通过回读主状态重新校准。
- [ ] 指出至少一个只按 topic 过滤而不限定合约地址的风险。
- [ ] 总结明确把事件定位为链下通知与历史线索，而不是关键状态或最终真相。
