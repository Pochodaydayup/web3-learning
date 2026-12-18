# 第 4 章练习题

## 概念题

1. Validator、Executor、Fallback 模块各自负责什么？为什么要把「验证」和「执行」分开？
2. 一条 Session Key 策略至少应包含哪五类限制？
3. 社交恢复的延时窗口解决什么问题？为什么恢复后必须移除旧钥匙？
4. EIP-1271 的有效返回值是什么？为什么 dApp 不能只用 `ecrecover` 验证智能账户签名？

## 分析题

1. 某 Session Key 只限制「只能调用 Router 的 swap 函数」，上线后仍被绕过。请举出两种可能的绕过路径。
2. 某恢复模块允许 3 个守护人里 2 个批准后立即生效，没有延时。分析两个风险，并给出改进方案。
3. 某账户升级后，一条应该失效的 Session Key 仍然可以执行。可能的原因是什么？升级与撤销流程应该怎样设计？

## 代码题

1. 写一个 Solidity `isValidSignature` 骨架：签名有效返回 `0x1626ba7e`，无效返回 `0xffffffff`，并说明 `hash` 应如何由 EIP-712 生成。
2. 写出 `SessionPolicy` 结构和一个 `checkPolicy` 函数的伪代码，至少检查目标、selector、有效期、限额与 nonce。
3. 写一个最小模块安装函数的访问控制（只允许账户自身或 EntryPoint），并列出安装和卸载时需要发出的事件。
