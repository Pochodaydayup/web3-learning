# 第 2 章练习题参考答案：Opcode 与调用上下文

## 概念题

1. **调用上下文最重要的字段是当前代码与 storage、`address(this)`、`msg.sender`、`msg.value`、calldata 和静态标记。** 它们共同决定这一帧以谁的身份、读写谁的状态、能执行哪些操作。
2. **`CALL` 执行目标代码并切换为目标地址的 storage、地址与发送者；`DELEGATECALL` 执行目标代码但保留当前合约的 storage、`address(this)`、`msg.sender` 和 `msg.value`。** 前者换上下文，后者只换代码。
3. **因为任何中间合约调用下一跳时，都会成为对方的直接 `msg.sender`。** 原始用户可能被 Router 遮蔽；代理通过 `delegatecall` 保留原始发送者，权限设计必须明确采用哪种语义。
4. **opcode 分类帮助工程师把 trace 读成调用树、存储写入、上下文切换和失败边界。** 不需要背完整表，但按类别看指令能解释代理、重入、静态调用和 revert 的真实原因。

## 分析题

1. **代理模式让实现代码修改代理状态，是因为它通过 `DELEGATECALL` 执行。**
   - `DELEGATECALL` 从实现地址取 runtime code，但 `address(this)`、storage 和余额都属于代理。
   - 因此实现里的状态变量会按实现的布局写入代理的 slot，而不是实现自己的存储。
   - 实现构造函数不会在代理上下文执行，初始化必须由代理通过 `initialize` 完成。
   - 代价是代理与实现必须保持存储布局兼容，且不能把 `DELEGATECALL` 目标交给任意用户控制。
2. **只看最终报错会漏掉调用链，因为外层错误可能只是中间层重新包装的症状。**
   - trace 能显示入口、每层调用类型、调用者与被调用者，以及最深失败帧在哪里。
   - 若某层是 `STATICCALL`，写状态会直接 revert；若是 `DELEGATECALL`，状态归属仍是调用者。
   - 还能判断上层是原样冒泡、捕获后继续，还是转换成自己的错误，避免把排查方向指错。
   - 因此应先按调用跳转定位原因帧，再回到外层看错误传播和状态边界。
3. **调用上下文是读安全事故复盘的通用坐标系，因为多数事故都发生在信任边界或上下文切换处。**
   - `msg.sender` 混淆可解释代理权限、可信转发器和 `tx.origin` 钓鱼。
   - `DELEGATECALL` 与 storage 归属可解释代理存储碰撞、任意调用和初始化劫持。
   - 外部调用交出控制权可解释重入、回调修改状态和只读接口被误用。
   - 用「谁的代码、谁的状态、谁的身份、何时交出控制权」复盘，比只记攻击交易哈希更容易迁移到新协议。

## 代码题

1. **对比 `call` 与 `delegatecall` 后状态落在哪个合约。**
   ```solidity
   contract Logic {
       uint256 public value;
       function set(uint256 v) external { value = v; }
   }
   contract Caller {
       uint256 public value;
       address public logic;
       function viaCall(uint256 v) external { Logic(logic).set(v); }
       function viaDelegate(uint256 v) external {
           (bool ok, ) = logic.delegatecall(
               abi.encodeWithSelector(Logic.set.selector, v)
           );
           require(ok, "delegate failed");
       }
   }
   ```
   测试断言：调用 `viaCall(7)` 后 `Logic(logic).value() == 7` 而 `Caller.value() == 0`；调用 `viaDelegate(7)` 后 `Caller.value() == 7` 而 `Logic(logic).value()` 不变。
2. **用注释标注一段调用链中每一跳的上下文变化。**
   ```text
   depth 0：EOA -> Proxy::deposit{value: 1 ether}()
             code=Proxy storage=Proxy sender=EOA value=1 ether
   depth 1：Proxy fallback -> DELEGATECALL Impl
             code=Impl storage=Proxy address(this)=Proxy
             sender=EOA value=1 ether
   depth 2：Impl::deposit -> CALL Token::transfer
             code=Token storage=Token address(this)=Token
             sender=Proxy value=0
   ```
   记录重点是：进入实现时状态归属仍为 Proxy，普通 `CALL` 到 Token 后才切换为 Token 自己的 storage。
3. **给最小代理写一页上下文说明并附骨架。**
   ```solidity
   contract SimpleProxy {
       address public immutable impl;
       constructor(address impl_) { impl = impl_; }
       fallback() external payable {
           (bool ok, bytes memory ret) = impl.delegatecall(msg.data);
           if (!ok) assembly { revert(add(ret, 32), mload(ret)) }
           assembly { return(add(ret, 32), mload(ret)) }
       }
   }
   ```
   说明中写明：用户调代理，代理 `fallback` 保留原 calldata；实现代码在代理的 storage、`address(this)`、`msg.sender` 和 `msg.value` 下执行；成功返回原始数据，失败冒泡原始 revert data。真实项目还需 EIP-1967 槽、管理员与升级保护。

## 实践验收清单

- [ ] 完成 A 调 B 的最小实例，记录每一步的执行地址、`msg.sender` 和状态归属。
- [ ] 完成 proxy 与 implementation 的最小实例，并记录 `delegatecall` 前后上下文差异。
- [ ] 调用上下文对照表包含直接调用、Router 转发、代理委托和只读调用四类场景。
- [ ] 已用 trace 抓取实际调用路径，核对每层 `CALL`、`DELEGATECALL` 或 `STATICCALL`。
- [ ] 调用路径图标明控制权切换位置和失败回滚边界。
- [ ] 对比复盘解释 `call` 与 `delegatecall` 的危险面：权限、storage 布局、目标可信度和 `msg.value` 复用。
- [ ] 能回答「同一段 Vault 代码在三种调用方式下，`msg.sender`、`msg.value` 与 storage 各是谁」。
