# 第 1 章练习题参考答案：安全审查基础

## 概念题

1. **直接答案**：重入的核心成因是合约在状态尚未更新、旧假设仍然成立时，把控制权交给了外部地址，对方在回调中再次进入同一逻辑。**一句为什么**：外部调用会打断“读状态到改状态”的原子假设，攻击者便能重复使用尚未扣减的余额或权限。
2. **直接答案**：权限控制决定谁可以改费率、提款、升级、暂停或授予角色，本质上是在用代码分配系统治理权和信任边界。**一句为什么**：一个入口漏检就可能让普通地址获得管理员能力，影响整个协议而非单个功能。
3. **直接答案**：验签只证明某个地址签过某个摘要，不能说明它授权了哪条链、哪个合约、哪种动作、几次以及到何时有效。**一句为什么**：摘要缺少上下文，合法签名就会被重复提交、跨链或跨函数复用。
4. **直接答案**：`delegatecall` 执行目标代码时保留当前合约的 storage、地址和调用上下文，目标代码可以任意改写当前合约的状态与权限。**一句为什么**：它把“代码来源”与“状态归属”拆开，一次错误升级或初始化就可能影响整个协议。

## 分析题

1. 攻击者会部署一个实现 `receive()` 或 `fallback()` 的合约：
   - 先存入少量 ETH 再调用 `withdraw`；银行先 `call` 转钱，控制权转入回调，回调趁余额未清零再次调用 `withdraw`，循环直到余额或 gas 耗尽；
   - 修复应改用 CEI 顺序先清零再转账，配合重入锁或 pull 提款，并验证外部失败时状态回滚正确。
2. 这类漏洞往往比复杂攻击更致命，因为入口简单且影响是系统级的：
   - 任意地址都能调用管理员函数，直接改极端费率、替换收款地址或停掉关键功能，往往无需资金与时序条件，机器人会快速扫描；
   - 根源是把“管理权限存在”误当成“权限已受保护”，审查时应先列出每个改状态入口的 `msg.sender` 与角色校验。
3. 单池现货价格会随储备比例瞬间变化，闪电贷则消除了资金门槛：
   - 攻击者借入大额资产并在池中 swap，推高或压低抵押品的即时价格，受害协议同交易读取后被扭曲的价格，错误放贷或清算；
   - 攻击者再通过反向交易或变现路径回收资金，归还贷款后保留差额；防护应使用抗操纵价格源、TWAP、多源校验、保守 LTV 与敞口上限。

## 代码题

1. 思路：对比“先交互后记状态”和“先检查、先更新状态、最后交互”的顺序。
   ```solidity
   contract Bank {
       mapping(address => uint256) public balances;
       function withdrawBad() external {
           uint256 amount = balances[msg.sender];
           require(amount > 0, "no balance");
           (bool ok, ) = msg.sender.call{value: amount}(""); // 控制权先交出
           require(ok, "send failed");
           balances[msg.sender] = 0;                        // 回调时余额仍大于 0
       }
       function withdrawGood() external {
           uint256 amount = balances[msg.sender];
           require(amount > 0 && amount <= address(this).balance, "bad");
           balances[msg.sender] = 0;                         // Effects：先扣账
           (bool ok, ) = msg.sender.call{value: amount}(""); // Interactions：后转账
           require(ok, "send failed");
       }
   }
   ```
   生产代码还应加入重入保护或采用 pull 提款，并用攻击合约测试验证重入会被拒绝。
2. 思路：按最小权限拆分角色，管理入口必须显式检查角色，而不是依赖调用者“应该不会乱调”。
   ```solidity
   import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
   contract Config is AccessControl {
       bytes32 public constant FEE_ADMIN = keccak256("FEE_ADMIN");
       uint16 public constant MAX_FEE_BPS = 100;
       uint16 public feeBps;
       event FeeUpdated(uint16 newFee);
       constructor() {
           _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
           _grantRole(FEE_ADMIN, msg.sender);
       }
       function setFeeBps(uint16 newFee) external onlyRole(FEE_ADMIN) {
           require(newFee <= MAX_FEE_BPS, "fee too high");
           feeBps = newFee;
           emit FeeUpdated(newFee);
       }
   }
   ```
   若权限只属于一个简单 owner，也可使用 `Ownable` 的 `onlyOwner`；关键是部署、交接和撤权流程同样受控。
3. 思路：签名摘要除题目要求字段外，还应绑定验证合约地址；以下为便于阅读的编码示例，生产环境优先采用 EIP-712。
   ```solidity
   struct Authorization {
       uint256 chainId;
       address user;
       bytes32 action;
       uint256 deadline;
       uint256 nonce;
   }
   function digest(Authorization calldata a) public view returns (bytes32) {
       return keccak256(abi.encode(
           "MyProtocol:v1", address(this), a.chainId, a.user,
           a.action, a.deadline, a.nonce
       ));
   }
   ```
   合约还需校验 `block.chainid == a.chainId`、`block.timestamp <= a.deadline` 和 nonce 未使用，并在外部调用前消耗 nonce。

## 实践验收清单

- [ ] 安全审查清单列出核心状态与高危函数，并逐个写明“谁能调用、改动什么、是否外部调用”。
- [ ] 每个外部调用都检查了状态更新顺序，明确采用 CEI、重入守卫或 pull 模式中的哪一种防护。
- [ ] 若存在签名授权，摘要已绑定链 ID、验证合约、动作用途、参数、nonce 和 deadline。
- [ ] 若依赖外部价格或喂价，文档写清了来源、更新频率、可信假设以及失效时的处理。
- [ ] 至少完成 3 条失败路径测试，覆盖越权、重入、重放/过期或价格异常中的高风险项。
- [ ] 一页复盘指出了自己原先最容易忽略的边界，并对应到具体检查项或测试改进。
