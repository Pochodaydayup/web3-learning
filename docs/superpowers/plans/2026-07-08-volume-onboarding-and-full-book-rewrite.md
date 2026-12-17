# Web3 Book Volume Onboarding And Full-Book Rewrite Implementation Plan

> **For agentic workers:** 本计划对应设计稿 `docs/superpowers/specs/2026-07-08-volume-onboarding-and-first-chapter-rewrite-design.md`，并在同一教学规范下把改写范围扩展到全书十章主文。所有步骤已在 2026-12-17 执行完毕，复选框用于记录完成状态。

**Goal:** 把整本《Web3 前端转全栈书》从「结构完整的提纲式正文」升级为「面向高级前端读者的老师带读版正文」：卷二到卷十的卷入口页承担 onboarding 带读职责，全书十章共 80 篇章节主文统一升级为可读、可跟、可继续往下学的正文起点。

**Architecture:** 保持现有「卷 → 章 → 节」结构与 VitePress 配置不变，不新增框架或校验规则；改写只发生在卷入口页与章节主文，保留所有被 `scripts/validate-book.mjs` 依赖的必需二级标题；练习、实践、延伸阅读、章节索引页、术语表均保持原样。

**Tech Stack:** Node.js、npm scripts、VitePress、Markdown、Git

---

## Scope

### 已改写范围

- 卷二～卷十的卷入口页（9 篇 `book/part-*/index.md`）
- 卷一～卷十的第 1 章主文（10 篇）
- 卷一～卷十第 2～8 章主文（70 篇，按卷分批由子 agent 并行改写）
- 合计 89 个文件：`+18,590 / −6,215` 行

### 明确不改动

- 各章节的 `index.md`、`exercises.md`、`practice.md`、`reading.md`
- 卷一入口页 `book/part-1-foundations/index.md`
- `book/appendix/`、`book/.vitepress/`、`scripts/validate-book.mjs`
- 章节顺序、URL 路径和既有站内链接

---

## Layer 1：卷入口页作为 Reader Onboarding（卷二～卷十）

- [x] 为每卷入口页加入「如果你现在看不懂，这是正常的」「这卷和前端开发的关系」「学这一卷前，你只需要会什么」「先抓这几个词」小节
- [x] 保留必需标题：`## 这一卷解决什么`、`## 建议阅读顺序`、`## 本卷章节`
- [x] 卷入口页讲清「这一卷在本书里是什么角色、和前端经验如何对应、现在不需要急着搞懂什么、读完后获得什么判断力」
- [x] 各卷内容按卷主题分别撰写，不套同一模板腔

## Layer 2：第 1 章主文作为 Teacher-Led Entry Chapter（卷一～卷十）

- [x] `## 先理解什么`：前端直觉 → 直觉为何失效 → 最小研究对象 → `### 先把几个词钉牢` → `### 先建立一个最小模型` → `### 一个具体的例子`
- [x] `## 为什么重要`：落到具体工程结果（排障、状态设计、成本、安全、读源码方式）
- [x] `## 核心机制`：6 个左右三级小节，每节「先解释 → 再举例 → 再说工程含义」
- [x] `## 工程判断`：可执行的提问框架、判断表或检查清单
- [x] 保留必需标题：`## 先理解什么`、`## 为什么重要`、`## 核心机制`、`## 工程判断`
- [x] 覆盖各章 `index.md` 中的「本章核心概念」，不越界到其他章节

## Layer 3：第 2～8 章主文全书改写

- [x] 卷一：账户与 nonce、gas fee 与 receipt、events 与索引、链上异步状态、RPC 一致性、钱包与权限边界、交易模拟与预检查
- [x] 卷二：函数与错误边界、OpenZeppelin 与标准代币、升级与初始化、状态机思维、模块化与组合、ETH 流转、链上枚举与数据结构
- [x] 卷三：测试分层与 fuzz/fork、部署可重复性、trace 调试、CI 自动化、发布管理、可复现环境、静态分析与安全工具链
- [x] 卷四：调用上下文与 opcode、storage slot 布局、低级调用与 revert、字节码与 selector、合约创建路径、预编译合约、代码自省
- [x] 卷五：storage 布局与 packing、优化收益判断、批处理与复杂度、可读性取舍、测量与基准、L1/L2 费用、链下计算
- [x] 卷六：签名与重放、Oracle/闪电贷/MEV、代理升级风险、安全测试与审计协作、监控与响应、不变量与形式化、DoS 与活性
- [x] 卷七：mempool 与重组、trie 与 state root、打包激励、共识与最终性、客户端与数据可用性、Rollup 与桥、MEV 与区块构建
- [x] 卷八：AMM 与流动性、借贷与清算、Oracle 与操纵、MEV 与协议约束、稳定币机制、Vault 与收益、永续合约与资金费率
- [x] 卷九：OpenZeppelin 阅读法、Uniswap V2、Aave、EigenLayer、Uniswap V3、MakerDAO、Curve
- [x] 卷十：面试输出系统、项目复盘与资产化、作品集与笔记仓库、长期学习系统、简历与求职、开源与可信度、专业化定位

### 执行方式

- 每卷一个子 agent，只写本卷 chapter-02～08 的主文，写入范围互不重叠
- 并发上限 3 个子 agent；每完成一卷即关闭并补位下一卷，避免限流和上下文串扰
- 子 agent 完成后统一复核：必需标题顺序、占位符、乱码字符、代码围栏、行数范围

---

## 验收结果

- [x] 卷二到卷十入口页具备 onboarding 带读能力
- [x] 全书 80 篇章节主文全部为老师带读版
- [x] 80 篇主文均按顺序包含 4 个必需二级标题
- [x] 章节 `index.md`、`exercises.md`、`practice.md`、`reading.md` 未被改写
- [x] `npm run docs:check` 通过
- [x] `npm run docs:build` 通过
- [x] 无 `TODO` / `TBD` 占位、无替换字符、代码围栏全部闭合

## 各卷主文行数记录

| 卷 | 章节数 | 行数范围 | 平均 |
|---|---|---|---|
| 卷一 基础 | 8 | 276–318 | 300 |
| 卷二 Solidity | 8 | 244–366 | 270 |
| 卷三 Foundry | 8 | 240–369 | 265 |
| 卷四 EVM | 8 | 259–353 | 290 |
| 卷五 Gas | 8 | 254–331 | 264 |
| 卷六 安全 | 8 | 266–427 | 316 |
| 卷七 以太坊底层 | 8 | 251–358 | 288 |
| 卷八 DeFi | 8 | 244–362 | 268 |
| 卷九 协议源码阅读 | 8 | 248–378 | 292 |
| 卷十 训练与实战 | 8 | 243–351 | 267 |

全书 80 篇主文合计约 22,590 行。

## 后续可选

- 把同样的老师带读风格延伸到各章 `exercises.md`、`practice.md`、`reading.md`
- 在 `scripts/validate-book.mjs` 中增加 onboarding 小节与主文教学结构的校验
- 对每卷做一轮人工通读，统一术语译名与重复表述
