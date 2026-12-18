# 第 3 章 OpenZeppelin 与标准代币 · 练习题参考答案

## 概念题

1. 标准首先是一份接口与行为契约：它规定函数签名、状态语义、必须发出的核心事件以及常见失败预期。钱包、DEX、索引器和其他合约依赖共同约定协作，所以只对齐函数名而行为不符，会破坏组合。
2. OpenZeppelin 复用了经过大量项目验证的余额账本、额度扣减、检查顺序、事件语义、权限和升级边界，降低重复造轮子出错的概率。它让团队把精力放在铸造权、扩展语义和业务权限上，但并不免除审计。
3. 因为标准实现内置了调用方依赖的关键假设，错误 override、hook 或额外状态会改变转账到账量、事件、可转移性或失败路径。风险从“没写标准逻辑”转移到了“悄悄改坏标准语义”，集成方更难发现。
4. 最该警惕改变标准假设的扩展：转账实际到账少于 amount、返回 `false` 或没有返回值、漏发或篡改核心事件、可暂停或黑名单、重入回调、无限授权与版本差异。尽量把扩展放到外层 Vault 或 Adapter，确需改语义就明确声明非标准并测试关键集成。

## 分析题

1. 团队因“更懂”而手写完整 ERC20，工程上可能付出以下代价：
   - 容易漏掉零地址检查、余额与额度边界、事件触发、授权扣减、返回值兼容等细节；
   - 安全审查与测试成本显著增加，与钱包、DEX 和 `SafeERC20` 的兼容性要靠反复踩坑验证；
   - 除非是教学或确有特殊约束，应基于 OpenZeppelin 实现，并把精力放在自有权限与扩展边界上。
2. 改坏核心事件语义很危险，因为事件是外部重建状态的依据：
   - 钱包和索引器依赖 `Transfer` 与 `Approval` 还原余额和授权历史，缺失或错发会让页面与日志不一致；
   - DEX、桥和账本可能根据日志入账，造成实际状态与外部认知分叉；
   - 这种问题通常要跨合约、跨系统修复，迁移成本远高于合约内部改动。
3. 错误 override 有时比从零写更隐蔽：
   - 合约仍继承标准类并暴露相同 ABI，审查者容易因为“用了 OpenZeppelin”而放松警惕；
   - 风险集中在少量 override、hook、额外状态和初始化权限中，正常路径测试未必覆盖；
   - 标准库更新或版本差异还可能改变错误、构造函数与钩子行为，因此必须锁定版本并测试所有扩展点。

## 代码题

1. 思路：以 OpenZeppelin 5.x 为例使用 `ERC20`，在构造时向金库地址铸造初始供应量；实际项目以锁定版本为准。
   ```solidity
   import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

   contract CourseCredit is ERC20 {
       constructor(address treasury) ERC20("Course Credit", "CC") {
           _mint(treasury, 1_000_000 ether);
       }
   }
   ```
2. 思路：叠加 `Ownable` 与受权限保护的 `mint`，作为简单铸造扩展。
   ```solidity
   import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

   contract MintableCredit is CourseCredit, Ownable {
       constructor(address treasury) CourseCredit(treasury) Ownable(msg.sender) {}
       function mint(address to, uint256 amount) external onlyOwner {
           _mint(to, amount);
       }
   }
   ```
   风险点在权限扩展：owner 可无限增发，单一私钥泄露会稀释所有持有者；生产环境应考虑 `AccessControl`、供应上限、多签或 timelock，并明确是否允许放弃铸造权。
3. 思路：一页对比笔记至少覆盖以下维度，并注明依赖版本。
   - 状态结构：手写版是否有 `balances`、`allowances`、`totalSupply`，以及是否保持一致性与零地址处理；
   - 事件：是否在铸造、销毁、转账与授权的每条路径上按标准发出事件；
   - 权限与扩展：铸造或暂停由谁控制，扩展是否改变标准语义，升级版是否使用对应模块；
   - 工程判断：OpenZeppelin 版减少了哪些边界工作，自己的权限与扩展还需要补哪些测试。

## 实践验收清单

- [ ] 自己手写的最小代币或 NFT 合约可编译，核心转账与查询路径可运行。
- [ ] OpenZeppelin 版本实现可编译，依赖版本已锁定并记录。
- [ ] 两版代码的结构差异已写入对比表，覆盖状态、事件、权限和可扩展性四列。
- [ ] 至少识别出三个原本容易漏掉的边界，例如零地址、额度扣减、事件语义或返回值兼容。
- [ ] 能解释 `allowance` 的授予、消费与撤销语义，并说明无限授权的风险。
- [ ] 扩展入口有明确权限和风险说明，没有在未说明的情况下改变标准语义。
- [ ] 工程判断复盘写清哪些逻辑应留在标准实现，哪些应放到外层业务合约。
