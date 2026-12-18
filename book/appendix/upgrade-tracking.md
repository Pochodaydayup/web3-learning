# EIP 与升级跟踪手册

> 配套页面：[2026 版时效注记](/appendix/version-notes) · [资料索引](/appendix/resources)

## 为什么需要跟踪

以太坊的**心智模型**很稳定：账户状态、EVM 资源模型、gas 账单、安全边界、协议阅读方法，几年内都不会因为一次升级而失效。

但**协议参数和版本**会持续变化：下一个硬分叉叫什么、包含哪些 EIP、blob 的 target 与 max 是多少、Solidity 默认 EVM 版本是哪一版、某个 EIP 是 Draft 还是已经在主网激活、测试网什么时候演练、主流 DeFi 协议教学主线对应哪个版本。这些信息一旦写死在脑子里或旧笔记里，面试和实战都会出现“知识没过期、结论却过时”的尴尬。

这份手册给你一套可重复的核对流程：平时不用追新闻，每个季度扫一眼一手信息源；每年更新一次 [`book/appendix/version-notes.md`](/appendix/version-notes)，把变化写回书里。

## 一手信息源

优先看下面这些一手来源。二手解读可以帮你理解背景，但“是否已纳入、是否已激活、状态是什么”要以 EIP 原文、规范仓库和官方公告为准。

| 来源 | 链接 | 用途 |
|---|---|---|
| EIPs 仓库 | [ethereum/EIPs](https://github.com/ethereum/EIPs) | 看提案原文、frontmatter 与修订历史，确认状态变化 |
| EIP 网站 | [eips.ethereum.org](https://eips.ethereum.org/) | 按编号读排版后的 EIP，快速查看 `status`、`type`、`category`、`requires` |
| execution-specs | [ethereum/execution-specs](https://github.com/ethereum/execution-specs) | 执行层各 fork 的可执行规范，确认某 EIP 在哪个 fork 生效 |
| consensus-specs | [ethereum/consensus-specs](https://github.com/ethereum/consensus-specs) | 共识层规范：epoch、验证者、最终性与 ePBS 等 |
| ethereum.org | [ethereum.org](https://ethereum.org/) | 升级公告、路线图与开发者文档入口 |
| Ethereum Foundation Blog | [blog.ethereum.org](https://blog.ethereum.org/) | 升级公告、路线图更新与研究进展的官方说明 |
| ethereum/pm（ACDE / ACDC） | [ethereum/pm](https://github.com/ethereum/pm) | AllCoreDevs 执行层（ACDE）与共识层（ACDC）会议议程、纪要与决策记录 |
| Solidity 博客 | [soliditylang.org/blog](https://soliditylang.org/blog/) | 编译器发布说明、breaking changes 与 bugfix |
| Foundry Releases | [foundry-rs/foundry releases](https://github.com/foundry-rs/foundry/releases) | forge、cast、anvil 的行为变化与已知问题 |
| OpenZeppelin Releases | [openzeppelin-contracts releases](https://github.com/OpenZeppelin/openzeppelin-contracts/releases) | 合约库版本、安全修复与升级兼容说明 |

读 ACDE / ACDC 的一个小技巧：先看最近一次会议的议程和 summary，再回到对应 EIP 与规范仓库确认最终状态。会议结论代表当时的共识方向，不等于代码已经合并或已经上线。

## 看懂一个 EIP

一个 EIP 文件顶部有一段 frontmatter，决定了它的性质、成熟度和依赖关系：

```yaml
---
eip: 7928
title: Block-Level Access Lists
status: Draft
type: Standards Track
category: Core
requires: 2718, 2929, 2930
---
```

### frontmatter 怎么读

| 字段 | 怎么理解 |
|---|---|
| `status` | 提案处于生命周期的哪个阶段，决定你能不能把它当作实现依据 |
| `type` | `Standards Track` 描述协议或应用标准；`Informational` 提供信息或实践说明；`Meta` 描述流程本身 |
| `category` | 仅 Standards Track 使用：`Core` 改共识或执行层，`Networking` 改网络协议，`Interface` 改接口，`ERC` 是应用层标准 |
| `requires` | 依赖的其他 EIP 编号；读提案前先确认依赖项是否已经 Final 或在同一个 fork 中 |

### status 各阶段

- **Draft**：草案。内容可能大幅修改，不能作为生产实现依据。
- **Review**：作者认为可以评审，邀请更广泛的讨论；仍在变化。
- **Last Call**：最后征求意见（通常约 14 天），没有重大反对就转入 Final。
- **Final**：文本已定稿。对 Core EIP 来说，定稿不等于已上线，还要看它被哪个 fork 激活。
- **Stagnant**：超过六个月没有进展，可能被重新激活为 Draft。
- **Withdrawn**：作者或核心开发者撤回，不再推进。

### 怎么判断它属于哪个 fork

1. 先读 EIP 正文里的 Specification / Activation 部分，看它声明面向哪个升级或是否已激活。
2. 在 [execution-specs](https://github.com/ethereum/execution-specs) 里查 `src/ethereum/forks/` 下的 fork 目录（例如 `osaka`、`bpo1`～`bpo5`、`amsterdam`），看该 EIP 是否出现在对应 fork 的规范中。
3. 在 [ethereum/pm](https://github.com/ethereum/pm) 的 ACDE 议程里查它处于 CFI（Considered for Inclusion）、SFI（Scheduled for Inclusion）还是已经激活。
4. 用 [ethereum.org](https://ethereum.org/) 的升级公告确认测试网和主网的实际激活时间。

要区分四种状态：**EIP 文本是 Final**、**ACDE 决定纳入某 fork**、**在测试网激活**、**在主网激活**，这是四件不同的事。

## 看懂一次硬分叉

### 时间戳与 epoch 怎么看

- **执行层按时间戳激活**：升级配置里通常会给出 `activationTimestamp` 或时间戳字段，区块时间达到该值后节点按新规则执行。
- **共识层按 epoch / slot 激活**：fork 配置里给出 fork version 和 epoch（或 slot）；一个 slot 12 秒，一个 epoch 32 个 slot（约 6.4 分钟）。
- 看时间表时先确认三件事：**哪条链**（Mainnet、Sepolia、Hoodi 等）、**哪一层**（执行层还是共识层）、**单位是什么**（时间戳还是 epoch / slot），并注意通常按 UTC 表达。
- 测试网时间表只是演练；主网时间以客户端正式版本和官方升级公告为准，延期并不罕见。

### BPO 与完整硬分叉

- **完整硬分叉**（如 Pectra、Fusaka、Glamsterdam）同时包含执行层和共识层变更，需要客户端同步升级，经过测试网逐轮验证后再上主网。
- **BPO（Blob Parameter Only，EIP-7892）** 只调整 blob 的 target / max 等参数，不引入新的执行或共识规则，因此可以独立、更频繁地激活，不需要走完整硬分叉流程。
- 判断一个变化是 BPO 还是完整硬分叉，看它是否改变协议规则本身：只改 blob 经济参数的是 BPO；带新 opcode、交易类型或共识字段的是完整硬分叉。

### 测试网顺序

典型演练顺序是先在测试网验证，再按 **Sepolia → Hoodi → Mainnet** 推进。较早的 **Holesky** 在历史上承担过重要演练角色，但测试网本身也有生命周期，可能被弃用或退出；具体以 [ethereum.org](https://ethereum.org/) 与 ACDE 的最新时间表为准。2026 年的 Glamsterdam 周期中，公开测试网激活顺序是 Sepolia（2026-10-06）→ Hoodi（2026-12-15）→ 主网目标 2027-01-26。

## 每年更新一次的流程

[`book/appendix/version-notes.md`](/appendix/version-notes) 是全书事实基线。建议每年固定一次核对，步骤如下：

1. **定基线日期**：把页头、正文和所有“截至”日期改成这次核对日期。
2. **核对主网 fork 与 BPO**：读 ethereum.org 升级公告与 execution-specs / consensus-specs 的 forks 目录，确认当前主网执行层与共识层版本、上一个完整硬分叉以及已激活的 BPO。
3. **核对下一班车**：查 ACDE / ACDC 最近议程和 ethereum/pm，更新测试网状态、主网目标与纳入 EIP 列表，区分 CFI、SFI 和已激活。
4. **核对 EIP 状态**：对正文引用的每个 EIP 在 eips.ethereum.org 检查 `status`，避免把 Draft 当成 Final、把 Final 当成已上线。
5. **核对 Solidity**：查 soliditylang.org/blog 最新 release 与 breaking changes，更新默认 EVM 版本、代码大小限制提示和已移除特性。
6. **核对工具链**：查 Foundry 与 OpenZeppelin releases，记录影响本书命令、依赖或升级模式的变化。
7. **核对 DeFi 协议**：查 Uniswap、Aave 等官方文档或博客确认版本、部署与教学主线，TVL 和链覆盖只当背景。
8. **更新正文加注**：只改受影响的卷与章节加注，保持稳定心智模型章节不动。
9. **跑校验脚本**：执行 `node scripts/validate-book.mjs`，确认标题、必需模式和链接没有回归。

### 年度更新 checklist

- [ ] 页头日期与正文所有“截至”日期一致
- [ ] 当前主网执行层 / 共识层 fork 与 BPO 已核对
- [ ] 测试网激活顺序与主网目标已核对
- [ ] 正文引用的 EIP 状态、编号和所属 fork 已核对
- [ ] Solidity、Foundry、OpenZeppelin 版本与破坏性变更已核对
- [ ] DeFi 协议版本与本书教学主线已核对
- [ ] 正文加注与 `version-notes.md` 没有矛盾
- [ ] `node scripts/validate-book.mjs` 通过

## 2026 年示例

以下是截至 **2026-12-17** 的主线状态，作为使用本手册的示范；完整表格与影响说明见 [2026 版时效注记](/appendix/version-notes)。

- **Fusaka 已上线**：Fulu + Osaka 于 2025-12-03 在主网激活，带来 PeerDAS（EIP-7594）、BPO 机制（EIP-7892）、EIP-7918 的 blob base fee 托底等。
- **BPO1 / BPO2 已激活**：BPO1（EIP-8134）于 2025-12-09 激活，BPO2（EIP-8135）于 2026-01-07 激活；2026-01 的公开报道显示单块 blob 上限已升至 21。
- **Glamsterdam 在测试网推进**：Sepolia 于 2026-10-06、Hoodi 于 2026-12-15 激活；截至 2026-12-17，主网目标为 2027-01-26，尚未上主网。执行层包含 BAL（EIP-7928）、64 KiB 运行时代码上限（EIP-7954）等，共识层包含 ePBS（EIP-7732）。
- **Hegotá 转向后量子**：范围收缩，重点转向后量子共识安全与相关迁移实验，部分非关键 EIP 被移出。
- **Solidity 0.9.0 已发布**：2026-12-08 发布，是 0.8.0 以来首个 breaking release；0.8 系列止于 2026-11-19 的 0.8.39。

每次回复“现在以太坊到哪一版了”这类问题，都先看 [2026 版时效注记](/appendix/version-notes) 的日期，再按本手册回到一手来源核对，不要直接引用旧回答。
