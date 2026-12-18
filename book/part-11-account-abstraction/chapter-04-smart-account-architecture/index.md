# 第 4 章 智能账户架构：模块、Session Key 与恢复

## 本章要解决什么

本章打开智能账户的黑盒：模块化架构怎样拆分验证与执行、Session Key 怎样把权限收进边界、社交恢复与多签怎样设计，以及 EIP-1271 怎样让合约账户对外「签名」。

## 读完后你应该会什么

- 区分 validator、executor、fallback 与 hook 模块的职责
- 设计一条包含范围、有效期、限额与撤销的 Session Key 策略
- 说清社交恢复与多签的流程和攻击面
- 实现或校验 EIP-1271 合约签名

## 本章核心概念

- **模块化账户**：把验证、执行、扩展入口拆成模块的智能账户架构，核心账户只负责存储与调度。
- **Validator 模块**：判断签名或操作是否有效的模块，可对应 ECDSA、Passkey、多签或 Session Key。
- **Session Key**：带有目标、函数、额度、有效期与撤销机制受限权限的临时密钥。
- **EIP-1271**：合约签名验证标准，通过 `isValidSignature` 返回固定魔数来声明签名有效。

## 本章目录

1. [智能账户架构：模块、Session Key 与恢复](./smart-account-architecture)
2. [练习题](./exercises)
3. [项目实践](./practice)
4. [延伸阅读](./reading)
5. [参考答案](./solutions)

## 练习与实践入口

读完主文后完成 [练习题](./exercises)，再按 [项目实践](./practice) 写一份 Session Key 策略并实现最小验证器。最后到 [参考答案](./solutions) 核对。

## 延伸阅读入口

[延伸阅读](./reading) 收录 EIP-1271、ERC-7579、ERC-6900、EIP-712 与 Safe 合约仓库。
