# 第 3 章延伸阅读

## 必读

- [Halmos 官方仓库](https://github.com/a16z/halmos)：符号测试工具的安装、示例、CLI 选项与限制说明，先照着 README 跑通一个 `check_` 函数。
- [Certora 官方文档](https://docs.certora.com/)：CVL 语法、规则与不变量、参数化规则、环境建模和 Prover 使用方式的权威入口。
- [Kontrol 官方仓库](https://github.com/runtimeverification/kontrol)：基于 K／KEVM 的 Foundry 形式验证工具，重点读安装、构建、证明命令与支持的 cheatcode。
- [Kontrol 官方文档](https://docs.runtimeverification.com/kontrol)：Kontrol 的工作流、配置、证明结果解读和与 Foundry 集成说明。

## 进阶

- [CertoraProver 仓库](https://github.com/Certora/CertoraProver)：Prover 本身的源码与发布说明，遇到规则行为或版本差异时查阅。
- [Certora Examples 仓库](https://github.com/Certora/Examples)：大量可运行的 CVL 规格例子，是学习规则、不变量和参数化规则的最好材料。
- [K 框架仓库](https://github.com/runtimeverification/k)：理解 K 框架如何用重写规则定义语言语义。
- [KEVM 仓库](https://github.com/runtimeverification/evm-semantics)：EVM 的形式语义实现，帮助理解 Kontrol 的语义基础与边界。
- [hevm 仓库](https://github.com/ethereum/hevm)：另一套 EVM 符号执行与等价性检查工具，适合对比不同实现思路。

## 实战

- [Solidity 官方文档：SMTChecker](https://docs.soliditylang.org/en/latest/smtchecker.html)：了解编译器内置的 SMT 检查能力；注意 Solidity 0.9.0 已有相关 breaking change，使用前对照 `book/appendix/version-notes.md` 与当前版本文档。
- [Building Secure Contracts](https://secure-contracts.com/)：从安全审计视角理解形式化验证与测试、审计的分工。
- [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts)：挑一个标准合约，把一条最重要的不变量分别写成 Halmos 检查和 CVL 规则，比较所需时间与假设。
