# 第 8 章练习题参考答案：代码自省、EXTCODE 与 SELFDESTRUCT

## 概念题

1. **`address.code.length` 只回答「此刻该地址有多少字节 runtime code」。** 它不回答对方是不是人、是否值得信任、业务逻辑是否在别处，也不保证以后仍是这段代码。
2. **因为「当前无代码」可能来自普通 EOA、构造中的合约、CREATE2 反事实地址、预编译、已自毁旧合约或尚未部署地址。** 而 EOA 也可通过 EIP-7702 委托代码，所以无代码不能代表稳定身份。
3. **构造器阶段执行的是 init code，runtime code 要等 init code 成功返回后才写入。** 此时账户已存在、`msg.sender` 是合约地址，但 `code.length == 0`、`codehash` 为空代码哈希，因此 `isContract` 会误判。
4. **因为 EIP-3529 取消了自毁退款，EIP-6780 又让长期合约调用 `SELFDESTRUCT` 只转走余额、不删除代码和 storage。** 它不能再充当彻底清理或同地址重部署工具。

## 分析题

1. **用「禁止合约地址」防机器人只能挡住缺乏条件的普通合约，且会误伤正常智能钱包。**
   - 攻击合约可在 constructor 中调用目标，此时 `msg.sender.code.length == 0`，限制直接失效。
   - EIP-7702 委托后的 EOA 会呈现 23 字节委托指示符，反而被误判为合约而拒绝。
   - CREATE2 反事实钱包、预编译和未来部署地址也会破坏 EOA/合约二分。
   - 机器人完全可以使用普通 EOA，所以该限制无法形成安全边界；应改用签名、allowlist、proof-of-personhood 或经济约束。
2. **看到代理地址有代码就直接按实现源码理解，会把转发壳误当成完整业务逻辑。**
   - 代理 runtime 往往只有几十到几百字节，只负责读实现地址、`delegatecall` 转发和管理函数。
   - 它的 `codehash` 只对应代理自身，不反映实现升级后的代码变化，也不包含实现 storage 状态。
   - 必须进一步读 EIP-1967 实现槽、解析 EIP-1167 内嵌地址或查询 Beacon，才能找到实际逻辑层。
   - 升级后代理代码不变也可能改变业务行为，因此要同时核对实现 codehash、布局、初始化与管理员权限。
3. **旧文档说以后用 `SELFDESTRUCT` 彻底清理，在现代语义下已不成立。**
   - 对已经长期存在的合约，EIP-6780 之后 `SELFDESTRUCT` 只把余额转给目标并终止当前帧，代码和 storage 都保留。
   - 只有同一笔交易中创建的合约调用它，才可能删除代码和 storage；普通已部署合约不满足该条件。
   - 同地址 CREATE2 重新部署仍受「目标已有代码或 nonce」碰撞规则限制，不能靠自毁清空记忆。
   - 新设计应使用显式 `deactivate` 状态开关、权限暂停或迁移方案，不能依赖删除语义。

## 代码题

1. **写辅助函数同时观察 `code.length` 与 `codehash`。**
   ```solidity
   function observe(address target)
       external view returns (uint256 length, bytes32 codeHash)
   {
       length = target.code.length;
       codeHash = target.codehash;
       // 0 表示账户不存在或为空；空代码哈希表示账户存在但当前无代码
   }
   ```
   两者都只是当前状态快照：预编译 length 为 0 却可执行，代理有代码却不是业务实现，被 EIP-7702 委托的 EOA length 为 23。
2. **检查一个协议地址，判断它是代理、实现还是普通逻辑合约。**
   ```bash
   cast code "$ADDR" --rpc-url "$RPC_URL" | wc -c
   cast storage "$ADDR" 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc \
     --rpc-url "$RPC_URL"
   cast code "$IMPL" --rpc-url "$RPC_URL" | wc -c
   cast codehash "$IMPL" --rpc-url "$RPC_URL"
   ```
   判断步骤：先看 runtime 是否极短且以 EIP-1167 前缀开头；再读 EIP-1967 实现槽，非零则取后 20 字节为实现地址；核对实现地址有代码且 codehash 与审计构建一致。普通逻辑合约通常直接包含业务 selector 比较，且实现槽为空；Beacon 代理还要继续查 Beacon 的指向。
3. **为「禁止合约调用」写一段评审意见与绕过示例。**
   ```solidity
   contract Gate {
       function enter() external view {
           require(msg.sender.code.length == 0, "contracts not allowed");
       }
   }
   contract Bypass {
       constructor(Gate gate) { gate.enter(); } // 构造中 code.length 仍为 0
   }
   ```
   评审意见：该条件是伪安全边界，构造中合约可直接绕过，EIP-7702 与智能钱包会造成误伤，普通 EOA 机器人也无法防住。若只是体验提示需在文档说明局限；若用于领奖、治理或资金，必须替换为签名与 nonce 验证、allowlist、proof-of-personhood 或质押，并补构造中调用和 7702 场景测试。

## 实践验收清单

- [ ] 已选择一个 EOA、一个代理合约、一个实现或工厂地址并记录地址与网络。
- [ ] 三个地址均记录了 `code.length`、`codehash` 和部署交易或部署时间。
- [ ] 已说明哪些信息来自直接观察，哪些必须结合部署路径与协议结构推断。
- [ ] 代理与实现关系说明包含实现地址来源、升级方式和 codehash 核对方法。
- [ ] 已分析一个开源 `isContract` 或 `code.length` 片段，列出生命周期例外与误伤。
- [ ] 风险复盘给出替代机制，不把代码存在当成身份、意图或可信证明。
- [ ] 已补充 `SELFDESTRUCT` 现代语义说明，明确长期合约代码与 storage 不会被删除。
- [ ] 结论覆盖构造中合约、CREATE2 反事实地址、预编译和 EIP-7702 四类边界。
