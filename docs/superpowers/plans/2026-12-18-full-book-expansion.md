# Web3 Book 2026 Full Expansion Plan

> 对应设计稿：`docs/superpowers/specs/2026-07-08-volume-onboarding-and-first-chapter-rewrite-design.md`（教学风格与结构约束继续沿用）。
> 本计划记录 2026-12-18 完成的整书扩展：六个专题卷、全书参考答案、安全案例复盘库、配套实验代码与速查类附录。

**Goal:** 在原有卷一～卷十主干之上，把书补齐为一个「有主干、有前沿专题、有练习闭环、有案例、有代码、有速查」的完整学习系统。

**Architecture:** 保持 VitePress 站点的「卷 → 章 → 节」结构与既有校验规则；新内容沿用同一套章节文件契约（`index.md`、主文、`exercises.md`、`practice.md`、`reading.md`、`solutions.md`）；`book/.vitepress/config.ts` 的 sidebar 改为按新卷目录自动生成卷内章节条目，并在每个章节条目下自动挂载正文、练习题、参考答案、项目实践、延伸阅读。

**Tech Stack:** Node.js、npm scripts、VitePress、Markdown、Solidity / Foundry（配套实验代码，未在本环境编译运行）、Git

---

## Scope 与交付

### 1. 六个 2026 专题卷（卷十一～卷十六，共 37 章、228 个文件）

| 卷 | 目录 | 章数 | 主题 |
|---|---|---|---|
| 卷十一 | `book/part-11-account-abstraction/` | 7 | 账户抽象与钱包工程：EIP-7702、ERC-4337、智能账户模块/Session Key、Passkey/WebAuthn/secp256r1、EIP-5792、安全与审计 |
| 卷十二 | `book/part-12-cryptography-zk/` | 7 | 密码学与 ZK 入门：哈希与 Merkle、ECDSA/EIP-712、KZG 与承诺、SNARK/STARK、zkRollup/zkEVM、Circom/Noir、ZK 应用与后量子 |
| 卷十三 | `book/part-13-l2-crosschain/` | 6 | L2 与跨链：扩容格局、OP Stack/Arbitrum Nitro/zk 系、L2 费用与 blob、桥与提款、Based Rollup/Preconfirmation/共享排序、Intents/Chain Abstraction |
| 卷十四 | `book/part-14-data-indexing/` | 6 | dApp 数据层与索引工程：从日志到索引、Ponder/Envio/Subsquid/The Graph 选型、索引器设计、重组与一致性、实时 UX、数据层架构 |
| 卷十五 | `book/part-15-defi-frontier/` | 6 | DeFi 2026 前沿：Uniswap V4、Aave V4、Restaking/EigenLayer、永续 DEX 与订单簿、稳定币/RWA、意图与 MEV |
| 卷十六 | `book/part-16-testing-formal/` | 5 | 进阶测试与形式化验证：有状态不变量测试、Echidna/Medusa、Halmos/Certora/Kontrol、符号执行与差分测试、从测试到证明的工作流 |

每章包含：`index.md`（必须含 `## 本章核心概念`）、老师带读版主文（240–340 行，按顺序含 `## 先理解什么 / ## 为什么重要 / ## 核心机制 / ## 工程判断`）、`exercises.md`、`practice.md`、`reading.md`、`solutions.md`。

### 2. 全书练习题参考答案 + 实践验收清单

- 新建 `solutions.md`：卷一～卷十 80 篇 + 新增专题卷 37 篇 = 117 篇，共约 8,000 行；
- 每篇含 `## 概念题 / ## 分析题 / ## 代码题`（与 `exercises.md` 题号对应）与 `## 实践验收清单`（`- [ ]` 可检查项）；
- 侧边栏 `chapterArticleLabels` 增加「参考答案」，顺序为：正文 → 练习题 → 参考答案 → 项目实践 → 延伸阅读。

### 3. 安全事件复盘库

- `book/case-studies/index.md` + 15 个案例（约 2,057 行）：
  The DAO、Parity 多签、bZx、Harvest Finance、Cream Finance、Poly Network、Compound、Wormhole、Ronin Bridge、Nomad Bridge、Beanstalk、Mango Markets、Terra/UST、Euler Finance、Curve/Vyper；
- 每个案例含：一句话、背景与系统结构、攻击步骤（简化伪代码，不提供可直接武器化的完整代码）、根因分析、修复与教训、对应章节链接、思考题。

### 4. 配套 Foundry 实验代码

- `code/README.md`、`code/contracts-lab/`（`foundry.toml`、`remappings.txt`、`script/Deploy.s.sol`、6 个合约 + 6 个测试文件，共 17 个文件，约 1,974 行）；
- 合约：Bank、SimpleERC20、MultiSig、Staking、MiniAMM、MiniLending；每个测试含 `setUp()`、成功路径、失败路径与至少一个 fuzz 测试；
- 当前环境未安装 `forge` / `solc`，未编译运行；README 已给本地安装与 `forge test` 步骤。

### 5. 附录与速查

- `book/appendix/cheat-sheets.md`（300 行）：28 道高频面试题速答 + 安全审查/Gas 优化/代理升级审查清单 + 读源码模板 + 交易排障速查表；
- `book/appendix/upgrade-tracking.md`（128 行）：一手信息源、EIP frontmatter/status、升级时间戳与 BPO、年度更新流程；
- `book/appendix/diagrams.md`（256 行）：12 张 ASCII 核心模型图；
- `book/appendix/glossary.md`：新增 `## 2026 专题补充` 35 个词条（原有 8 个二级标题与词条保持不变）。

### 6. 站点与校验整合

- `book/.vitepress/config.ts`：`buildVolumeGroup` 自动读取新卷章节与标题、`buildCaseStudiesGroup` 自动读取案例；新增七个侧边栏分组；附录新增速查/跟踪/图示条目；
- `book/full-toc.md`：追加卷十一～卷十六、专题案例库与附录目录；
- `book/learning-map.md`：新增 `## 2026 增补专题怎么读`（按方向选读）；
- `book/index.md`、`book/preface.md`、`book/appendix/resources.md`：补上专题卷、`solutions.md`、案例库与 `code/` 的入口；
- `scripts/validate-book.mjs`：新增 `validateExpandedBook` 通用检查——所有卷入口页必需标题、每章唯一主文及四个必需标题顺序、每章 `solutions.md` 及四段结构、案例库 `## 根因分析 / ## 对应章节`、占位符检测。

## 执行方式

- 沿用上一轮约定：每个专题卷 / 每批答案 / 案例 / 附录 / 代码各由 1 个子 agent 负责，写入范围互不重叠；
- 并发上限 3 个子 agent，完成即关闭补位，避免限流；
- 主控统一负责 config、toc、总览页、校验脚本与最终验收。

## 验收结果

- [x] 卷十一～卷十六：37 章、228 个文件全部创建，章节主文 240–340 行
- [x] 117 篇 `solutions.md` 全部创建并包含四段结构
- [x] 15 个安全案例 + 索引页完成
- [x] `code/contracts-lab/` 6 合约 + 6 测试 + 部署脚本完成（未本地编译）
- [x] 附录速查/跟踪/图示/术语补充完成
- [x] sidebar、full-toc、learning-map、preface、resources 完成整合
- [x] `scripts/validate-book.mjs` 扩展检查通过
- [x] `npm run docs:check` 通过
- [x] `npm run docs:build` 通过（无死链）
- [x] 无 `TODO` / `TBD`、无乱码字符、代码围栏闭合

## 后续可选

- 在本地安装 Foundry 后运行 `cd code/contracts-lab && forge install foundry-rs/forge-std`（或 `forge-std`）并 `forge test`，把测试结果补进 README；
- 每年更新 `book/appendix/version-notes.md`（流程见 `book/appendix/upgrade-tracking.md`）；
- 把新卷的案例小节与第 2～8 章练习也做一轮人工通读。
