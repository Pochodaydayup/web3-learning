# 可运行 Foundry 实验代码

这套代码是中文 Web3 学习书的链上实验配套目录，目标是把书中的关键概念落到可编译、可断言、可调试的最小合约里。六个合约都刻意保持单文件、少依赖、短实现，方便逐行阅读和改写；所有内容仅用于学习，不能直接作为生产代码使用。

## 为什么配这套代码

只读概念很容易产生「看懂了」的错觉。把存款、授权、多签执行、奖励分发、恒定乘积兑换、抵押借贷和清算写成合约，再用 Forge 测试验证成功路径、失败路径与随机输入，才能看清状态如何变化、边界在哪里、哪些假设在真实协议中会失效。

这套实验覆盖三条主线：

- Solidity 状态、事件、错误、CEI 与安全边界；
- Foundry 的测试、fuzz、部署脚本与可复现依赖；
- DeFi 基础积木：质押奖励、AMM、借贷、清算与预言机价格依赖。

## 对应书中章节

表中的链接对应 `book/` 下真实存在的章节目录，即 VitePress 站点路径。

| 文件 | 核心观察点 | 对应章节 |
|---|---|---|
| `Bank.sol` | 余额账本、事件与自定义错误、CEI、`call` 转账与重入窗口 | [卷二第 1 章](/part-2-solidity/chapter-01-solidity-state-foundations/)、[卷二第 2 章](/part-2-solidity/chapter-02-functions-events-and-errors/)、[卷二第 7 章](/part-2-solidity/chapter-07-ether-flow-receive-and-fallback/)、[卷六第 1 章](/part-6-security/chapter-01-security-review-basics/) |
| `SimpleERC20.sol` | 余额表与授权表、`approve` / `transferFrom` 两步语义、标准事件 | [卷二第 3 章](/part-2-solidity/chapter-03-openzeppelin-and-standard-tokens/)、[卷一第 4 章](/part-1-foundations/chapter-04-events-logs-and-indexing/)、[卷九第 2 章](/part-9-protocol-reading/chapter-02-reading-openzeppelin/) |
| `MultiSig.sol` | owner 集合与阈值、`txId` 与 `executed` 防重放、CEI 执行 | [卷二第 5 章](/part-2-solidity/chapter-05-state-machine-thinking/)、[卷六第 2 章](/part-6-security/chapter-02-signatures-replay-and-delegatecall/) |
| `Staking.sol` | 奖励累加器、每用户 checkpoint、时间推进、避免遍历用户 | [卷二第 8 章](/part-2-solidity/chapter-08-iteration-enumeration-and-onchain-data-structures/)、[卷五第 4 章](/part-5-gas/chapter-04-batching-loops-and-complexity/)、[卷八第 7 章](/part-8-defi/chapter-07-vaults-strategies-and-yield/) |
| `MiniAMM.sol` | 恒定乘积、0.3% 手续费、LP 份额、价格影响与滑点 | [卷八第 2 章](/part-8-defi/chapter-02-amm-design/)、[卷九第 3 章](/part-9-protocol-reading/chapter-03-reading-uniswap-v2/)、[卷六第 3 章](/part-6-security/chapter-03-oracle-flash-loan-and-mev/) |
| `MiniLending.sol` | 超额抵押、LTV、健康因子、清算、预言机价格依赖 | [卷八第 3 章](/part-8-defi/chapter-03-lending-collateral-and-liquidation/)、[卷八第 4 章](/part-8-defi/chapter-04-oracle-twap-and-manipulation/)、[卷六第 3 章](/part-6-security/chapter-03-oracle-flash-loan-and-mev/)、[卷九第 4 章](/part-9-protocol-reading/chapter-04-reading-aave/) |
| `test/`、`script/` | Forge 工作流、fuzz、部署脚本与依赖复现 | [卷三第 1 章](/part-3-foundry/chapter-01-foundry-engineering-workflow/)、[卷三第 2 章](/part-3-foundry/chapter-02-testing-fuzz-and-fork/)、[卷三第 3 章](/part-3-foundry/chapter-03-scripts-deploy-and-verify/)、[卷三第 7 章](/part-3-foundry/chapter-07-dependencies-and-reproducible-environments/) |

## 目录结构

```text
code/
├── README.md
└── contracts-lab/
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

## 本地运行

### 1. 安装 Foundry

按 [Foundry 官方安装文档](https://book.getfoundry.sh/getting-started/installation) 安装 `forge`、`anvil`、`cast` 等工具。常见方式是：

```bash
curl -L https://foundry.paradigm.xyz | bash
foundryup
```

安装后可用 `forge --version` 确认命令可用。

### 2. 安装 forge-std

`remappings.txt` 已把 `forge-std/` 映射到 `lib/forge-std/src/`，项目只依赖 `forge-std`，不依赖 OpenZeppelin。

```bash
cd code/contracts-lab
forge install foundry-rs/forge-std
```

如果当前仓库有未提交改动，导致 `forge install` 拒绝执行，也可以手动准备依赖目录：

```bash
mkdir -p lib
git clone https://github.com/foundry-rs/forge-std lib/forge-std
```

也可以从其他方式取得 `forge-std` 后放到 `lib/forge-std`。遇到版本或依赖问题，以 Foundry 官方文档和对应版本的 `forge-std` 说明为准。

### 3. 编译与测试

```bash
forge build
forge test -vv
```

常用排查命令：

```bash
forge test --match-test testFuzz -vvv
forge test --match-contract BankTest -vvvv
forge test --match-path test/MiniLending.t.sol -vvvv
```

项目配置在 `foundry.toml` 中锁定 `solc_version = "0.8.24"`，开启 optimizer，目标 EVM 版本为 `cancun`。如果本地 Foundry 需要自动下载编译器，保持网络可用即可。

### 4. 运行部署脚本（可选）

`script/Deploy.s.sol` 是最小部署示例，会部署 `Bank` 和一枚 `SimpleERC20`。先在另一个终端启动本地测试链：

```bash
anvil
```

再在 `code/contracts-lab` 目录执行：

```bash
PRIVATE_KEY=0x... forge script script/Deploy.s.sol:DeployScript \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast
```

把 `0x...` 替换成本地测试链或临时测试账户的私钥；不要使用持有真实资产的私钥。

## 验证状态说明

本次交付环境没有安装 `forge` / `solc`，因此本目录代码未在本环境编译或执行测试。请在本地按上面的命令运行 `forge build` 与 `forge test -vv` 验证；若出现编译器版本、依赖或 Foundry API 差异，以 Foundry 官方文档为准修正并重新运行。

## 安全边界与教学简化

这些合约只覆盖书中概念的最小骨架，明确不包含生产协议需要的完整防护与治理机制：

- `Bank` 不处理强制转入 ETH、利息、权限、暂停或正式的重入锁，只用 CEI 展示提款顺序的保护作用。
- `SimpleERC20` 是手写教学版，没有公开铸造、销毁、`permit`、黑名单、暂停或升级能力，也不应替代经过审计的标准库实现。
- `MultiSig` 的 owner 集合在部署后固定，没有增加或移除 owner 的流程，也没有跨链域分离；`txId` 与 `executed` 只解决本合约内的重复执行问题。
- `Staking` 使用 `block.timestamp` 线性分发固定速率奖励，没有锁仓、罚没、紧急提取或奖励资金偿付检查；精度和舍入误差也需要在真实系统中额外处理。
- `MiniAMM` 只接受标准 ERC20 风格代币，没有重入锁、协议手续费、闪电兑换、TWAP 或手续费代币兼容；简化的 LP 记账不适合直接托管真实资产。
- `MiniLending` 没有利息累计、抵押品主动提取、清算系数、坏账处理与预言机新鲜度检查；它直接依赖注入的 `PriceOracle`，用来说明价格依赖风险，而不是提供安全的预言机方案。

**综上，本项目只用于学习与实验，不能作为生产代码使用，也未经过安全审计。**
