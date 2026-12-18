# 第 8 章 迭代、枚举与链上数据结构 · 练习题参考答案

## 概念题

1. `mapping` 的存储位置由 key 与槽位基址计算得出，它不保存 key 列表、长度或插入顺序。因此只能按已知 key 点查，不能请求全部 key，也没有 `keys()` 或可遍历集合。
2. 要实现枚举，必须额外维护数组或集合以及位置映射，并在新增、删除时同步写入多处状态。读取时可以遍历或分页，但写入 gas 和复杂度明显上升，本质上是用写成本换读能力。
3. event 记录“发生过什么”，适合链下索引、通知和历史流水，但合约读不到且不保证完整；主状态记录“现在是什么”，供合约执行校验和最终确认，二者不能互相替代。
4. 当需求是前端列表、搜索、排序、分页或历史统计，且不参与合约执行判断时，链下事件索引更合理。它还能避免外部用户无限增长数组而把链上结算拖到超过 gas 上限。

## 分析题

1. “展示所有参与过的地址”应先区分用途：
   - 若只用于页面展示、统计和运营，链下索引 `Staked` 或 `Joined` 事件最合适，避免每个用户都写数组和位置映射；
   - 若合约结算必须在链上读取全部参与者，才考虑有界数组或集合，并限制集合规模与增长方式；
   - 更常见的安全做法是改为用户主动 pull 领取，按批处理，避免一次性遍历全员。
2. NFT 每次 mint 写多个辅助结构，问题在于：
   - 数组 push、位置映射、计数等额外 storage 写入会显著抬高单次 mint gas；
   - 集合增长后，遍历或维护成本可能接近甚至超过区块 gas 上限，让 mint 或结算停摆；
   - 若只是分页和持仓展示，应链下按 Transfer 或 mint 事件建立索引，链上只保留 ownerOf、总量与必要上限。
3. 把排行榜完全放在链上维护会付出：
   - 复杂度代价：每次更新都要排序、搬移或重算排名，逻辑难写也难审计；
   - 费用代价：大量 storage 写入和遍历，用户越多越贵，还可能被刷量地址拖到不可执行；
   - 升级代价：排名规则变化需要升级核心合约，而链下索引可按事件重算，升级和回滚更容易。

## 代码题

1. 思路：用数组保存目录，`seen` 负责去重，位置映射支持 O(1) swap-and-pop 删除。
   ```solidity
   pragma solidity ^0.8.24;

   contract UserRegistry {
       mapping(address => bool) public seen;
       address[] public users;
       mapping(address => uint256) private posPlusOne;

       function register() external {
           require(!seen[msg.sender], "exists");
           seen[msg.sender] = true;
           users.push(msg.sender);
           posPlusOne[msg.sender] = users.length;
       }
       function remove(address user) external {
           uint256 pos = posPlusOne[user];
           require(pos != 0, "missing");
           uint256 idx = pos - 1;
           address last = users[users.length - 1];
           users[idx] = last;
           posPlusOne[last] = pos;
           users.pop();
           delete posPlusOne[user];
           seen[user] = false;
       }
   }
   ```
   删除会把最后一个元素搬到空位，**数组顺序会改变**；依赖原始注册顺序或下标分页的查询会错位，需要游标、区块快照或链下索引。实际合约还必须给 `remove` 加权限并限制集合增长，避免无界数组造成 gas 风险。
2. 开放题审查示例：
   - 数据一：所有用户持仓列表只用于前端展示，却保存在链上数组；改为保留 `balanceOf` 主状态，用 `Transfer` 事件在链下聚合列表。
   - 数据二：排行榜和历史操作记录放在 storage；改为链下按事件与快照计算，链上只保留余额和必要的执行校验。
3. 思路：Staking 合约可按“主状态、事件、链下查询模型”拆分。
   - 链上主状态：`stakeOf[user]`、`totalStaked`、`rewardDebt[user]`、`claimed[user]`，以及暂停或阶段字段；
   - 事件：`Staked(user, amount)`、`Unstaked(user, amount)`、`RewardClaimed(user, reward)`，`user` 设为 indexed；
   - 链下查询：按事件重建参与名单、历史流水、统计与排行榜，支持分页和筛选；返回结果时附带已同步区块高度，并能与链上主状态核对。

## 实践验收清单

- [ ] 数据结构对比表比较了纯链上可枚举与链上主状态加链下索引两种方案。
- [ ] 对比维度包含写入 gas、删除复杂度、前端查询体验和长期维护成本。
- [ ] 状态字段与索引字段清单明确区分了必须在链上读取的事实和仅用于展示的数据。
- [ ] 说明了数组删除造成顺序变化及对分页、游标的影响。
- [ ] 选择的最终方案给出了基于规模边界、读取方式和失败风险的工程理由。
- [ ] 至少指出一个外部可无限增长的集合可能造成 gas 或可用性风险。
- [ ] 事件索引方案包含重组回滚、同步进度以及与链上主状态对账的处理。
