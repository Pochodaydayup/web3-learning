# 案例 08：Wormhole（2022）——少校验一个账户，Solana 端铸出 12 万枚无抵押 wETH

> 说明：本文不包含可直接执行的攻击代码；金额与时间采用公开报道的常见口径，均为近似值。

## 一句话

2022 年 2 月，攻击者利用 Wormhole 在 Solana 端 `verify_signatures` 中未校验 `sysvar` 账户身份的问题，让程序相信「守卫已经签名」，从而在没有锁定任何资产的情况下于 Solana 铸出约 12 万枚 wETH（当时约 3.2 亿美元）。

## 背景与系统结构

Wormhole 是一个跨链消息桥，核心概念是 VAA（Verified Action Approval，已验证动作批准）：

1. 用户在源链发起跨链操作（例如把 ETH 锁进桥合约）；
2. 一群「守卫者」（guardians）观察到这笔操作，并对消息（VAA）签名；
3. 目标链上的桥合约／程序验证 VAA 上的守卫签名，验证通过后解锁或铸造对应资产。

因此，**VAA 的签名验证是整座桥的最高信任边界**：谁能伪造一份验证通过的 VAA，谁就能凭空铸造或解锁资产。

Solana 端有一个和 EVM 很不相同的模型，需要先理解：

- Solana 程序本身不保存「所有状态」，一次调用需要读写的账户都由调用者在指令里显式传入；
- 程序不能假设「传进来的账户一定对」，必须自己检查每个账户的地址、owner、PDA 派生关系和数据内容；
- Wormhole 的 Solana 程序里有一个 `verify_signatures` 指令，用来校验 VAA 上的守卫签名。它需要读取「指令 sysvar」（`sysvar::instructions`）来做指令内省，确认当前交易里确实有一条 Ed25519 签名验证指令，且验证的消息就是这份 VAA。

简化后的信任链：

```text
Ethereum 端锁定 ETH  ──▶  守卫者观察并签名 VAA  ──▶  Solana 端 verify_signatures 验证  ──▶  铸造 wETH
                                                        │
                                                        └─ 需要读取 sysvar::instructions 来确认
                                                           「交易里确实验证过守卫签名」
```

资产守恒的假设是：「Solana 上铸造的每一枚 wETH，都对应 Ethereum 端锁定的 1 枚 ETH」。

## 攻击步骤

1. 攻击者研究 Solana 端 `verify_signatures` 的实现，发现它读取 `sysvar::instructions` 时直接使用了调用者传入的账户，没有校验这个账户的地址是否真的是 Solana 的指令 sysvar，也没有校验它是否属于系统 sysvar 程序。
2. 攻击者构造一笔交易，在指令里传入一个自己控制的伪造账户。这个账户的数据被精心编码，伪装成「当前交易中存在一条针对某份 VAA 的 Ed25519 签名验证指令，且守卫公钥和签名都匹配」。
3. `verify_signatures` 读取了这份伪造的 sysvar 数据，相信「守卫已经签过这份 VAA」，于是验证通过，VAA 被程序接受。
4. 攻击者拿着被伪造的 VAA 调用 Solana 端的桥接完成逻辑，在没有向桥存入任何 ETH 的情况下，铸出约 120,000 枚 wETH（据公开报道，当时价值约 3.2 亿美元）。
5. 攻击者随后尝试把 wETH 跨链转出／变现。事件发生后，Wormhole 团队紧急修复了 Solana 端程序，补上对 sysvar 账户的校验；其投资方 Jump Crypto 向协议注入约 12 万 ETH 以补足 1:1 储备，避免用户挤兑（据公开报道）。

把关键节点整理成时间线：

| 时间（2022 年） | 事件 |
|---|---|
| 2 月 2 日 | 攻击者利用 `verify_signatures` 的校验缺失，在 Solana 端铸出约 12 万枚 wETH |
| 2 月 2～3 日 | Wormhole 修复程序并暂停相关功能；Jump Crypto 注入约 12 万 ETH 补足储备 |
| 后续 | 这起事件成为「Solana 账户校验」与「桥签名验证」的经典教材 |

用简化伪代码看「账户身份没校验」这件事：

```text
// 简化示意：Solana 程序需要自己校验每个传入账户的身份
function verify_signatures(accounts, vaa):
    sysvar = accounts[6]                    // 这个账户来自调用者
    // 缺失：require sysvar.key == sysvar::instructions::id()
    // 缺失：require sysvar.owner == sysvar_program
    for ix in instructions_from(sysvar):    // 读取的是账户里的数据
        if ix.programId == ED25519 and matches(ix, vaa):
            return true
    return false
```

> 这是对账户校验缺失的简化示意，不是 Solana 源码，也不是可执行攻击代码。

这里的关键不是「Ed25519 签名被伪造了」，而是**验证签名所需的前提——真实的 sysvar 数据——被替换成了攻击者伪造的数据**。程序以为自己在核查链上的真实指令，实际上读的是攻击者递过来的假证据。

## 根因分析

- **账户身份校验缺失（Solana 账户模型下的输入边界）**：Solana 程序需要读写哪些账户由调用者指定，程序必须检查每个账户的地址、owner 与派生关系。`verify_signatures` 信任了调用者传入的 sysvar 账户，没有确认它真的是系统 sysvar。
- **签名验证被绕过（验证前提被伪造）**：验签逻辑依赖指令内省来确认「交易里有一条 Ed25519 验证指令」。当内省的数据来源可以被伪造时，验签就变成了「听攻击者复述签名内容」。
- **跨链桥的信任根暴露在单一验证路径上**：VAA 验证是铸造／解锁的唯一凭证；这条路径上一旦存在缺口，资产守恒就被打破。验证逻辑也没有足够的「纵深防御」（例如独立校验、限额、暂停）。
- **缺少对铸造的速率约束**：即便处于正常流程，一次性铸出 12 万枚 wETH 这样的异常规模，也应该触发限额或暂停。

失效的假设清单：

1. 「调用者会传入正确的系统账户。」——不会，攻击者可以传任意账户。
2. 「账户数据长这样，就说明它是真的 sysvar。」——程序没有检查地址和 owner，数据可以伪造。
3. 「签名验证通过 = 资产有真实抵押。」——验证被绕过之后，铸造出来的 wETH 没有任何 ETH 支撑。
4. 「验证逻辑是纯数学，不会有配置问题。」——密码学实现之外，账户与输入校验同样是验证的一部分。

Solana 程序里常见的「应该校验什么」可以列成一张表：

| 传入账户 | 应该检查什么 | 漏检的后果 |
|---|---|---|
| `sysvar::instructions` | 地址必须等于系统的指令 sysvar，owner 必须是 sysvar 程序 | 可传入伪造账户，伪造「已验证签名」的数据 |
| guardian set | 地址须为受信任的配置账户或程序派生地址，数据须通过校验 | 可替换守卫公钥集合 |
| config／fee collector | 地址须为程序派生账户（PDA）且数据完整 | 可劫持配置或费用 |
| VAA／签名集合账户 | 与当前消息绑定、不可重放、状态未被使用过 | 可重放或伪造跨链消息 |

## 修复与教训

**当时的处理**：Wormhole 修复了 Solana 端程序，补上对 sysvar 账户的校验（要求它是指令 sysvar 并检查账户属性）；Jump Crypto 补足约 12 万 ETH 的储备，使 wETH 恢复 1:1 支撑（据公开报道）。

**今天重新设计时的常见修复方向**（对 Solana 程序与 EVM 合约都适用）：

- 对每一个外部传入的账户／参数，明确写出「它应该是什么地址、归谁所有、由哪个程序派生」，并在代码里显式校验。
- 使用框架提供的类型约束（例如 Anchor 的 `Sysvar<'info, Instructions>`、`Account<'info, T>`），让 owner 与地址检查成为默认行为。
- 对验证类函数写对抗性测试：传入假 sysvar、假 guardian set、owner 错误的账户、错链消息、重放消息，都必须失败。
- 为跨链桥的铸造／解锁逻辑设置速率限制、单笔限额、异常告警与熔断。
- 对验证逻辑做独立审计、属性测试与形式化验证，重点覆盖「验证绕过」。
- 持续做储备对账：链上流通量与储备资产是否保持 1:1。

工程检查清单：

- [ ] 把程序／合约的每个外部输入账户列成表，逐个标注校验条件（地址、owner、seeds、数据）。
- [ ] 禁止使用未校验的 sysvar／系统账户；必须使用框架类型或手动检查地址与 owner。
- [ ] 为签名验证函数写对抗性测试：假签名、假 sysvar、重放、错链、错 program id。
- [ ] 桥的铸币／解锁路径设置速率限制与熔断，异常铸造立即暂停。
- [ ] 对跨链验证代码做独立审计与属性测试，专门覆盖「验证绕过」。
- [ ] 持续监控铸造量与储备量的对账关系，打破 1:1 时立刻告警。

## 对应章节

- [第 2 章 签名、重放与 Delegatecall](/part-6-security/chapter-02-signatures-replay-and-delegatecall/)：签名到底绑定了什么，验签的边界在哪里。
- [第 7 章 Rollup、桥与结算层](/part-7-ethereum-internals/chapter-07-rollups-bridges-and-settlement/)：跨链桥的信任模型与资产守恒。
- [第 4 章 桥、提款与跨链消息](/part-13-l2-crosschain/chapter-04-bridges-and-withdrawals/)：桥的事故根因分类与验证者信任。
- [第 1 章 安全审查基础](/part-6-security/chapter-01-security-review-basics/)：把外部输入当作边界来审查。
- [第 5 章 安全测试与审计协作](/part-6-security/chapter-05-security-testing-and-audit-collaboration/)：验证逻辑的对抗性测试与审计。
- [第 2 章 公钥密码与签名：从 ECDSA 到 EIP-712](/part-12-cryptography-zk/chapter-02-signatures-and-ecdsa/)：签名验证的数学基础与常见误用。

## 思考题

1. 这次事件里 Ed25519 签名算法本身被攻破了吗？如果没有，攻击者到底「伪造」了什么？
2. Solana 的账户模型要求程序显式校验每个传入账户。如果把它类比到 EVM 的 `call`／`staticcall` 语境，你会怎么理解「sysvar 账户校验」？
3. 桥的铸造权是最高权限之一。你会如何设计一个桥，让单点验证失败不会立刻变成 12 万枚资产的无抵押增发？
