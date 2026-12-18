# 案例 02：Parity 多签钱包（2017）——一次没锁上的初始化，和一个被删掉的库

> 说明：本文不包含可直接执行的攻击代码；金额与时间采用公开报道的常见口径，均为近似值。

## 一句话

2017 年，Parity 多签钱包先后遭遇两起源于初始化与 `delegatecall` 设计的事故：7 月，攻击者调用未受保护的 `initWallet` 夺取钱包所有权，转走约 15 万 ETH；11 月，有人对库合约本身调用 `initWallet` 并触发 `kill()`，库合约自毁，依赖它的约 51 万 ETH 被冻结。

## 背景与系统结构

Parity 多签钱包（Parity Wallet）是 2017 年广泛使用的智能合约多签钱包：一笔转账需要若干所有者中的指定数量确认后才能执行。

它的架构很有代表性：

- **钱包合约（Wallet）**：每个用户部署一个很薄的代理合约，只保存自己的状态（所有者、所需签名数、每日限额等），并负责把调用转发出去。
- **共享库合约（WalletLibrary）**：所有钱包共用一份逻辑代码。钱包合约的 fallback 函数用 `delegatecall` 把调用转发给库合约。
- **`delegatecall` 的语义**：代码来自库合约，但读写的 storage 是钱包自己的。也就是说，库合约里每一个 `public`／`external` 函数，本质上都是钱包对外暴露的入口。
- **初始化**：因为钱包是代理模式，部署时不由 constructor 直接写全部状态，而是调用库合约里的 `initWallet(owners, required, daylimit)` 完成初始化。

简化后的关系：

```text
用户钱包（Wallet 代理）
  storage：m_owners / m_numOwners / m_required / m_daylimit ...
  fallback() → WalletLibrary.delegatecall(msg.data)

WalletLibrary（共享库合约）
  代码：initWallet / kill / 多签执行 ...
  自己也有 storage（它本身也是一个可被直接调用的合约）
```

理解这两起事件，关键是先记住一个区别：

| 时间 | 被攻击的对象 | 直接原因 | 后果 |
|---|---|---|---|
| 2017 年 7 月 19 日 | 已经初始化过的钱包合约 | `initWallet` 可以再次调用，所有者被覆盖 | 约 15 万 ETH 被转走（当时约 3000 万美元） |
| 2017 年 11 月 6 日 | 库合约 `WalletLibrary` 本身 | 库合约从未初始化，被调用 `initWallet` 后又被 `kill()` | 约 51.3 万 ETH 被冻结（当时约 1.5 亿美元） |

## 攻击步骤

### 第一起：2017 年 7 月，夺权并转走约 15 万 ETH

1. 攻击者盯上了使用旧版 `WalletLibrary`、已经部署且持有资金的多签钱包。
2. 攻击者直接向钱包合约发送一笔调用，调用的是 `initWallet`，参数里把所有者设为攻击者自己，所需签名数设为 1。
3. 钱包的 fallback 用 `delegatecall` 把这次调用转发给库合约；代码在库合约里执行，修改的却是钱包自己的 storage。
4. 因为 `initWallet` 没有「只能初始化一次」的检查，也没有权限限制，调用成功：钱包的 `m_owners` 被覆盖，`m_required` 变成 1。
5. 攻击者以唯一所有者的身份发起转账，把钱包里的 ETH 转走。据公开报道，三只钱包合计约 15 万 ETH 被盗，当时价值约 3000 万美元。
6. 白帽组织（White Hat Group）随后用同样的方法把其余受影响钱包中的资金转移到了安全地址，避免损失继续扩大。

```text
// 简化示意：库合约里的初始化函数（真实代码更复杂）
function initWallet(owners, required, daylimit):
    // 缺失：if (m_numOwners > 0) revert
    // 缺失：只有部署者或当前所有者才能调用
    m_owners = owners
    m_numOwners = owners.length
    m_required = required
    m_daylimit = daylimit

// 钱包合约的转发逻辑（代理）
fallback():
    WalletLibrary.delegatecall(msg.data)   // 改的是钱包自己的 storage
```

### 第二起：2017 年 11 月，库合约自毁，约 51 万 ETH 被冻结

1. 11 月 6 日，一名用户（链上标识为 `devops199`）直接调用库合约 `WalletLibrary` 的 `initWallet`，把自己设成库合约的所有者。
2. 库合约自身的 storage 里 `m_numOwners` 一直是 0——它作为「代码仓库」从未被初始化，所以「未初始化才允许初始化」的检查在它自己身上反而通过了。
3. 随后，调用库合约里受 `onlymanyowners` 保护的 `kill(接收地址)`。此时调用者是唯一所有者，所需签名数为 1，权限检查通过。
4. `kill()` 调用 `selfdestruct`，库合约的代码被删除。
5. 所有通过 `delegatecall` 依赖这个库的钱包，fallback 转发到一个已经没有代码的地址，调用全部失败。钱包的 storage 和余额还留在链上，但再也没有任何函数能操作它们。
6. 据公开报道，约 587 个钱包、约 51.3 万 ETH（当时约 1.5 亿美元）被冻结。之后虽有 EIP-999 等提案试图通过协议升级恢复库代码，但未被采纳，这些资金至今无法取回。

```text
// 简化示意：库合约自己有 storage，也能被直接调用
WalletLibrary.initWallet([attacker], 1, 0)   // 库自己的 m_numOwners == 0 → 通过
WalletLibrary.kill(attacker)                 // onlymanyowners 检查通过
    → selfdestruct(attacker)                 // 库合约代码被删除

// 此后：
wallet.fallback() → delegatecall(已无代码的库) → 失败
// 状态还在，资金还在，但再也无法转出
```

两起事件都不是「密码学被攻破」，而是**初始化入口和库合约的权限边界没有设计好**。第一起是「初始化的门没锁」，第二起是「共享的钥匙串本身可以被毁掉」。

## 根因分析

**根因一：初始化入口缺少一次性保护与权限检查。** `initWallet` 是公开函数，既没有「未初始化才能调用」的 guard，也没有 `onlyOwner`。第一起里，已初始化的钱包能被再次初始化；第二起里，未初始化的库合约自己成了最好的目标。

**根因二：`delegatecall` 放大了入口面。** 代理把库代码当成自己的代码执行，库合约里每一个公开函数都是钱包的入口。设计者只想着「正常用户会调多签执行」，没有把 `initWallet`、`kill` 这些函数当作钱包的潜在入口来审查。

**根因三：共享库合约被当成纯代码，而不是高价值特权合约。** `WalletLibrary` 有自己的 storage，可被任何人直接调用，却包含了 `selfdestruct` 这种毁灭性操作。一旦它被销毁，所有依赖它的钱包一起失效——影响面不是「一个合约」，而是「所有代理」。

失效的假设清单：

1. 「钱包部署时已经初始化过，之后不会再有人调用 `initWallet`。」——链上没有「之后」，任何地址随时可以调。
2. 「库合约只是代码仓库，没有资产，所以不需要保护。」——库合约有 storage；它的代码是所有钱包共享的资产。
3. 「调用库合约只能通过钱包的 `delegatecall`。」——库合约本身也是链上合约，能被直接调用。
4. 「初始化是部署流程的一部分，不会成为攻击入口。」——初始化函数是完整的攻击面。

## 修复与教训

**当时的处理**：7 月事件后，Parity 发布了带初始化检查的新版库合约并迁移部分钱包；11 月库合约被销毁后，Parity 提出过通过协议层恢复库代码的方案（如 EIP-999），但社区未达成一致，被冻结的资金没有找回。

**今天重新设计时的常见修复方向**：

- 使用 OpenZeppelin 的 `Initializable`（`initializer` 修饰符）或自定义初始化标记，保证初始化只能执行一次。
- 逻辑合约／库合约自身在 constructor 中调用 `_disableInitializers()`，锁死它的初始化入口，防止别人直接初始化实现合约。
- 初始化要么加上权限，要么在与部署同一笔交易里原子完成，不能留下「任何人都能抢先初始化」的窗口。
- 共享库合约里禁止 `selfdestruct`；升级、销毁、提款这类高影响操作改用多签 + 时间锁。
- 代理模式下审查所有 public／external 函数：它通过代理执行时，权限与影响是什么？

工程检查清单：

- [ ] 所有 `initialize` 都有一次性 guard，并测试「第二次调用一定 revert」。
- [ ] 实现合约和库合约在构造函数里调用 `_disableInitializers()`，防止被直接初始化。
- [ ] 共享库／逻辑合约里不放 `selfdestruct`，不保留任何能删除代码或清空状态的无保护入口。
- [ ] 代理模式下列出库合约的所有公开函数，逐个标注「谁可以调、通过代理调用时能改什么状态」。
- [ ] 部署脚本对「是否已初始化」做链上断言，并把未初始化合约纳入监控。
- [ ] 废弃或升级库合约前，评估所有依赖合约是否还能动、资金是否可恢复。

## 对应章节

- [第 4 章 升级、代理与初始化风险](/part-6-security/chapter-04-upgrade-proxy-and-init-risks/)：代理、初始化与存储边界。
- [第 2 章 签名、重放与 Delegatecall](/part-6-security/chapter-02-signatures-replay-and-delegatecall/)：`delegatecall` 到底改谁的 storage。
- [第 4 章 升级模式与初始化](/part-2-solidity/chapter-04-upgradeability-and-initialization/)：Initializer 的正确写法。
- [第 8 章 代码自省、EXTCODE 与 SELFDESTRUCT](/part-4-evm/chapter-08-code-introspection-extcode-and-selfdestruct/)：`selfdestruct` 之后，调用会发生什么。
- [第 3 章 存储布局与 Slot](/part-4-evm/chapter-03-storage-slots-and-layout/)：`.call`／`delegatecall` 下 storage 属于谁。
- [第 6 章 监控、响应与运营安全](/part-6-security/chapter-06-monitoring-response-and-operational-security/)：事故响应与治理提案。

## 思考题

1. 7 月的事件里，钱包在部署时确实「初始化过」。为什么再次调用 `initWallet` 还能成功？这说明「只能初始化一次」应该由哪一部分代码来保证？
2. 11 月的事件里，误操作者没有拿走任何钱，为什么损失反而更大？如果 `kill()` 放在单独的管理合约里，而不是共享库里，结果会有什么不同？
3. 假设你接手一个使用 `delegatecall` 的钱包，你会如何列出它的「全部攻击面」？哪些函数会被你单独标红？
