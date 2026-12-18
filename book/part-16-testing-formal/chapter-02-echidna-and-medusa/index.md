# 第 2 章 属性测试：Echidna 与 Medusa

不变量不应该只在一个测试框架里成立。本章把同一组性质交给 Echidna 和 Medusa 两套独立 fuzzer，理解属性模式、断言模式、corpus 与调用序列的工程价值。

## 本章要解决什么

本章要解决的是：如何用「属性」而不是「具体例子」描述合约必须遵守的底线，以及怎样用 Echidna、Medusa 与 Foundry invariant 形成互补的证据链。你会理解属性模式与断言模式的区别、配置和 corpus 的作用，以及怎样写出一条能被合理 bug 推翻的性质。

## 读完后你应该会什么

- 区分属性模式与断言模式，并正确选择 `require` 与 `assert`
- 为合约写一个可同时适配多个 fuzzer 的共享 harness
- 读懂 Echidna 的 YAML 配置与 Medusa 的 JSON 配置核心项
- 解释 corpus、序列长度和覆盖引导对发现能力的影响，并判断三套引擎的分工

## 本章核心概念

- **属性测试**：不列举具体输入，而是描述对任意合法输入或调用序列都应成立的性质。
- **属性模式**：把性质写成返回 `bool` 的公开函数，例如 `echidna_*` 或 `property_*`。
- **断言模式**：在动作内部使用 `assert`，由工具在断言失败时报告反例。
- **Corpus**：工具保存可复用调用序列和覆盖信息的目录，用于跨运行累积探索。
- **序列长度（seqLen）**：一条随机调用序列最多执行多少步，决定工具能触达的状态深度。

## 本章目录

1. [主文：属性测试：Echidna 与 Medusa](./echidna-and-medusa) ｜ [练习题](./exercises) ｜ [项目实践](./practice)
2. [延伸阅读](./reading) ｜ [参考答案](./solutions)

## 练习与实践入口

先读主文理解属性模式和断言模式的差别，再完成 [练习题](./exercises)；[项目实践](./practice) 会带你写一个共享 harness，分别用 Echidna 和 Medusa 跑同一组性质。

## 延伸阅读入口

[延伸阅读](./reading) 收录了 Echidna 与 Medusa 的官方仓库、Trail of Bits 的公开资料和 crytic-compile 入口，具体配置以官方文档为准。
