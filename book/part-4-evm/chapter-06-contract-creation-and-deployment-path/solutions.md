# 第 6 章练习题参考答案：合约创建与部署路径

## 概念题

1. **部署交易的目标地址为空，EVM 执行交易数据中的 init code，并在成功结束时把返回字节写入新地址。** 因此 constructor、状态初始化、gas 计费和 revert 都遵循一次完整的 EVM 执行规则，而不是简单上传文件。
2. **init code 负责部署期的一次性初始化并产出 runtime；runtime 是常驻地址、以后每次调用都执行的字节码。** constructor、构造参数读取和代码返回逻辑只属于 init code，不属于运行时接口。
3. **constructor 被编译进 init code，只在新地址创建上下文执行一次，部署后不在分发器中留下入口。** 它没有 selector、不能被再次调用，代理升级时实现的 constructor 也不会替代理执行。
4. **CREATE 的地址由创建者地址和 nonce 推导；CREATE2 的地址由 `0xff`、创建者、salt 和 init code 哈希推导。** 前者依赖创建顺序，后者依赖确定性输入，因此可提前预测地址。

## 分析题

1. **部署时 gas 很高但运行时函数调用正常，差异通常来自 init code 与 constructor 阶段。**
   - constructor 里的多次 storage 写入和循环会按正常 `SSTORE` 计费，且可能比部署字节码本身更贵。
   - 创建字节码和构造参数较大，提高部署 calldata 成本；runtime 存入链上还按代码大小收费。
   - 部署失败若发生在 runtime 超过 EIP-170 的 24 KiB 上限，也会表现为创建阶段 revert。
   - 部署 gas 是一次性成本，运行时函数只执行 runtime，所以运行调用可以保持正常。
2. **constructor 参数一改，部署交易数据必然变化；地址是否变化取决于创建方式。**
   - 构造参数经 ABI 编码后追加在 creation bytecode 末尾，所以部署交易的 `data` 长度和内容一定改变。
   - CREATE2 会把完整 init code（含追加参数）做哈希，因此参数变化会导致预测地址变化。
   - 普通 CREATE 的地址只看创建者与 nonce，参数本身不改变地址；但如果参数错误导致失败、重试或额外交易，nonce 前进后地址会变化。
   - 因此排查时要先确认是 EOA 直接 CREATE、工厂 CREATE，还是 CREATE2，再决定参数是否进入地址公式。
3. **factory 部署地址不符，应按创建者、nonce、salt 和 init code 四项逐一核对。**
   - 确认实际创建者是 factory 地址而不是 EOA；工厂部署时地址由 factory 的 nonce 或 salt 决定。
   - 普通 CREATE 要检查 factory 之前的创建交易，包括失败交易，因为每次创建都会消耗 nonce。
   - CREATE2 要核对 32 字节 salt 是否被截断或转换错误，以及目标地址是否已有代码或 nonce 导致碰撞失败。
   - 还要核对完整 init code：构造参数、Solidity 版本、优化设置或元数据变化都会改变 init code 哈希。

## 代码题

1. **画出普通合约从创建交易到可调用的完整路径。**
   ```text
   EOA 或 factory 发起创建交易：to = 空，data = creation bytecode + ABI 构造参数
     -> EVM 推导新地址并递增创建者 nonce
     -> 为新地址建立账户：nonce = 1，code 暂空
     -> 执行 init code：constructor 读写新地址 storage、计算 immutable
     -> CODECOPY 将嵌入的 runtime 拷到 memory
     -> RETURN(offset, size)，EVM 把返回字节写入新地址 code
     -> 之后调用只执行该 runtime code，不再执行 init code
   ```
2. **factory 用 CREATE2 部署带 owner 参数的子合约。**
   ```solidity
   contract Box {
       address public immutable owner;
       constructor(address owner_) payable { owner = owner_; }
   }
   contract Factory {
       function deploy(bytes32 salt, address owner_) external payable returns (address addr) {
           bytes memory initCode = abi.encodePacked(
               type(Box).creationCode,
               abi.encode(owner_)
           );
           assembly {
               addr := create2(callvalue(), add(initCode, 32), mload(initCode), salt)
           }
           require(addr != address(0), "deploy failed");
       }
   }
   ```
   创建由 Factory 发起，init code 在新 Box 地址上下文执行，最终 runtime 存在该地址；未来用户直接调用 Box 地址，`msg.sender` 是用户而不是 Factory。
3. **审查部署脚本，说明每项参数作用于创建流程的哪一段。**
   ```bash
   rg -n "new |env|broadcast|create2|salt|verify" script foundry.toml
   forge inspect Vault abi
   forge inspect Vault deployedBytecode | wc -c
   git log -1 --oneline
   git diff -- script/
   ```
   示例答案：`RPC/chainId` 决定在哪条链执行；部署账户决定创建者与 CREATE nonce；`value` 进入 init code 的 `msg.value`；constructor 参数追加到创建字节码末尾并写入初始 storage 或 immutable；`salt` 只在 CREATE2 中决定地址；编译器和优化设置改变 init code 与 runtime 长度及哈希。

## 实践验收清单

- [ ] 已找出项目中的 constructor 参数、部署脚本和 creation/deployed bytecode。
- [ ] 部署路径图标明交易发起者、init code、constructor、runtime 写入和后续调用。
- [ ] constructor 与 runtime 边界说明能解释参数在哪、constructor 为什么不能再次调用。
- [ ] 已记录一次部署的创建者、nonce 或 salt，并实际预测或核对地址。
- [ ] 若项目含 factory 或 proxy，已补扩展图说明谁发起创建、谁持有 runtime。
- [ ] 已用一个历史失败或参数填错的例子，定位失败发生在创建流程哪一阶段。
- [ ] 能解释同源码不同 immutable 或元数据为何会产生不同 `codehash`。
