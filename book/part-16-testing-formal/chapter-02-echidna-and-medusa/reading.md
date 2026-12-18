# 第 2 章延伸阅读

## 必读

- [Echidna 官方仓库](https://github.com/crytic/echidna)：属性 fuzzer 的源码、安装说明、配置样例与 issue 讨论，遇到底层行为疑问时优先查这里。
- [Medusa 官方仓库](https://github.com/crytic/medusa)：Go 实现的 Solidity fuzzer，重点读 README 中的配置生成、运行命令和 Foundry 项目接入说明。
- [Trail of Bits：Building Secure Contracts — Echidna](https://secure-contracts.com/program-analysis/echidna/index.html)：从审计视角讲属性测试与 Echidna 工作流，适合先建立方法论再看配置细节。

## 进阶

- [Echidna Releases](https://github.com/crytic/echidna/releases)：查看版本变更、配置项调整和已知限制，升级工具前先读发布说明。
- [crytic-compile 仓库](https://github.com/crytic/crytic-compile)：理解 Echidna／Medusa 如何编译 Foundry 项目、处理 remappings 与依赖。
- [Foundry Book：Invariant Testing](https://book.getfoundry.sh/forge/invariant-testing)：对照 Foundry 的 handler 与 targetSelector 模型，思考三套引擎的异同。
- [Solidity 文档：Control Structures](https://docs.soliditylang.org/en/latest/control-structures.html)：核对 `require`、`assert` 和自定义错误在断言模式下的语义差异。

## 实战

- [Building Secure Contracts](https://secure-contracts.com/)：浏览属性测试、模糊测试与安全审查相关章节，整理成团队检查清单。
- [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts)：选一个 ERC20 或金库合约，尝试把它的 Foundry invariant 改写成共享 harness，再用 Echidna 跑一轮。
- [Building Secure Contracts 仓库](https://github.com/crytic/building-secure-contracts)：属性测试与审计流程的原始资料，可用来扩展自己的 corpus 管理与 CI 缓存规则。
