import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { defineConfig } from "vitepress";

type SidebarItem = {
  text: string;
  link?: string;
  items?: SidebarItem[];
  collapsed?: boolean;
};

const bookRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

const chapterArticleLabels: Record<string, string> = {
  exercises: "练习题",
  solutions: "参考答案",
  practice: "项目实践",
  reading: "延伸阅读"
};

function readTitle(filePath: string) {
  const firstLine = fs.readFileSync(filePath, "utf8").split(/\r?\n/, 1)[0]?.trim() ?? "";
  return firstLine.startsWith("# ") ? firstLine.slice(2).trim() : "";
}

function getChapterArticles(chapterSlug: string, chapterLink: string): SidebarItem[] {
  const dir = path.join(bookRoot, chapterSlug);
  if (!fs.existsSync(dir)) return [];

  const entries = fs.readdirSync(dir).filter((name) => name.endsWith(".md"));
  const items: SidebarItem[] = [];

  const mainFile = entries.find(
    (name) => !["index.md", "exercises.md", "practice.md", "reading.md"].includes(name)
  );
  if (mainFile) {
    const base = mainFile.replace(/\.md$/, "");
    items.push({
      text: readTitle(path.join(dir, mainFile)) || "正文",
      link: `${chapterLink}${base}`
    });
  }

  for (const [file, label] of Object.entries(chapterArticleLabels)) {
    if (entries.includes(`${file}.md`)) {
      items.push({ text: label, link: `${chapterLink}${file}` });
    }
  }

  return items;
}

function withChapterArticles(items: SidebarItem[]): SidebarItem[] {
  return items.map((item) => {
    const match = item.link?.match(/^\/(part-\d+-[^/]+)\/(chapter-\d+-[^/]+)\/$/);
    if (!match) return item;
    const children = getChapterArticles(`${match[1]}/${match[2]}`, item.link!);
    return children.length ? { ...item, collapsed: true, items: children } : item;
  });
}

function getChapterLabel(indexFile: string, fallback: string) {
  if (!fs.existsSync(indexFile)) return fallback;
  const firstLine = fs.readFileSync(indexFile, "utf8").split(/\r?\n/, 1)[0]?.trim() ?? "";
  const match =
    firstLine.match(/^#\s*(第\s*\d+\s*章)\s*[：:]\s*(.*)$/) ??
    firstLine.match(/^#\s*(第\s*\d+\s*章)\s+(.*)$/);
  if (match) return `${match[1].replace(/\s+/g, " ")} ${match[2].trim()}`.trim();
  return fallback;
}

function buildVolumeGroup(dirName: string, volumeText: string, introText: string): SidebarItem {
  const dir = path.join(bookRoot, dirName);
  const chapters = fs.existsSync(dir)
    ? fs
        .readdirSync(dir, { withFileTypes: true })
        .filter((entry) => entry.isDirectory() && /^chapter-\d+-/.test(entry.name))
        .map((entry) => entry.name)
        .sort()
    : [];

  return {
    text: volumeText,
    items: [
      { text: introText, link: `/${dirName}/` },
      ...chapters.map((chapter) => ({
        text: getChapterLabel(path.join(dir, chapter, "index.md"), chapter),
        link: `/${dirName}/${chapter}/`
      }))
    ]
  };
}

function buildCaseStudiesGroup(): SidebarItem {
  const dir = path.join(bookRoot, "case-studies");
  const files = fs.existsSync(dir)
    ? fs.readdirSync(dir).filter((name) => name.endsWith(".md") && name !== "index.md").sort()
    : [];

  return {
    text: "安全案例复盘",
    items: [
      { text: "案例索引", link: "/case-studies/" },
      ...files.map((file) => {
        const base = file.replace(/\.md$/, "");
        return { text: readTitle(path.join(dir, file)) || base, link: `/case-studies/${base}` };
      })
    ]
  };
}

const sidebar: SidebarItem[] = (
  [
    {
      text: "开始阅读",
      items: [
        { text: "首页", link: "/" },
        { text: "前言", link: "/preface" },
        { text: "怎么读这本书", link: "/how-to-read" },
        { text: "学习地图", link: "/learning-map" },
        { text: "全书目录", link: "/full-toc" },
        { text: "学习方法", link: "/study-method" },
        { text: "源码阅读指南", link: "/source-code-reading-guide" },
        { text: "实验台（浏览器跑 Foundry）", link: "/lab" }
      ]
    },
    {
      text: "卷一：基础",
      items: [
        { text: "卷一导读", link: "/part-1-foundations/" },
        { text: "第 1 章 交易心智模型", link: "/part-1-foundations/chapter-01-transaction-mental-model/" },
        { text: "第 2 章 账户模型与 Nonce", link: "/part-1-foundations/chapter-02-account-model-and-nonce/" },
        { text: "第 3 章 Gas Fee、Receipt 与 Revert", link: "/part-1-foundations/chapter-03-gas-fee-and-receipt/" },
        { text: "第 4 章 Event、Log 与链下索引", link: "/part-1-foundations/chapter-04-events-logs-and-indexing/" },
        { text: "第 5 章 前端状态管理里的链上异步模型", link: "/part-1-foundations/chapter-05-chain-async-state-management/" },
        { text: "第 6 章 RPC 一致性与多数据源读取", link: "/part-1-foundations/chapter-06-rpc-consistency-and-multi-source-reads/" },
        { text: "第 7 章 钱包、Provider、链切换与权限边界", link: "/part-1-foundations/chapter-07-wallet-providers-chain-switching-and-permissions/" },
        { text: "第 8 章 交易模拟与预检查", link: "/part-1-foundations/chapter-08-transaction-simulation-and-preflight-checks/" }
      ]
    },
    {
      text: "卷二：Solidity",
      items: [
        { text: "卷二导读", link: "/part-2-solidity/" },
        { text: "第 1 章 Solidity 与状态基础", link: "/part-2-solidity/chapter-01-solidity-state-foundations/" },
        { text: "第 2 章 Function、Event、Error 与边界设计", link: "/part-2-solidity/chapter-02-functions-events-and-errors/" },
        { text: "第 3 章 OpenZeppelin 与标准代币", link: "/part-2-solidity/chapter-03-openzeppelin-and-standard-tokens/" },
        { text: "第 4 章 升级模式与初始化", link: "/part-2-solidity/chapter-04-upgradeability-and-initialization/" },
        { text: "第 5 章 合约设计中的状态机思维", link: "/part-2-solidity/chapter-05-state-machine-thinking/" },
        { text: "第 6 章 模块化、继承与组合", link: "/part-2-solidity/chapter-06-modularity-inheritance-and-composition/" },
        { text: "第 7 章 ETH 流转、`receive` 与 `fallback`", link: "/part-2-solidity/chapter-07-ether-flow-receive-and-fallback/" },
        { text: "第 8 章 迭代、枚举与链上数据结构", link: "/part-2-solidity/chapter-08-iteration-enumeration-and-onchain-data-structures/" }
      ]
    },
    {
      text: "卷三：Foundry",
      items: [
        { text: "卷三导读", link: "/part-3-foundry/" },
        { text: "第 1 章 Foundry 工程工作流", link: "/part-3-foundry/chapter-01-foundry-engineering-workflow/" },
        { text: "第 2 章 Forge Test、Fuzz 与 Fork", link: "/part-3-foundry/chapter-02-testing-fuzz-and-fork/" },
        { text: "第 3 章 Script、部署与验证", link: "/part-3-foundry/chapter-03-scripts-deploy-and-verify/" },
        { text: "第 4 章 调试、Trace 与 Gas 报告", link: "/part-3-foundry/chapter-04-debugging-trace-and-gas/" },
        { text: "第 5 章 更完整的 CI 与工程自动化", link: "/part-3-foundry/chapter-05-ci-and-engineering-automation/" },
        { text: "第 6 章 发布管理与多网络交付", link: "/part-3-foundry/chapter-06-release-management-and-multi-network-delivery/" },
        { text: "第 7 章 依赖管理与可复现环境", link: "/part-3-foundry/chapter-07-dependencies-and-reproducible-environments/" },
        { text: "第 8 章 静态分析、覆盖率与安全工具链", link: "/part-3-foundry/chapter-08-static-analysis-coverage-and-security-tooling/" }
      ]
    },
    {
      text: "卷四：EVM",
      items: [
        { text: "卷四导读", link: "/part-4-evm/" },
        { text: "第 1 章 EVM 执行模型", link: "/part-4-evm/chapter-01-evm-execution-model/" },
        { text: "第 2 章 Opcode 与调用上下文", link: "/part-4-evm/chapter-02-call-context-and-opcodes/" },
        { text: "第 3 章 存储布局与 Slot", link: "/part-4-evm/chapter-03-storage-slots-and-layout/" },
        { text: "第 4 章 低级调用、返回数据与回滚", link: "/part-4-evm/chapter-04-low-level-calls-and-revert-data/" },
        { text: "第 5 章 字节码、部署代码与运行时代码", link: "/part-4-evm/chapter-05-bytecode-and-selectors/" },
        { text: "第 6 章 合约创建与部署路径", link: "/part-4-evm/chapter-06-contract-creation-and-deployment-path/" },
        { text: "第 7 章 预编译合约与密码学原语", link: "/part-4-evm/chapter-07-precompiles-and-crypto-primitives/" },
        { text: "第 8 章 代码自省、EXTCODE 与 SELFDESTRUCT", link: "/part-4-evm/chapter-08-code-introspection-extcode-and-selfdestruct/" }
      ]
    },
    {
      text: "卷五：Gas",
      items: [
        { text: "卷五导读", link: "/part-5-gas/" },
        { text: "第 1 章 Gas 成本心智模型", link: "/part-5-gas/chapter-01-gas-cost-mental-model/" },
        { text: "第 2 章 Storage 布局与 Packing", link: "/part-5-gas/chapter-02-storage-layout-and-packing/" },
        { text: "第 3 章 常见优化手法与收益判断", link: "/part-5-gas/chapter-03-optimization-patterns-and-tradeoffs/" },
        { text: "第 4 章 批处理、循环与复杂度", link: "/part-5-gas/chapter-04-batching-loops-and-complexity/" },
        { text: "第 5 章 可读性、可维护性与优化取舍", link: "/part-5-gas/chapter-05-readability-maintainability-and-tradeoffs/" },
        { text: "第 6 章 测量、剖析与基准测试", link: "/part-5-gas/chapter-06-measuring-profiling-and-benchmarking/" },
        { text: "第 7 章 L1 / L2 费用模型与 Calldata 成本", link: "/part-5-gas/chapter-07-l1-l2-fee-models-and-calldata/" },
        { text: "第 8 章 链下计算与成本转移", link: "/part-5-gas/chapter-08-offchain-computation-and-cost-shifting/" }
      ]
    },
    {
      text: "卷六：安全",
      items: [
        { text: "卷六导读", link: "/part-6-security/" },
        { text: "第 1 章 安全审查基础", link: "/part-6-security/chapter-01-security-review-basics/" },
        { text: "第 2 章 签名、重放与 Delegatecall", link: "/part-6-security/chapter-02-signatures-replay-and-delegatecall/" },
        { text: "第 3 章 Oracle、Flash Loan 与 MEV 风险", link: "/part-6-security/chapter-03-oracle-flash-loan-and-mev/" },
        { text: "第 4 章 升级、代理与初始化风险", link: "/part-6-security/chapter-04-upgrade-proxy-and-init-risks/" },
        { text: "第 5 章 安全测试与审计协作", link: "/part-6-security/chapter-05-security-testing-and-audit-collaboration/" },
        { text: "第 6 章 监控、响应与运营安全", link: "/part-6-security/chapter-06-monitoring-response-and-operational-security/" },
        { text: "第 7 章 不变量、威胁建模与形式化思维", link: "/part-6-security/chapter-07-invariants-threat-modeling-and-formal-reasoning/" },
        { text: "第 8 章 拒绝服务、Griefing 与活性", link: "/part-6-security/chapter-08-denial-of-service-griefing-and-liveness/" }
      ]
    },
    {
      text: "卷七：Ethereum 底层",
      items: [
        { text: "卷七导读", link: "/part-7-ethereum-internals/" },
        { text: "第 1 章 交易、区块与状态", link: "/part-7-ethereum-internals/chapter-01-transaction-block-state/" },
        { text: "第 2 章 Mempool、重组与最终性", link: "/part-7-ethereum-internals/chapter-02-mempool-reorg-and-finality/" },
        { text: "第 3 章 Trie 与 State Root", link: "/part-7-ethereum-internals/chapter-03-trie-and-state-root/" },
        { text: "第 4 章 Gas Limit、Base Fee 与打包激励", link: "/part-7-ethereum-internals/chapter-04-gas-limit-base-fee-and-inclusion/" },
        { text: "第 5 章 共识、验证者与最终性基础", link: "/part-7-ethereum-internals/chapter-05-consensus-validators-and-finality/" },
        { text: "第 6 章 客户端、同步与数据可用性", link: "/part-7-ethereum-internals/chapter-06-clients-sync-and-data-availability/" },
        { text: "第 7 章 Rollup、桥与结算层", link: "/part-7-ethereum-internals/chapter-07-rollups-bridges-and-settlement/" },
        { text: "第 8 章 MEV、Builder 与区块构造", link: "/part-7-ethereum-internals/chapter-08-mev-builders-and-block-construction/" }
      ]
    },
    {
      text: "卷八：DeFi",
      items: [
        { text: "卷八导读", link: "/part-8-defi/" },
        { text: "第 1 章 DeFi 基础积木", link: "/part-8-defi/chapter-01-defi-primitives/" },
        { text: "第 2 章 AMM 与流动性池设计", link: "/part-8-defi/chapter-02-amm-design/" },
        { text: "第 3 章 借贷、抵押与清算", link: "/part-8-defi/chapter-03-lending-collateral-and-liquidation/" },
        { text: "第 4 章 Oracle、TWAP 与价格操纵", link: "/part-8-defi/chapter-04-oracle-twap-and-manipulation/" },
        { text: "第 5 章 MEV、套利与协议设计约束", link: "/part-8-defi/chapter-05-mev-arbitrage-and-protocol-constraints/" },
        { text: "第 6 章 稳定币、锚定与系统性风险", link: "/part-8-defi/chapter-06-stablecoins-peg-and-systemic-risk/" },
        { text: "第 7 章 Vault、策略与收益聚合", link: "/part-8-defi/chapter-07-vaults-strategies-and-yield/" },
        { text: "第 8 章 永续合约、杠杆与资金费率", link: "/part-8-defi/chapter-08-perpetuals-leverage-and-funding/" }
      ]
    },
    {
      text: "卷九：协议源码阅读",
      items: [
        { text: "卷九导读", link: "/part-9-protocol-reading/" },
        { text: "第 1 章 如何读真实协议", link: "/part-9-protocol-reading/chapter-01-reading-real-protocols/" },
        { text: "第 2 章 OpenZeppelin 阅读法", link: "/part-9-protocol-reading/chapter-02-reading-openzeppelin/" },
        { text: "第 3 章 阅读 Uniswap V2", link: "/part-9-protocol-reading/chapter-03-reading-uniswap-v2/" },
        { text: "第 4 章 Aave 借贷主线阅读法", link: "/part-9-protocol-reading/chapter-04-reading-aave/" },
        { text: "第 5 章 EigenLayer 与复杂系统阅读策略", link: "/part-9-protocol-reading/chapter-05-reading-eigenlayer/" },
        { text: "第 6 章 阅读 Uniswap V3", link: "/part-9-protocol-reading/chapter-06-reading-uniswap-v3/" },
        { text: "第 7 章 阅读 MakerDAO", link: "/part-9-protocol-reading/chapter-07-reading-makerdao/" },
        { text: "第 8 章 阅读 Curve", link: "/part-9-protocol-reading/chapter-08-reading-curve/" }
      ]
    },
    {
      text: "卷十：训练与实战",
      items: [
        { text: "卷十导读", link: "/part-10-training/" },
        { text: "第 1 章 项目路线与 100 天计划", link: "/part-10-training/chapter-01-roadmap-and-100-days/" },
        { text: "第 2 章 面试题系统与输出节奏", link: "/part-10-training/chapter-02-interview-system-and-output/" },
        { text: "第 3 章 项目复盘与作品资产化", link: "/part-10-training/chapter-03-project-review-and-portfolio/" },
        { text: "第 4 章 作品集与源码笔记仓库", link: "/part-10-training/chapter-04-portfolio-and-notes-repository/" },
        { text: "第 5 章 持续迭代的长期学习系统", link: "/part-10-training/chapter-05-long-term-learning-system/" },
        { text: "第 6 章 协作、简历与求职路径", link: "/part-10-training/chapter-06-collaboration-resume-and-job-search/" },
        { text: "第 7 章 开源贡献与公开可信度", link: "/part-10-training/chapter-07-open-source-and-public-credibility/" },
        { text: "第 8 章 专业化方向与长期定位", link: "/part-10-training/chapter-08-specialization-and-long-term-positioning/" }
      ]
    },
    buildVolumeGroup("part-11-account-abstraction", "卷十一：账户抽象与钱包工程", "卷十一导读"),
    buildVolumeGroup("part-12-cryptography-zk", "卷十二：密码学与 ZK 入门", "卷十二导读"),
    buildVolumeGroup("part-13-l2-crosschain", "卷十三：L2 与跨链", "卷十三导读"),
    buildVolumeGroup("part-14-data-indexing", "卷十四：dApp 数据层与索引工程", "卷十四导读"),
    buildVolumeGroup("part-15-defi-frontier", "卷十五：DeFi 2026 前沿", "卷十五导读"),
    buildVolumeGroup("part-16-testing-formal", "卷十六：进阶测试与形式化验证", "卷十六导读"),
    buildCaseStudiesGroup(),
    {
      text: "附录",
      items: [
        { text: "资料索引", link: "/appendix/resources" },
        { text: "2026 时效注记", link: "/appendix/version-notes" },
        { text: "面试与审查速查卡", link: "/appendix/cheat-sheets" },
        { text: "EIP 与升级跟踪手册", link: "/appendix/upgrade-tracking" },
        { text: "核心模型图示集", link: "/appendix/diagrams" },
        { text: "常见问题", link: "/appendix/faq" },
        { text: "术语表", link: "/appendix/glossary" }
      ]
    }
  ]
).map((group) => ({
  ...group,
  items: withChapterArticles(group.items)
}));

export default defineConfig({
  lang: "zh-CN",
  title: "Web3 前端转全栈书",
  description: "给已经做过 dApp 的前端开发者的长期学习型 Web3 工程书",
  base: "/web3-learning/",
  lastUpdated: true,
  cleanUrls: true,
  themeConfig: {
    nav: [
      { text: "前言", link: "/preface" },
      { text: "学习地图", link: "/learning-map" },
      { text: "全书目录", link: "/full-toc" },
      { text: "100 天计划", link: "/part-10-training/chapter-01-roadmap-and-100-days/" },
      { text: "实验台", link: "/lab" },
      { text: "附录", link: "/appendix/resources" }
    ],
    search: {
      provider: "local"
    },
    outline: {
      level: [2, 3],
      label: "本页目录"
    },
    docFooter: {
      prev: "上一页",
      next: "下一页"
    },
    sidebar
  }
});
