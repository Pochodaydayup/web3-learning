# 如何让 Foundry 项目在不同机器上仍然可复现

> **时效注记（2026-12）**：Solidity 0.9.0 已于 2026-12-08 发布（首个自 0.8.0 以来的 breaking release），0.8 系列停在 0.8.39；0.9.0 移除了 ABI coder v1、`virtual` modifier、旧 EVM 版本支持等。无论用 0.8.x 还是 0.9.x，都把 `solc_version` 固定下来，并在升级时当作一次正式变更验证。详见 [2026 版时效注记](/appendix/version-notes)。


## 先理解什么

前端项目对「可复现」的直觉通常是：`package.json` 写依赖范围，`package-lock.json` 锁具体版本，`.nvmrc` 或 `engines` 写 Node 版本，CI 里 `npm ci` 从锁文件安装。只要仓库里有这几样，别人克隆下来基本就能跑。

Foundry 项目里的变量更多一些，任何一个没钉住，都会变成「我这儿能跑，你那儿不行」：

- **工具链不只是一个版本号**。Foundry 是一组二进制（`forge`、`cast`、`anvil`、`chisel`），版本不同可能带来默认行为、cheatcode、fuzz 调度甚至输出格式的变化。
- **编译器版本可以自动探测**。Solidity 文件的 pragma 写的是范围（例如 `^0.8.20`），Foundry 可能根据本机缓存或网络下载不同版本的 solc；不显式固定时，今天和下周编译出的字节码、警告甚至行为都可能不同。
- **依赖管理有两种体系**。git submodule 把依赖钉在某个 commit 上，Soldeer 用锁文件管理；如果只是随手 `forge install` 或直接改 `lib/`，升级就会变成不可见的漂移。
- **导入路径依赖 remapping**。同一个 `@openzeppelin/contracts/...` 在不同项目配置里可能指向不同目录、不同版本；remapping 没对齐，编译器和编辑器看到的就不是同一份代码。
- **测试还有运行输入**。fork 测试依赖 RPC 和区块高度，时间相关逻辑依赖 `block.timestamp`，fuzz 依赖随机种子，环境变量决定脚本读到的配置。这些输入不固定，结果就不稳定。

所以本章的最小研究对象是：**一个 Foundry 项目运行所依赖的全部隐含前提，以及怎样把它们逐一显式化、记录在仓库里，让任何人都能复现同一套构建和测试结果**。

### 先把几个词钉牢

**依赖锁定（Dependency Pinning）**：把项目使用的第三方依赖固定到明确的版本或 commit，而不是跟随分支最新状态的做法。它之所以存在，是因为依赖升级会改变编译结果、测试行为甚至安全边界，不能让它悄悄发生。工程后果是每次升级都要变成一次显式的、可 review 的变更，同一份仓库在半年后重新检出仍能拿到同一份依赖。

**Remapping**：编译器解析 `import` 路径时使用的重写规则，例如把 `@openzeppelin/contracts/` 映射到 `lib/openzeppelin-contracts/contracts/`。它之所以存在，是因为不同依赖包内部会用自己的路径导入其他包，项目需要统一的路径解析规则。工程后果是 remapping 必须被显式记录（`foundry.toml` 或 `remappings.txt`），否则本地能编译、CI 或别人的编辑器却找不到同一份文件。

**版本漂移（Version Drift）**：团队成员、CI、不同时间点之间，工具链、编译器、依赖或配置逐渐不一致的现象。它之所以存在，是因为这些版本默认不会自动同步，升级又常常被当作顺手的事。工程后果是问题表现得像玄学——同样的代码昨天能过、今天挂了，或者 CI 能过、本地不能过。排查时应该先对比环境版本，再怀疑业务代码。

**确定性环境（Deterministic Setup）**：让同一份仓库在不同机器、不同时间、不同人手里产生相同构建与测试结果的一组约束，包括固定的工具链和编译器、锁定的依赖、显式的 remapping、受控的测试输入和一致的运行配置。它之所以存在，是因为工程协作依赖「大家讨论的是同一个东西」。工程后果是新人拉起项目的路径变短、CI 与本地结果一致、审计和发布可以精确复现。

### 先建立一个最小模型

```text
┌──────────────────────────────────────────────┐
│ ① 工具链版本：forge / cast / anvil / chisel  │  foundryup + CI 固定版本
├──────────────────────────────────────────────┤
│ ② 编译器与 EVM：solc_version / evm_version / │  foundry.toml
│    optimizer / via_ir                        │
├──────────────────────────────────────────────┤
│ ③ 依赖版本：git submodule commit / 锁文件     │  仓库内可查
├──────────────────────────────────────────────┤
│ ④ 路径解析：remappings                       │  foundry.toml / remappings.txt
├──────────────────────────────────────────────┤
│ ⑤ 运行输入：fork 区块、时间、fuzz seed、env   │  测试与脚本显式控制
└──────────────────────────────────────────────┘
                    │
                    ▼
        同一套输入 → 同一套构建与测试结果
```

这五层里，越靠上的层越容易被忽略，因为它们的错误往往不表现为「编译失败」，而表现为「某个测试偶尔挂」「gas 对不上」「字节码 metadata 不同」。可复现性不是某一个配置项，而是把这些层都钉住之后的整体性质；任何一层漂移，都可能让另外四层的努力白费。

### 一个具体的例子

下面是一份把编译器、EVM 版本、优化和 remapping 都显式写出来的 `foundry.toml`：

```toml
[profile.default]
src = "src"
test = "test"
script = "script"
libs = ["lib"]
solc_version = "0.8.24"
evm_version = "cancun"
optimizer = true
optimizer_runs = 200
remappings = [
    "@openzeppelin/=lib/openzeppelin-contracts/",
    "forge-std/=lib/forge-std/src/"
]
fuzz = { runs = 256, seed = "0x1234" }
invariant = { runs = 256, depth = 64 }
```

这里每一行都在回答一个「凭什么别人和我跑出同样结果」的问题：`solc_version` 固定编译器，`evm_version` 固定指令集语义，`optimizer` 和 `optimizer_runs` 固定优化行为，`remappings` 固定导入解析，`seed` 固定 fuzz 的随机起点。依赖本身则通过 git submodule 的 commit 或 Soldeer 的锁文件固定；再加一个 CI 里固定的 Foundry 版本，这套项目的地板就基本对齐了。

注意 profile 里的 `fuzz` 和 `invariant` 也可以拆成独立小节或写成内联表，关键是它们要进仓库、进 review，而不是某个人本地临时加的参数。

## 为什么重要

环境不可复现，最先毁掉的不是构建，而是信任：

- **排障路径**：测试失败时，可复现项目能确定「代码有问题」；不可复现项目首先要怀疑「是不是环境不一样」。把环境钉住，排障才能聚焦到逻辑。
- **CI 的可信度**：如果 CI 和本地跑的不是同一套工具链、编译器、依赖和 profile，CI 绿了不能说明本地会绿，本地绿了也不能说明 CI 会绿。两边对齐之后，CI 结果才有参考价值。
- **协作成本**：新人入职或外部审计接手时，如果拉起项目要花两天解决环境报错，说明项目把大量前提藏在了作者脑子里。可复现环境让新人的第一天就花在理解业务，而不是修构建。
- **发布与审计**：同一个 commit 在半年后能否编译出同样的字节码，直接关系到源码验证、审计可比性和线上排障。依赖和编译器漂移会让「同一版代码」实际上不是同一版。
- **测试稳定性**：固定 fork 区块、时间和 fuzz seed，能把「偶尔失败」变成可复现的失败，再从可复现的失败变成真正被修复的问题。

## 核心机制

### 1. 可复现的第一原则：把隐含前提显式化

任何 Foundry 项目能跑起来，背后都依赖一组前提：用哪个版本的 forge、哪个 solc、哪些依赖及其版本、哪套 remapping、哪些环境变量、fork 用哪个区块、测试是否依赖当前时间。如果这些前提只存在于作者的机器上，项目就天然不可复现。

一个很实用的自查方法是：在一个干净的临时目录或容器里，只看仓库里的文件，按 README 的命令走一遍，看能不能跑通 `forge build` 和 `forge test`。卡在哪一步，那里就有一个未显式化的前提。

**工程含义**：可复现不是「加一个 Docker 就完事」，而是把每一个影响结果的输入都写进仓库：哪些是文件配置（`foundry.toml`、锁文件、remappings），哪些是外部约定（Foundry 版本、RPC 变量名），哪些由测试代码自己控制（fork 区块、时间、seed）。能写进仓库的，就不要留在口头。

### 2. 钉住工具链和编译器版本

Foundry 迭代很快，不同版本在默认值、cheatcode、编译行为、gas 报告格式上都可能有差异。最稳的方式是：

- 本地用 `foundryup` 安装指定版本，并在 README 或工具链文件中记录版本号，用 `forge --version` 可以核对；
- CI 中固定 `foundry-rs/foundry-toolchain` 的 `version`，不要无脑跟 `stable` 或 `nightly`；
- 在 `foundry.toml` 里显式写 `solc_version`，不要依赖自动探测；
- 需要不同 profile（例如本地快速测试与 CI 严格 fuzz）时，显式命名 profile，而不是依赖某个人当前 shell 里的 `FOUNDRY_PROFILE`。

```toml
# 显式固定编译器版本与 EVM 版本，避免自动探测带来的漂移
[profile.default]
solc_version = "0.8.24"
evm_version = "cancun"
```

为什么编译器版本这么重要？因为不同 solc 版本可能改变优化结果、metadata、警告甚至某些边界行为的代码生成。即使源码没变，换一个编译器也可能让部署字节码不同、gas 不同、验证失败或审计对象不一致。

**工程含义**：工具链和编译器是构建的地基，必须在仓库里有明确记录，并在 CI 中固定。升级它们应该是一次独立、可测试、可回滚的变更，而不是在修 bug 时顺手完成。

### 3. 依赖管理：能 import 只是开始，能追踪才是关键

Foundry 项目常见的依赖管理方式是 git submodule（`forge install` 把依赖放进 `lib/`，由父仓库记录子模块 commit）和 Soldeer（用锁文件记录版本与校验信息）。无论选哪种，核心都是同一件事：**依赖必须锁定到明确的 commit 或版本，并且升级是显式动作**。

需要警惕的几种情况：

- 直接改 `lib/` 里的源码而不做 patch 管理，下次更新会被覆盖或产生不可见差异；
- 依赖指向分支最新而不是固定 commit 或 tag，导致不同时间拉到的代码不同；
- 多个依赖依赖同一个库的不同版本，产生导入路径冲突或重复符号；
- 为了少写几行代码引入一个大依赖，扩大了编译时间、字节码大小和攻击面。

```bash
# 安装依赖后，仓库里应能看到可追踪的版本记录（如 .gitmodules 的 commit 或 soldeer.lock）
forge install foundry-rs/forge-std
forge remappings
```

`forge remappings` 可以查看当前编译器实际使用的映射；把 `remappings` 固化到 `foundry.toml` 的 `remappings` 或 `remappings.txt`，能避免依赖升级后 remapping 自动变化带来的意外。

使用 git submodule 时，真正的版本记录是父仓库 gitlink 指向的子模块 commit（`.gitmodules` 只记录路径和 URL）；使用 Soldeer 时，真正的版本记录是锁文件及其校验信息。无论哪一种，升级依赖都应该单独提一次 PR：写清从哪个版本到哪个版本、为什么要升、测试和构建结果有什么变化，而不是在功能 PR 里顺手 `forge update`。

**工程含义**：依赖不是「能编译就行」的黑盒，而是你交付物的一部分。锁定版本让代码可复现，显式升级让变更可审计，控制依赖数量让构建和攻击面可控。

### 4. Remapping：导入路径也是编译输入

Solidity 的 `import` 写的是逻辑路径，例如 `import "@openzeppelin/contracts/token/ERC20/ERC20.sol";`。编译器需要知道这个逻辑路径对应磁盘上的哪个文件，这就是 remapping 的作用。Foundry 会自动生成一部分 remapping，但自动生成依赖当前目录结构，换了依赖版本或目录名就可能变。

```toml
remappings = [
    "@openzeppelin/=lib/openzeppelin-contracts/",
    "forge-std/=lib/forge-std/src/"
]
```

这段配置的意思是：所有以 `@openzeppelin/` 开头的导入，都去 `lib/openzeppelin-contracts/` 下找；`forge-std/` 则指向 `lib/forge-std/src/`。把 remapping 显式写进 `foundry.toml` 或 `remappings.txt` 之后，本地、CI、编辑器插件和审计环境看到的路径解析就是同一套。

**工程含义**：remapping 是编译输入的一部分，不是编辑器设置。它应该随仓库版本化，并在依赖目录或版本变化时同步更新；如果 CI 报找不到文件而本地正常，先对比 `forge remappings` 和依赖目录结构，往往比读合约源码更快。

### 5. 确定性不只到编译：fork、时间、随机数与环境变量

很多「测试偶尔挂」的问题不是编译器造成的，而是测试输入不固定：

- **Fork 区块不固定**：fork 测试指向最新区块，链上储备、价格、余额今天和明天不同，测试结果就会漂移。应该在 `vm.createSelectFork(url, blockNumber)` 或命令行 `--fork-block-number` 里固定区块。
- **时间不固定**：`block.timestamp` 在本地测试里虽然有默认值，但一旦依赖真实时间或跨测试变化，就要用 `vm.warp` 明确设定。
- **随机不固定**：fuzz 的随机种子不固定时，某次没撞到的问题可能下次才出现；在 CI 或复现阶段固定 `seed`、加大 `runs`，能把问题稳定重现。
- **环境变量不固定**：脚本读取的 `PRIVATE_KEY`、`RPC_URL`、`ADMIN` 等如果不来自版本化配置，换个人执行结果就不同；至少要把变量名和格式约定写清楚，避免脚本静默读到错误的默认值。

例如，下面这段测试把区块和时间的输入都显式写出来，不会随本机运行时刻变化：

```solidity
function test_ExpiryAfterOneWeek() public {
    vm.createSelectFork(vm.envString("MAINNET_RPC_URL"), 19_000_000);
    vm.warp(1_700_000_000);
    vm.prank(alice);
    pool.deposit(1 ether);
    vm.warp(1_700_000_000 + 7 days);
    vm.prank(alice);
    pool.withdraw(1 ether);
}
```

把 fork 区块号、时间基准和 fuzz seed 写进测试代码或版本化配置，而不是写在某次命令历史里，CI 才能重放出同样的失败。

**工程含义**：确定性环境要覆盖编译输入和运行输入两类。测试代码应该自己控制时间、区块和随机性；外部环境变量应该显式读取，必要时在缺失时失败，而不是悄悄使用默认值。

### 6. 把「新人能拉起项目」当成可复现的验收标准

可复现性最终要落到可验证的结果上：一个没有上下文的人，按仓库里的说明，能不能在合理时间内跑通构建、测试和本地脚本？

一个可复现的 Foundry 仓库通常具备：

- 一份能照做的 README：工具链版本、安装命令、依赖初始化（包含 `--recursive` 拉 submodule）、环境变量模板（如 `.env.example`）、运行测试的命令；
- 一个固定的 `foundry.toml`，包含编译器、EVM 版本、优化器、remapping 和必要的 profile；
- 一个可用的本地入口脚本（例如 `Makefile`、`justfile` 或 `scripts/`），把常用命令统一起来，避免每个人记住不同的 `forge` 参数；
- CI 中重复同样的步骤，且与本地尽量一致；
- 一个最小冒烟测试，用来验证环境本身是好的，而不依赖某个复杂集成。

**工程含义**：可复现不是自我感觉良好，而是能被别人复测的性质。新人拉项目、CI 冷启动、半年后重新检出，这三件事是最真实的验收场景；任何一次卡顿都说明环境里还有隐含前提没有显式化。

## 工程判断

### 遇到「我这儿能跑，你那儿不行」，先问五句

1. **Foundry 工具链版本一样吗？** 对比 `forge --version`，检查 CI 和本地的固定版本。
2. **编译器版本和配置一样吗？** 对比 `foundry.toml` 的 `solc_version`、`evm_version`、`optimizer`、`via_ir`，以及 `forge config` 的实际生效值。
3. **依赖是同一次检出吗？** 检查 submodule commit 或 Soldeer 锁文件，确认没有本地未提交的 `lib/` 改动。
4. **remapping 解析到同一份代码吗？** 对比 `forge remappings` 和 `import` 路径。
5. **运行输入一样吗？** fork 区块号、`vm.warp`、fuzz seed、环境变量是否一致？先排除这些，再去改业务逻辑。

### 可复现性审计表

| 层次 | 风险 | 记录在哪里 | 怎么验证 |
|---|---|---|---|
| 工具链 | forge、cast、anvil 版本漂移 | README 与 CI 固定版本 | `forge --version`、CI 日志 |
| 编译器 | solc、EVM、优化设置变化 | `foundry.toml` | `forge config`、`forge build` |
| 依赖 | 分支漂移、本地改动 | 子模块 gitlink commit 或锁文件 | `git submodule status`、干净克隆重跑 |
| 路径 | import 解析不一致 | `foundry.toml` 或 `remappings.txt` | `forge remappings` |
| 测试输入 | fork 区块、时间、seed 变化 | 测试代码与 profile | 重跑多次结果一致 |
| 脚本环境 | 环境变量缺失或读错 | `.env.example` 加读取即校验 | 干净环境按 README 执行 |

### 仓库可复现清单

- 固定工具链版本，并在 CI 中使用同一版本。
- `foundry.toml` 显式写 `solc_version`、`evm_version`、`optimizer` 设置。
- 依赖锁定到 commit、tag 或锁文件，升级走独立 PR。
- remapping 写进仓库，新依赖安装后跑一次 `forge build` 和 `forge remappings` 核对。
- fork 测试固定区块高度，时间相关测试用 `vm.warp` 控制。
- README 里有从零开始的最小操作路径，并在干净环境验证过一次。
- `.env.example` 列出脚本所需变量，缺失时脚本应明确失败而不是使用危险默认值。
- 把上述检查放进 CI 的干净环境 job，而不是只写在文档里。

## 常见误区

### 误区一：以为固定了 solc 就万事大吉

编译器只是其中一层。Foundry 工具链版本、依赖 commit、remapping、fork 区块和环境变量同样会影响结果；只钉住一个版本，其他层仍然会漂移。

### 误区二：把依赖更新当成顺手操作

在修 bug 或加功能的 PR 里顺带升级依赖，会让问题难以归因：测试红了，是业务改动的问题还是依赖升级的问题？依赖升级应当单独成 PR，附上变更点和测试结果。

### 误区三：可复现只靠「我机器上的缓存」

本地之所以能跑，可能只是因为 `~/.foundry` 或 `lib/` 里正好有正确版本。真正的验收是在干净目录或 CI 里从零拉起；本地缓存不是环境定义的一部分。

**本节小结**：Foundry 项目的可复现性，是把工具链、编译器、依赖、remapping、测试输入和环境变量这些隐含前提，变成仓库里可查、可验证、可交接的约束。做到这一点，项目才不只是「在某个人电脑上能跑」，而是真正具备协作、审计和长期维护的基础。
