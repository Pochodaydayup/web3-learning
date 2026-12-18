# 安全事件复盘库

安全不是背下来的漏洞名词，而是看得懂真实系统在哪里失守。这个复盘库把区块链历史上已经发生、被公开分析过的安全事件整理成一套可以按图索骥的阅读材料：每个案例都从系统结构讲起，沿着资金和调用链还原事故，再落回本书的安全概念，最后给出今天写代码时可以直接使用的检查清单。

## 为什么用真实案例学安全

- **漏洞不是孤立的技巧，而是假设失效。** 单看「重入」「权限」「预言机」这些词，很容易停在定义层面；放进真实事故里，你才会看到「哪个函数先做了什么、在哪个瞬间控制权被交了出去、哪条不变量被打破」。
- **真实事故会暴露组合风险。** 闪电贷、DEX 现货价格、可升级代理、跨链验证，单拎出来都像正常设计；它们组合在一起时，才会产生「一笔交易搬空一个协议」的结果。
- **你读过的事件，会成为审查时的直觉。** 看过 The DAO 的「先转账后清零」、Parity 的「未初始化库合约」、Harvest 的「份额价格被扭曲」，以后再遇到相似结构，你会更快停下来问一句：这里是不是也有同样的问题？
- **案例是防御材料，不是攻击教程。** 我们只讲清逻辑缺陷和工程修复，不提供可直接执行的攻击代码。

## 怎么读每个案例

每个案例都按同一条主线展开，建议按顺序读：

1. **背景与系统结构**：协议在做什么、涉及哪些合约与状态、资金怎么流动。先建立简化模型，不要一上来就陷进源码细节。
2. **攻击步骤**：按时间线看每一步的状态变化，以及攻击者为什么能走到下一步。重点看「哪一步把控制权或价格交给了外部」。
3. **根因分析**：把事故还原成本书的安全概念——重入、权限、初始化、签名验证、价格依赖、治理与闪电贷、会计逻辑等——并明确指出「哪个假设失效了」。
4. **修复与教训**：当时怎么止损、后来怎么修，以及今天重新设计时的常见修复方向与工程检查清单。
5. **对应章节**：回到本书相关章节精读，把案例里的直觉和章节里的方法对应起来。
6. **思考题**：带着问题回看案例或动手写测试；能自己讲清楚，比记住结论更重要。

> 阅读提醒：本库所有内容仅用于防御、审计与工程学习。**请不要执行任何攻击代码**，也不要尝试在真实网络上复现攻击；需要动手练习时，请在本地 Fork 测试或测试网环境中进行，并遵守所在地法律法规。

## 案例总表

| 编号 | 事件 | 年份 | 攻击类型 | 涉及金额量级 | 对应章节 |
|---|---|---|---|---|---|
| [01](./01-the-dao-2016) | The DAO | 2016 | 重入（先转账后记账） | 约 360 万 ETH（约 6000 万美元） | 卷六·1；卷四·2 |
| [02](./02-parity-multisig-2017) | Parity 多签钱包 | 2017 | 未受保护的初始化、库合约自毁 | 约 15 万 ETH 被盗；约 51.3 万 ETH 被冻结 | 卷六·4；卷六·2 |
| [03](./03-bzx-2020) | bZx | 2020 | 闪电贷 + 价格／流动性操纵 | 两起合计约 100 万美元 | 卷六·3；卷八·4 |
| [04](./04-harvest-finance-2020) | Harvest Finance | 2020 | 闪电贷 + Vault 份额定价操纵 | 约 2400 万美元 | 卷六·3；卷八·4；卷八·7 |
| [05](./05-cream-finance-2021) | Cream Finance | 2021 | 闪电贷 + 预言机操纵（及重入等） | 多次事件合计约 1.9 亿美元 | 卷六·3；卷八·3 |
| [06](./06-poly-network-2021) | Poly Network | 2021 | 跨链消息与权限边界缺陷 | 约 6.11 亿美元（大部分后来归还） | 卷六·2；卷七·7；卷十三·4 |
| [07](./07-compound-2021) | Compound | 2021 | 奖励分发会计／逻辑错误 | 约 28 万枚 COMP（约 8000 万美元） | 卷六·7；卷八·3 |
| [08](./08-wormhole-2022) | Wormhole | 2022 | 跨链签名验证／账户校验缺失 | 约 12 万枚 wETH（约 3.2 亿美元） | 卷六·2；卷七·7；卷十三·4 |
| [09](./09-ronin-bridge-2022) | Ronin Bridge | 2022 | 验证者私钥泄露、权限控制失效 | 约 6.24 亿美元 | 卷六·6；卷六·1；卷十三·4 |
| [10](./10-nomad-bridge-2022) | Nomad Bridge | 2022 | 跨链消息验证缺陷 | 约 1.9 亿美元 | 卷六·2；卷六·1；卷十三·4 |
| [11](./11-beanstalk-2022) | Beanstalk | 2022 | 闪电贷 + 治理攻击 | 约 1.8 亿美元 | 卷六·3；卷六·7 |
| [12](./12-mango-markets-2022) | Mango Markets | 2022 | 预言机／价格操纵 + 保证金机制 | 约 1.1 亿美元 | 卷六·3；卷八·4；卷八·8 |
| [13](./13-ust-terra-2022) | UST / Terra | 2022 | 算法稳定币脱锚、挤兑与系统性风险 | 数百亿美元级（生态市值蒸发） | 卷八·6；卷六·3 |
| [14](./14-euler-finance-2023) | Euler Finance | 2023 | 闪电贷 + 会计／清算逻辑漏洞 | 约 1.97 亿美元 | 卷六·3；卷八·3；卷六·7 |
| [15](./15-curve-vyper-2023) | Curve / Vyper | 2023 | 重入（编译器重入锁失效） | 约 6000 万美元（多池合计） | 卷六·1；卷六·5；卷三·7 |

> 说明：表中金额均为公开报道中的常见口径，按量级取近似值，不作为精确账目引用；「对应章节」为阅读主线，每个案例页内还有更完整的章节链接。

## 怎样使用这张表

- 第一次读：从 01 按编号往后读，先看早期基础漏洞，再看 DeFi 组合攻击与跨链桥事故。
- 带着主题读：按「攻击类型」挑案例。例如想理解价格操纵，可以连读 03、04、05、12、14；想理解权限与初始化，可以连读 02、06、08、09、10。
- 对照章节读：读完卷六某章后，回来看表中对应案例，把概念放回真实系统。

## 案例文件

- [01 The DAO（2016）](./01-the-dao-2016)
- [02 Parity 多签钱包（2017）](./02-parity-multisig-2017)
- [03 bZx（2020）](./03-bzx-2020)
- [04 Harvest Finance（2020）](./04-harvest-finance-2020)
- [05 Cream Finance（2021）](./05-cream-finance-2021)
- [06 Poly Network（2021）](./06-poly-network-2021)
- [07 Compound（2021）](./07-compound-2021)
- [08 Wormhole（2022）](./08-wormhole-2022)
- [09 Ronin Bridge（2022）](./09-ronin-bridge-2022)
- [10 Nomad Bridge（2022）](./10-nomad-bridge-2022)
- [11 Beanstalk（2022）](./11-beanstalk-2022)
- [12 Mango Markets（2022）](./12-mango-markets-2022)
- [13 UST / Terra（2022）](./13-ust-terra-2022)
- [14 Euler Finance（2023）](./14-euler-finance-2023)
- [15 Curve / Vyper（2023）](./15-curve-vyper-2023)

## 章节简写对照

表中「卷 X·Y」的完整链接如下，方便直接跳转：

- 卷三·7：[第 7 章 依赖管理与可复现环境](/part-3-foundry/chapter-07-dependencies-and-reproducible-environments/)
- 卷四·2：[第 2 章 Opcode 与调用上下文](/part-4-evm/chapter-02-call-context-and-opcodes/)
- 卷六·1：[第 1 章 安全审查基础](/part-6-security/chapter-01-security-review-basics/)
- 卷六·2：[第 2 章 签名、重放与 Delegatecall](/part-6-security/chapter-02-signatures-replay-and-delegatecall/)
- 卷六·3：[第 3 章 Oracle、Flash Loan 与 MEV 风险](/part-6-security/chapter-03-oracle-flash-loan-and-mev/)
- 卷六·4：[第 4 章 升级、代理与初始化风险](/part-6-security/chapter-04-upgrade-proxy-and-init-risks/)
- 卷六·5：[第 5 章 安全测试与审计协作](/part-6-security/chapter-05-security-testing-and-audit-collaboration/)
- 卷六·6：[第 6 章 监控、响应与运营安全](/part-6-security/chapter-06-monitoring-response-and-operational-security/)
- 卷六·7：[第 7 章 不变量、威胁建模与形式化思维](/part-6-security/chapter-07-invariants-threat-modeling-and-formal-reasoning/)
- 卷七·7：[第 7 章 Rollup、桥与结算层](/part-7-ethereum-internals/chapter-07-rollups-bridges-and-settlement/)
- 卷八·3：[第 3 章 借贷、抵押与清算](/part-8-defi/chapter-03-lending-collateral-and-liquidation/)
- 卷八·4：[第 4 章 Oracle、TWAP 与价格操纵](/part-8-defi/chapter-04-oracle-twap-and-manipulation/)
- 卷八·6：[第 6 章 稳定币、锚定与系统性风险](/part-8-defi/chapter-06-stablecoins-peg-and-systemic-risk/)
- 卷八·7：[第 7 章 Vault、策略与收益聚合](/part-8-defi/chapter-07-vaults-strategies-and-yield/)
- 卷八·8：[第 8 章 永续合约、杠杆与资金费率](/part-8-defi/chapter-08-perpetuals-leverage-and-funding/)
- 卷十三·4：[第 4 章 桥、提款与跨链消息](/part-13-l2-crosschain/chapter-04-bridges-and-withdrawals/)

## 一句话收尾

读案例不是为了记住「谁被黑了多少钱」，而是为了在自己的代码里，更早地看见那个「先转账、后记账」的瞬间。
