# 第 5 章练习题

## 概念题

1. zkRollup 流水线里 sequencer、prover、verifier、DA 各自负责什么？谁掌握交易排序权？
2. 为什么有效性证明通过不等于用户能安全提款？还缺哪些条件？
3. 说明 zkRollup 中软确认、L1 批次接受、L1 finalized 三层状态的区别。
4. zkEVM 的 Type 1、Type 2、Type 3、Type 4 在兼容性和证明成本上如何取舍？

## 分析题

1. 某 zkRollup 只把状态根与证明发上 L1，不发布交易数据。用户会面临什么风险？有逃生舱能否完全缓解？
2. 某验证合约只验证 proof 和 newRoot，没有把 DA 承诺和旧根作为公开输入。攻击者能利用什么漏洞？
3. 为什么 Optimistic Rollup 提款通常要等挑战期，而 zkRollup 不用？zkRollup 到账就一定更快吗？
4. 一个 dApp 准备从 L1 迁到某个 Type 3 zkEVM，列出你会在合约和前端里重点检查的兼容性点。

## 代码题

1. 写脚本读取一笔 L1 上的 L2 批次提交或桥提款交易，解析 gas、calldata 大小，并指出哪部分是证明、状态根和 DA 承诺。
2. 用 Solidity 写一个极简「输出根 + Merkle 提款证明」骨架：记录已接受根、验证证明并标记已领取，补一个防重复领取测试。
3. 根据 L2BEAT 或官方文档，为两个 zkRollup 填对比表：DA、证明系统、verifier 升级权限、提款延迟、zkEVM 类型。
