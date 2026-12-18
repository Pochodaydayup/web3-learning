# 第 7 章练习题参考答案：依赖管理与可复现环境

## 概念题

1. **可复现环境的核心是把隐含前提显式化，因为作者机器上的缓存、版本和路径不属于仓库定义。** 只有工具链、编译器、依赖、remapping 和测试输入都能从仓库重建，别人才不必猜测。
2. **工具链版本漂移会改变默认行为、编译优化、cheatcode 或依赖解析，所以源码没改项目也会坏。** 这类失败不是业务回归，而是构建输入发生了变化。
3. **依赖管理不能停留在「能 import」，因为分支、本地缓存和未锁版本会让不同时间拿到不同代码。** 必须锁定 commit 或锁文件，显式管理升级与 remapping，并让干净环境可重装。
4. **新人能否快速拉起项目，是环境质量的真实验收，因为新人没有作者脑中的前提和本地缓存。** 只要 README 和配置足够完整，新人就能从零构建、测试和模拟脚本，说明环境不靠个人记忆。

## 分析题

1. **作者离队后无人能在新机器跑通，根源是环境前提没有进入仓库。**
   - 工具版本、全局安装、缓存包、私有路径或 shell 变量只存在于作者机器。
   - 依赖未锁定 commit 或锁文件，remapping 自动生成，不同检出结果不同。
   - 缺少从零开始的 README、submodule 初始化和环境变量说明，新人只能猜测。
   - 结果不仅是开发受阻，源码验证、审计复现和紧急发布也会被单点依赖卡住。
2. **本地全绿而 CI 常红，通常是本地缓存掩盖了环境不一致。**
   - Foundry、solc、优化器、EVM 版本或 `FOUNDRY_PROFILE` 在两边不同。
   - 子模块未递归拉取、依赖漂移、`lib/` 本地改动或 remapping 不一致。
   - fork 区块、时间、fuzz seed、RPC 或环境变量未固定，CI 结果随运行时刻变化。
   - 应先对比 `forge --version`、`forge config`、依赖状态和 remapping，再怀疑业务代码。
3. **安装、工具链和环境变量几乎没有文档，会持续放大维护与安全成本。**
   - 新人反复试错，反馈慢，容易形成只有少数人懂的「部落知识」。
   - 版本漂移导致本地、CI、审计和部署产物不一致，问题难归因。
   - 环境变量含义不清时，可能把私钥、RPC Key 或危险默认值误带进仓库与日志。
   - 半年后重新检出或换机器时，构建与重放失败，长期维护成本不断累积。

## 代码题

1. **环境初始化清单应覆盖工具、编译、依赖、路径、输入和验收。**
   ```markdown
   - [ ] README 写明 Foundry 固定版本与安装命令，CI 使用同一版本。
   - [ ] 克隆后执行 `git submodule update --init --recursive` 或按锁文件安装依赖。
   - [ ] `foundry.toml` 固定 `solc_version`、`evm_version`、优化设置和 remapping。
   - [ ] `.env.example` 列出所需变量，缺失时脚本明确失败。
   - [ ] fork 测试固定区块，时间测试使用 `vm.warp`，fuzz seed 写入 profile。
   - [ ] 在干净目录运行 `forge build --force && forge test` 全通过。
   ```
   `solc_version` 应固定为项目验证过的版本，例如 0.8.39 或 0.9.0；升级到 0.9.x 时必须单独验证 breaking changes，而不是顺手更新。
2. **审查仓库时，用命令找出只存在于自己脑中的环境前提。**
   ```bash
   git grep -nE "env(Uint|String|Address)|createSelectFork|warp|seed|solc" \
     -- foundry.toml test script
   forge --version
   git submodule status
   forge remappings
   ```
   常见三项示例：① fork 测试依赖个人 shell 里的 `MAINNET_RPC_URL` 与未固定区块；② 本机缓存着特定 solc，仓库没有显式 `solc_version`；③ 依赖路径靠本地 `lib/` 目录和自动 remapping，干净克隆后找不到 import。
3. **新成员入门路径应让无上下文的人按顺序跑通构建、测试和本地脚本。**
   ```bash
   foundryup -v v1.0.0 # 示例，替换成仓库锁定的 Foundry 版本
   git clone --recurse-submodules "$REPO_URL" project
   cd project && cp .env.example .env
   forge config
   forge build --force
   forge test
   forge script script/Deploy.s.sol:Deploy --rpc-url "$LOCAL_RPC_URL"
   ```
   执行前只需填写本地 anvil RPC 等非敏感变量；若缺变量或版本不符，文档和脚本应明确报错并指出修复方式。

## 实践验收清单

- [ ] 环境前提清单覆盖工具链、编译器、依赖、remapping、环境变量和关键命令。
- [ ] `foundry.toml` 显式固定 solc、EVM、优化器、remapping 和测试 profile。
- [ ] git submodule commit 或 Soldeer 锁文件已提交，干净克隆可还原同一依赖。
- [ ] fork 测试固定区块，时间逻辑用 `vm.warp`，fuzz seed 与 runs 可复现。
- [ ] `.env.example` 列出脚本变量，缺失时快速失败，仓库中没有真实密钥。
- [ ] 新人按启动说明在干净目录完成首次构建、全套测试和本地模拟部署。
- [ ] 依赖或工具升级走独立 PR，说明原因、兼容性检查与构建差异。
- [ ] 环境脆弱点复盘写明最依赖个人机器或外部服务的环节，并给出替代方案。
