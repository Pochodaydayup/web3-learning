# contracts-lab

`contracts-lab` 是《中文 Web3 学习书》的 Foundry 实验项目。六个合约都使用 Solidity `^0.8.24`，保持单文件、无 OpenZeppelin 依赖，并配有 Forge 测试：每个测试文件都有 `setUp()`、成功路径、使用 `vm.expectRevert` 的失败路径，以及至少一个 `testFuzz_` 开头的 fuzz 测试。

## 目录结构

```text
contracts-lab/
├── foundry.toml
├── README.md
├── remappings.txt
├── src/
│   ├── Bank.sol
│   ├── SimpleERC20.sol
│   ├── MultiSig.sol
│   ├── Staking.sol
│   ├── MiniAMM.sol
│   └── MiniLending.sol
├── script/
│   └── Deploy.s.sol
└── test/
    ├── Bank.t.sol
    ├── SimpleERC20.t.sol
    ├── MultiSig.t.sol
    ├── Staking.t.sol
    ├── MiniAMM.t.sol
    └── MiniLending.t.sol
```

## 合约与测试概览

| 合约 | 主要接口 | 测试覆盖 |
|---|---|---|
| `Bank.sol` | `deposit()`、`withdraw()`、`balanceOf()` | 存取款、零金额、余额不足、重入尝试、转账失败回滚、fuzz 存取 |
| `SimpleERC20.sol` | `transfer()`、`approve()`、`transferFrom()`、`balanceOf()`、`allowance()` | 初始供应、转账、授权与扣减、无限额度、零地址、余额与额度不足、fuzz 转账 |
| `MultiSig.sol` | `submit()`、`approve()`、`execute()`、`getTransaction()` | 阈值执行、非 owner 拒绝、重复确认、未达阈值、重复执行、目标调用失败回滚、fuzz 执行 |
| `Staking.sol` | `stake()`、`withdraw()`、`earned()`、`rewardPerToken()` | 单用户线性奖励、多用户按时间分配、部分提取、零金额、超额提取、fuzz 奖励计算 |
| `MiniAMM.sol` | `addLiquidity()`、`removeLiquidity()`、`swap()`、`getReserves()`、`getAmountOut()` | 初始与后续加池、按比例撤池、兑换与手续费、滑点、无效代币、最小流动性、fuzz 不变量 |
| `MiniLending.sol` | `depositCollateral()`、`borrow()`、`repay()`、`liquidate()`、`healthFactor()` | 抵押借款还款、最高 LTV、清算与清算奖励、健康仓位拒绝、零价格、fuzz 借款额度 |

`MiniLending.t.sol` 中的 `MockOracle` 实现了 `PriceOracle` 接口，用于在测试中注入和修改资产价格；这对应卷八第 3、4 章强调的价格依赖与操纵风险。

## 本地运行

```bash
cd code/contracts-lab
forge install foundry-rs/forge-std
forge build
forge test -vv
```

如果仓库存在未提交修改，`forge install` 可能无法直接执行，可手动把 `forge-std` 放到 `lib/forge-std`，使 `remappings.txt` 中的 `forge-std/=lib/forge-std/src/` 生效。

常用测试命令：

```bash
# 只跑 fuzz 测试
forge test --match-test testFuzz -vvv

# 查看某个合约的详细调用轨迹
forge test --match-contract StakingTest -vvvv

# 只跑某个测试文件
forge test --match-path test/MiniAMM.t.sol -vv
```

部署脚本示例：

```bash
PRIVATE_KEY=0x... forge script script/Deploy.s.sol:DeployScript \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast
```

脚本通过 `vm.envUint("PRIVATE_KEY")` 读取私钥；请把 `0x...` 替换成本地测试私钥，并部署 `Bank` 与初始供应量为 `1_000_000 ether` 的 `SimpleERC20`。只应在本地 Anvil 或测试网络使用测试私钥。

## 设计说明

### Bank

`withdraw` 使用 Checks-Effects-Interactions 顺序：先检查金额与余额，再扣减 `balances` 和 `totalDeposits`，最后用 `call` 转出 ETH。测试里的 `ReenterOnWithdraw` 会在 `receive` 中再次调用 `withdraw`，因为余额已经扣减，第二次调用失败；这比只口头解释「重入窗口」更直观。

### SimpleERC20

`balances` 与 `allowances` 是两张核心账本。`approve` 写入授权，`transferFrom` 先检查授权额度、扣减额度，再调用内部 `_transfer` 更新余额。无限额度 `type(uint256).max` 不扣减，这是常见实现习惯，也带来长期授权风险。

### MultiSig

交易存放在私有数组中，通过 `transactionCount()` 和 `getTransaction()` 读取。每笔交易有递增 `txId`，执行前先把 `executed` 设为 `true`，再发起低级 `call`；目标调用失败会回滚，`executed` 也恢复为 `false`，因此确认记录仍然保留，可以在修复条件后重试。`receive()` 用于接收后续执行所需的 ETH。

### Staking

奖励按 `block.timestamp` 线性累计，速率 `rewardRate` 的单位是 wei/秒。合约不遍历所有用户，而是维护全局 `rewardPerTokenStored`，每个用户记录 `userRewardPerTokenPaid` 与尚未领取的 `rewards`。`stake` 与 `withdraw` 都先通过 `updateReward` 结算到当前时刻，再改变质押余额。由于按整数运算，fuzz 测试用近似断言允许极小的舍入误差。

### MiniAMM

首次加流动性时按 `sqrt(amount0 * amount1)` 铸造 LP 份额，并永久锁定 `MINIMUM_LIQUIDITY`，避免总份额归零；后续按当前储备比例铸造，只拉取实际使用的代币数量。`swap` 使用 `997/1000` 的 0.3% 手续费公式，`amountOutMin` 提供滑点保护，测试验证兑换后储备乘积不小于兑换前。

### MiniLending

合约使用 `MAX_LTV = 75%`、`LIQUIDATION_THRESHOLD = 80%` 和 `LIQUIDATION_BONUS = 5%` 三个常量。`healthFactor` 返回 1e18 精度的数值，低于 `1e18` 时允许清算；无债务时返回 `type(uint256).max`。清算者代还债务后，按债务价值加奖励计算可获得的抵押品，超过借款人剩余抵押品时封顶。该模型刻意保持简单，没有利息、抵押品提取和清算系数等机制。

## 注意事项

- 项目只用于学习与实验，不能用于生产环境，也没有经过安全审计。
- `foundry.toml` 固定 Solidity 版本为 `0.8.24`，并开启 optimizer 与 `cancun` EVM 版本。
- 交付环境未安装 `forge` / `solc`，本次未在本环境编译或运行测试；请在本地执行 `forge build` 与 `forge test -vv` 验证。
- 遇到 Foundry 版本、依赖安装或 API 差异时，以 Foundry 官方文档为准。
