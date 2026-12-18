# 索引器引擎选型：Ponder、Envio、Subsquid 与 The Graph

当团队决定要自建索引器时，很快就会遇到一个现实问题：到底用哪个？Ponder、Envio、Subsquid、The Graph 都能读到链上日志、都能写出可查询的数据，官网上的话也都很有吸引力。

但选型不是挑「最火的」，而是挑「最符合你团队约束的」。这一章把四种方案放回同一张工程地图里，让你能看懂它们的配置、知道它们替你做了什么，也知道哪些责任仍然在你自己手里。

## 先理解什么

做前端时，你可能选过 BaaS 或后端框架：Supabase、Firebase、自建 Node 服务、Serverless 函数。它们都能存数据，但开发体验、查询方式、部署成本、权限模型和迁移难度完全不同。索引器引擎也是类似的取舍，只不过多了一层更硬的约束：**输入数据来自一条会重排、会分组、会广播到多节点的链。**

所以不要先问「哪个引擎快」，而要问：它从哪里拿数据？谁来管数据库？遇到重组怎样回滚？能不能自托管？查询接口是 SQL、GraphQL 还是自己写 API？团队里谁来维护它？

### 先把几个词钉牢

**索引器引擎（Indexer Engine）**：把「读链上数据 → 触发处理逻辑 → 写数据库 → 对外查询」这套重复工作封装起来的运行时。你依然要写配置、schema 和业务处理函数，但不用从零实现区块跟踪、日志解码、重试和游标。

**配置清单（Manifest / Config）**：告诉引擎「监听哪条链、从哪个区块开始、哪个合约、用哪个 ABI、哪个事件交给哪个函数」的文件。The Graph 叫 `subgraph.yaml`，Envio 叫 `config.yaml`，Ponder 叫 `ponder.config.ts`，Subsquid 则通过代码链式配置 processor。

**Schema 与存储**：定义你要对外提供哪些实体、字段和关系。不同引擎使用的 ORM、表结构和查询接口不同：有的贴近 SQL，有的用 GraphQL schema，有的由框架生成表。schema 设计本身是第 3 章的重点，这一章只关心它怎样绑定到引擎。

**处理器（Handler / Mapping）**：真正写业务逻辑的地方，例如收到一条 `Swap` 日志后更新池子储备、写入成交记录、累加成交量。它通常是 TypeScript 函数，也可能使用 AssemblyScript（The Graph 的 mapping 语言）。

**数据源（Data Source）**：引擎从哪里取链上数据。最常见的是普通 Ethereum JSON-RPC；有的方案提供专门优化过的数据源、数据湖或去中心化索引网络。数据源决定回填速度、链覆盖范围和信任假设，是选型时比语言更容易被忽略的一维。

**托管部署与自托管**：托管是平台帮你运行索引进程、数据库和查询端点，你按用量或套餐付费；自托管是团队自己部署进程、Postgres、监控和 API。两者不是互斥标签，很多引擎都支持两条路径，区别在于你愿意承担多少运维责任。

### 先建立一个最小模型

无论哪种引擎，都可以拆成同一条四层管道：

```text
① 数据源
   RPC / 专用加速数据源 / 数据网络
        │
        ▼
② 引擎运行时
   区块跟踪 → 日志过滤 → ABI 解码 → 重试 / 重组处理
        │
        ▼
③ 你的处理代码 + Schema
   事件处理函数 → 实体表 / 聚合表 / 游标
        │
        ▼
④ 查询接口
   SQL / REST / GraphQL / 自动生成 API
        │
        ▼
前端应用
```

选型时，把每个引擎放到这四层里看，就会清楚很多：

- 第一层决定「历史数据补得多快、支持哪些链、数据源是否可信」。
- 第二层决定「哪些坑引擎已经帮你填了」，例如限流重试、区块顺序、基础重组处理。
- 第三层决定「团队写业务和修改模型的自由度」，这才是 schema、查询和迁移的核心。
- 第四层决定「前端怎样读数据」，是直接 SQL、自动 GraphQL，还是自己包一层 API。

很多比较文章只盯第一层和第二层，但真正让项目痛苦的往往是第三、第四层：schema 改一次要迁移多久？查询能不能按业务分页？日志和监控能不能接进现有系统？数据导出难不难？

### 一个具体的例子

假设我们要索引一个 ERC-20 的 `Transfer` 事件，产出「转账列表」和「某地址净流入」。四种引擎会给出不同的配置入口，但业务问题完全一样：

| 引擎 | 配置入口 | 业务逻辑 | 存储与查询 |
|---|---|---|---|
| Ponder | `ponder.config.ts` | `src/index.ts` 中的事件处理函数 | `schema.ts` 定义实体，通常落到 Postgres，再自己提供 API 或查询 |
| Envio | `config.yaml` | `src/EventHandlers.ts` 中的 handler | `schema.graphql` 定义实体，由引擎生成存储和查询接口 |
| Subsquid | `src/main.ts` 中的 `EvmBatchProcessor` | `processor.run(...)` 的批处理回调 | 通常配合 TypeORM 与 Postgres，按 SQL 查询 |
| The Graph | `subgraph.yaml` | `src/mapping.ts` 中的 AssemblyScript mapping | `schema.graphql` 定义实体，通过 GraphQL 查询 |

同样是「收到 `Transfer` 后写一条记录并更新余额」，Ponder 和 Envio 更偏「应用后端」：和 TypeScript 前端栈近，写 SQL/API 自由度高；Subsquid 更偏「批处理管道」：按块批量读取、批量写入，适合大量历史数据和复杂转换；The Graph 更偏「公开数据 API」：GraphQL 查询、声明式 schema、围绕 subgraph 形成生态。

记住这句话：**它们不是四个同分异构的 SDK，而是四种对数据管道、查询方式和运维责任的打包方式。** 下面的机制部分会逐一拆开。

## 为什么重要

索引器一旦上线，会变成前端依赖的长期基础设施。选错方案的代价通常不是「第一天跑不起来」，而是三个月后才发现：

- schema 一改就要停服务重建，或者查询能力撑不住业务；
- 某个 RPC 服务商限流时，回填速度慢到无法交付；
- 多链扩展要再搭一套完全不同的部署，链 ID 和资源互相混淆；
- 托管套餐的账单随事件量和查询量上涨，但自托管又缺少团队熟悉的运维能力；
- 引擎宣称「自动处理重组」，但你的业务实际上依赖历史事件，回滚后聚合值还是不对；
- 数据查询依赖平台专有语义，想接内部 BI、风控或对账系统时导不出来。

因此，选型应当从「能力边界」和「责任归属」出发，而不是从功能的勾选项出发。一个好的选型结果，应该能明确回答：**数据源是什么、谁负责正确性、谁负责高可用、最坏情况下怎么迁移、每月最贵的三项成本是什么。**

## 核心机制

### 1. Ponder：TypeScript 优先的应用型索引框架

Ponder 的定位很贴近 dApp 团队：用 TypeScript 写配置、schema 和事件处理逻辑，在本地或自托管环境配 Postgres 运行，查数据时可以直接用 SQL、ORM 或自己的 API 层。

它的基本结构通常是三类文件：

```ts
// ponder.config.ts（最小示意，字段以当前版本文档为准）
import { createConfig } from "ponder";
import { erc20Abi } from "viem";

export default createConfig({
  chains: {
    mainnet: { id: 1, rpc: process.env.PONDER_RPC_URL_1! },
  },
  contracts: {
    USDC: {
      abi: erc20Abi,
      chain: "mainnet",
      address: "0x0000000000000000000000000000000000000000", // 替换为真实地址
      startBlock: 21000000,
    },
  },
});
```

再加上 `schema.ts` 里的实体定义，以及 `src/index.ts` 里的处理函数，就能跑起来。Ponder 会自动跟踪链头、拉取事件、按顺序触发 handler，并在基础层面处理重组和回填；你仍然需要为自己的业务幂等、聚合和回滚设计负责，不能因为框架提供基础能力就把一致性外包出去。

**工程边界：** Ponder 很适合以 TypeScript 为主、需要自定义 API 和 SQL 查询、希望部署相对简单的应用团队。它默认假设你愿意管理一个数据存储和查询层，而不是只得到一个托管 GraphQL 端点。自托管通常需要关注 Postgres、进程重启、迁移和监控；如果使用官方或社区托管，可用地区、链覆盖和计费方式需要以最新文档为准。

### 2. Envio：配置化与高性能数据源路线

Envio（HyperIndex）把链、合约、ABI、schema 和事件处理函数拆成配置文件与代码文件。典型结构是 `config.yaml`、`schema.graphql` 和 `src/EventHandlers.ts`：

```yaml
# config.yaml（最小示意，字段以当前版本文档为准）
name: usdc-activity
networks:
  - id: 1
    start_block: 21000000
    contracts:
      - name: USDC
        address: "0x0000000000000000000000000000000000000000" # 替换为真实地址
        abi_file_path: abis/ERC20.json
        handler: src/EventHandlers.ts
        events:
          - event: Transfer
```

Envio 的一个显著特点是数据源路线：除普通 RPC 外，它对支持的网络提供专门的加速数据源（官方称为 HyperSync），用来提升历史回填和实时同步速度；对未覆盖的网络或场景，则可能需要走 RPC。具体支持哪些链、哪些数据源是默认路径，会随版本变化，必须在选型时查当前文档和实测结果。

它的 schema 使用 GraphQL SDL 风格定义，处理函数用 TypeScript/ReScript 生态的写法，同时提供托管服务与自托管路径。对于需要覆盖多条链、历史数据量较大、又希望保持 TypeScript 开发体验的团队，这是一个值得进入 POC 的选项。

**工程边界：** 加速数据源带来速度，也带来额外的信任与依赖问题：你要确认它是否与链上 canonical 数据一致、重组后的数据视图如何表现、支持哪些查询接口、迁移到自托管时是否仍能获得同等性能。配置看起来简单，不代表它的数据来源可以不做验证。

### 3. Subsquid：面向批处理和长期数据资产的管道

Subsquid 的核心是「处理器 + 批处理」：用 `EvmBatchProcessor` 描述从哪个区块、哪些合约、哪些事件读数据，然后在回调里按区块批次处理，写入 TypeORM/Postgres 或其他存储。

```ts
// src/main.ts（最小示意，字段以当前版本文档为准）
import { EvmBatchProcessor } from "@subsquid/evm-processor";
import { TypeormDatabase } from "@subsquid/typeorm-store";
import { events } from "./abi/erc20";

const processor = new EvmBatchProcessor()
  .setGateway(process.env.SUBSQUID_GATEWAY!)
  .setRpcEndpoint({ url: process.env.RPC_URL! })
  .addLog({
    address: ["0x0000000000000000000000000000000000000000"], // 替换为真实地址
    topic0: [events.Transfer.topic],
    range: { from: 21000000 },
  });

processor.run(new TypeormDatabase(), async (ctx) => {
  // 按区块顺序读取 ctx.blocks，批量解码并写库
});
```

Subsquid 的路线适合把索引器当成一条数据管道：历史数据很大、需要批量转换、可能需要接入 SQD Network 这类去中心化数据湖或专用数据服务，或者要把同一批数据写进多个分析表。它也提供托管与自托管路径，具体网络、数据源和数据库要求需按当前文档确认。

**工程边界：** 批处理有利于吞吐，但会把「顺序」和「回滚」问题放大：一批数据里可能横跨多个区块，处理函数必须按区块和日志顺序更新状态；写入失败时，批次和游标要原子提交；大回填期间要控制并发和数据库负载。它更像「数据工程」，而不是「在请求里临时拼个查询」。

### 4. The Graph：GraphQL 声明式数据与 subgraph 生态

The Graph 以 subgraph 为核心：用 `subgraph.yaml` 声明数据源和事件映射，用 `schema.graphql` 定义实体，用 AssemblyScript 编写 mapping，最终通过 GraphQL 查询结果。

```yaml
# subgraph.yaml（最小示意，字段以当前版本文档为准）
specVersion: 1.0.0
schema:
  file: ./schema.graphql
dataSources:
  - kind: ethereum
    name: USDC
    network: mainnet
    source:
      address: "0x0000000000000000000000000000000000000000" # 替换为真实地址
      abi: ERC20
      startBlock: 21000000
    mapping:
      kind: ethereum/events
      apiVersion: 0.0.7
      language: wasm/assemblyscript
      file: ./src/mapping.ts
      entities:
        - Transfer
      abis:
        - name: ERC20
          file: ./abis/ERC20.json
      eventHandlers:
        - event: Transfer(indexed address,indexed address,uint256)
          handler: handleTransfer
```

它的优势在于声明式 schema、统一 GraphQL 查询体验，以及围绕公开 subgraph 的生态：前端可以像查 API 一样查实体，不必自己写 REST 层。The Graph 生态包含 Subgraph Studio、去中心化查询网络以及自托管 `graph-node` 等路径；哪些网络和查询方式可用、费用如何计算，取决于当前网络和产品状态，选型时要核对最新文档。

**工程边界：** GraphQL 声明式模型很舒服，但复杂聚合、跨实体大范围扫描和自定义接口可能不如 SQL 直接；mapping 使用 AssemblyScript，团队需要接受不同的语言和工具链。公开 subgraph 还要考虑数据发布策略、查询配额和去中心化索引器的服务质量。自托管 `graph-node` 可行，但组件更多、运维门槛不低。

### 5. 把七个维度落成同一张对照表

不要用「功能有无」做排名，把候选方案放进下面七个维度里打分，每一项都写出证据：

| 维度 | 要问的问题 | 常见误区 |
|---|---|---|
| 语言与团队栈 | 团队能维护 TypeScript、AssemblyScript、SQL 还是 GraphQL？ | 只看 Demo 短，不看三个月后谁来改 |
| 部署形态 | 只支持托管，还是能自托管？需要哪些组件？ | 把托管套餐当成架构能力 |
| 成本结构 | RPC 调用、数据源、数据库、查询、出网流量分别怎么计费？ | 只比较月费，不算大回填和重试成本 |
| 实时性 | 从出块到索引可见的典型延迟是多少？失效时怎么补？ | 把 WebSocket 推送当作端到端保证 |
| 多链 | 链 ID、合约、起始块和游标怎样隔离？跨链查询怎么做？ | 用同一个 `address` 当全局主键 |
| 重组处理 | 引擎帮你回滚到什么粒度？业务表怎样配合？ | 只听「支持 reorg」，不看聚合是否会重复 |
| 自托管与退出 | 数据能否导出？查询层能否独立？迁移要多久？ | 让业务代码直接依赖平台专有查询语义 |

数据源这一维最好单独拎出来：走普通 RPC 时，你的上限受节点限流和历史数据能力限制；走专用数据源或数据网络时，速度和链覆盖更好，但要确认数据完整性、版本一致性与故障时的降级路径。两者不是非此即彼，成熟系统常把「主数据源」和「RPC 校验/补洞」组合起来。

## 工程判断

### 一张面向场景的选择表

| 你的主要约束 | 优先进入 POC 的候选 | 需要特别验证 |
|---|---|---|
| 团队以 TypeScript 为主，要自己写 API 和 SQL | Ponder、Subsquid | Postgres 运维、自定义聚合、迁移成本 |
| 历史数据大，回填速度和多链覆盖优先 | Envio、Subsquid | 专用数据源可信度、回填吞吐、限流与成本 |
| 需要快速产出公开 GraphQL 数据 | The Graph | GraphQL 查询复杂度、mapping 语言、查询配额 |
| 强监管或必须完全自托管 | Ponder、Subsquid、自托管 The Graph | 组件数量、高可用、备份与升级责任 |
| 业务以复杂 SQL/BI/对账为主 | Ponder、Subsquid | 表结构、批量写入、数据导出与回放 |
| 需要跨多个合约和工厂实例 | 四者都可评估 | 工厂合约发现、历史起点、多链配置方式 |

这张表只是起点，不是结论。真正的答案通常来自一次可复现的 POC，而不是一次会议上的口头比较。

### 做一次公平的 POC

选同一个合约、同一段 1 万到 10 万区块的历史范围、同一套输出字段，分别用两个候选方案实现。至少记录：

1. **首次回填时间**：从开始到游标追上指定区块需要多久，失败重试是否自动恢复。
2. **端到端延迟**：从链上出块到 API 能查到数据的时间分布，不只看平均延迟，还要看尾部延迟。
3. **错误恢复**：故意让 RPC 断连、返回限流、重启进程，观察是否漏块、重复计数或卡死。
4. **重组演练**：用测试网或本地分叉制造一次小重组，检查实体和聚合是否都回到一致状态。
5. **查询体验**：最常用的三个查询，SQL 或 GraphQL 是否好写，分页和索引是否可控。
6. **总成本**：RPC、数据源、数据库、查询、托管、监控与人力运维都要列出来。

### 选型时的红旗

- 官网只给性能数字，不给数据源、回滚语义和限制说明。
- POC 只测「新块实时写入」，不测历史回填、重启恢复和重组。
- schema 设计由引擎插件自动生成，业务无法控制唯一键和幂等。
- 前端直接依赖某个平台生成的查询端点，没有自己的 API 边界。
- 把「支持多链」理解为「配置里多加几条链」，却没验证链 ID 隔离和游标冲突。

选型的最终目标不是找到一个永不更换的引擎，而是让系统在更换引擎时仍然能依靠同一份原始数据和清晰的 schema 重建。如果这一点做到，工具选择就从「押注」变成了「可替换的工程决策」。

下一章会进入最容易被低估、也最决定长期可维护性的部分：索引器的数据模型与状态设计。
