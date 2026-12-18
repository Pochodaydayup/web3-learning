# 第 3 章练习题参考答案：Script、部署与验证

## 概念题

1. **部署脚本是工程资产，因为它是可 review、可重放、可版本控制的部署定义。** 它把合约顺序、参数、权限和检查从个人记忆变成团队可见的代码。
2. **「部署可复现」指同一份代码、配置、工具链和输入能够重放出相同的部署序列与可核对结果。** 脚本需先模拟、再广播、最后校验状态并记录地址和参数。
3. **因为广播成功只说明字节码上链，不说明 owner、初始化参数和依赖地址正确。** 只有部署后断言与记录通过，系统才算进入可用状态。
4. **环境差异必须显式配置并由 `block.chainid` 等断言校验，不能靠记忆切换。** RPC、链、账户或依赖地址一旦串环境，广播后往往不可逆。

## 分析题

1. **靠手写命令和聊天记录部署，会把关键输入变成不可追踪的临时信息。**
   - 容易复制错 RPC、私钥或依赖地址，甚至把测试网参数发到主网。
   - 没有脚本就没有可 review 的调用顺序和初始化检查，漏步很难发现。
   - 命令历史不构成事实记录，三个月后无法回答地址、参数、版本和权限来源。
   - 失败后无法稳定重放，也无法判断是链、账户、参数还是合约逻辑的问题。
2. **测试网部署成功但没核对 owner 与初始化参数，说明「字节码存在」不等于「系统就绪」。**
   - owner 可能仍是部署者、零地址或测试账号，权限边界与设计不符。
   - 初始化参数可能填错，导致费率、上限、资产地址或初始供应量错误。
   - 未初始化或重复初始化会让前端和集成方基于错误状态联调。
   - 此时应补做状态断言、记录与验证，必要时重新部署或由权限账户修复。
3. **清晰的部署路径会降低团队协作成本，因为所有人围绕同一套输入和输出工作。**
   - 开发、审计、前端和运维都能从脚本和记录中找到地址、参数与权限。
   - 测试网演练与主网发布走同一条流程，差异集中在配置，演练才有效。
   - 新人无需询问作者就能模拟部署，事故时也能快速对齐版本与交易。
   - 源码验证、地址登记和前端配置可以共用一份可信来源，减少手工分叉。

## 代码题

1. **标准部署脚本先校验环境，再广播部署。** `script/DeployVault.s.sol` 示例：
   ```solidity
   import { Script } from "forge-std/Script.sol";
   import { console2 } from "forge-std/console2.sol";
   import { Vault } from "../src/Vault.sol";

   contract DeployVault is Script {
       function run() external returns (Vault vault) {
           require(block.chainid == vm.envUint("CHAIN_ID"), "wrong chain");
           address admin = vm.envAddress("ADMIN");
           address asset = vm.envAddress("ASSET");
           require(asset.code.length > 0, "asset missing");
           uint256 pk = vm.envUint("DEPLOYER_PRIVATE_KEY");
           vm.startBroadcast(pk);
           vault = new Vault(admin, asset);
           vm.stopBroadcast();
           console2.log("Vault", address(vault));
       }
   }
   ```
   生产环境应优先使用 `--keystore`、硬件钱包或多签流程，不把真实私钥写入提交文件。
2. **在广播后立即读取关键状态并断言。** 将以下检查接在 `vm.stopBroadcast()` 之后：
   ```solidity
   require(address(vault).code.length > 0, "no code");
   require(vault.admin() == admin, "admin mismatch");
   require(vault.asset() == asset, "asset mismatch");
   require(vault.initialized(), "not initialized");
   console2.log("chainId", block.chainid);
   console2.log("admin", vault.admin());
   ```
   然后运行 `forge script script/DeployVault.s.sol:DeployVault --rpc-url "$SEPOLIA_RPC_URL"` 先模拟，确认后再加 `--broadcast --verify`。
3. **环境参数说明按「变量名、来源、校验、保密」四列维护。** 示例 `.env.example` 只提交变量名：
   ```bash
   # 复制为 .env.sepolia 后填写，禁止提交真实值
   CHAIN_ID=11155111
   SEPOLIA_RPC_URL=
   ADMIN=
   ASSET=
   DEPLOYER_PRIVATE_KEY=
   ETHERSCAN_API_KEY=
   ```
   说明文档要写清：`CHAIN_ID` 与 RPC 必须匹配，`ADMIN` 与 `ASSET` 由发布配置复核，私钥与 API Key 通过本地安全存储或 CI 密钥注入，缺失时脚本应直接失败而不是使用危险默认值。

## 实践验收清单

- [ ] 已为现有 Foundry 项目补全部署脚本，模拟执行无 revert。
- [ ] 脚本显式读取并校验 `CHAIN_ID`、RPC、owner、依赖地址等环境参数。
- [ ] 广播前完成一次 dry-run，核对调用序列、目标链、参数和 gas 量级。
- [ ] 广播后自动或手工校验 owner、初始状态和关键地址配置。
- [ ] 部署记录包含地址、交易哈希、chainId、参数、commit/tag 与验证链接。
- [ ] 源码验证使用的编译器设置、构造参数与部署时完全一致。
- [ ] 环境参数说明列出变量名、来源、校验规则和保密方式，不提交真实密钥。
- [ ] 文档写清失败的止损顺序：先停后续初始化，再核对链与参数，最后决定修复或重部署。
