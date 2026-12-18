# 第 5 章延伸阅读

## 必读

- [Trail of Bits：Building Secure Contracts](https://secure-contracts.com/)：从威胁建模、开发指南到属性测试和安全审查的系统资料，适合作为团队流程设计的底稿。
- [Foundry Book：Invariant Testing](https://book.getfoundry.sh/forge/invariant-testing)：把状态机不变量接入日常开发和 CI 的官方说明。
- [ConsenSys Smart Contract Best Practices](https://consensys.github.io/smart-contract-best-practices/)：合约安全与工程实践的经典检查清单，适合用作上线前评审的补充。

## 进阶

- [Echidna 官方仓库](https://github.com/crytic/echidna) 与 [Medusa 官方仓库](https://github.com/crytic/medusa)：了解独立属性 fuzzer 的配置、corpus 与长跑方式，规划夜间任务。
- [Halmos 官方仓库](https://github.com/a16z/halmos) 与 [Certora 官方文档](https://docs.certora.com/)：把符号执行和规则证明纳入发布前门禁前的必读材料。
- [Kontrol 官方仓库](https://github.com/runtimeverification/kontrol)：评估 EVM 语义级证明的成本与接入方式。
- [OpenZeppelin Upgrades Plugins 文档](https://docs.openzeppelin.com/upgrades-plugins/)：为升级流程和存储布局验证准备检查项。

## 实战

- [DeFiHackLabs](https://github.com/SunWeb3Sec/DeFiHackLabs)：真实攻击事件复现仓库，选一个案例写「它破坏了哪条不变量、哪层证据能发现」。
- [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts)：参考成熟项目的测试目录、CI 配置和安全文档组织方式。
- [Slither 仓库](https://github.com/crytic/slither)：将静态分析接入 PR 门禁前，先读它的规则分类、配置方式和误报处理建议。
- [Building Secure Contracts 仓库](https://github.com/crytic/building-secure-contracts)：对照其中的检查清单，为你的项目建立一份活的不变量清单，并在下次代码评审中使用。
