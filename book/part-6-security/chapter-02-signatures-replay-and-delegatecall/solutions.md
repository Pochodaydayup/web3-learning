# 第 2 章练习题参考答案：签名、重放与 Delegatecall

## 概念题

1. **直接答案**：重放的本质是签名摘要没有完整绑定使用上下文，使同一份有效签名在另一条链、另一个合约、另一个动作或同一环境的第二次调用中仍然通过验证。**一句为什么**：ECDSA 只证明“谁签了摘要”，授权范围必须由摘要字段和链上状态共同定义。
2. **直接答案**：`nonce` 保证同一份授权或同一序号只能使用一次，`deadline` 限制授权必须在此之前提交，过期即失效。**一句为什么**：前者防同环境重复使用，后者防旧签名被无限期延迟执行，二者解决的问题不同。
3. **直接答案**：`delegatecall` 在调用方上下文中执行目标代码，会读写调用方的 storage，并保留调用方的 `address(this)`、`msg.sender` 和 `msg.value`；普通 `call` 则在目标合约自己的上下文中执行。**一句为什么**：目标代码因此可以借调用方身份修改其全部状态，错误实现的影响远大于一次隔离调用。
4. **直接答案**：代理的实现地址决定哪段代码操作全部历史状态，而初始化决定谁获得管理员与升级权限；前者是持续控制面，后者是首次开机边界。**一句为什么**：升级管理员可以替换任意逻辑，未锁定的初始化又可能被抢先接管，两者失守都可能导致整库被控。

## 分析题

1. 这份白名单签名会被多种方式复用：
   - 同一用户可以在同一合约反复提交同一签名，若合约没有 nonce 或已使用记录，就能无限次铸造或领取；
   - 若另一条链或另一个部署使用相同签名者和相同哈希结构，签名可能跨链、跨合约继续有效；
   - 没有 `deadline` 时，旧签名可在规则改变后仍被使用；没有动作字段时，还可能被挪到另一个收货人或操作入口。
2. 允许管理员随时改成任意地址是最高级别的中心化风险：
   - 管理员私钥泄露或被钓鱼，攻击者可直接升级到恶意实现，转走全部资产或修改权限，无需寻找业务漏洞；
   - 没有多签、时间锁或升级延迟，用户无法在看到升级后提前退出；
   - 即使管理员诚实，代码也无法证明升级内容安全；应要求多签与时间锁、公开升级事件、代码验证、最小权限和应急暂停。
3. 两者都在把某种能力授予某个主体，而不只是执行一次函数调用：
   - 签名一旦被接受，就相当于用户授权某人替其执行某个动作，权限边界由摘要字段和 nonce 决定；
   - `delegatecall` 则把代码执行权交给目标实现，而执行结果落在代理的状态、身份和资产上；
   - 因此两者都要审查“谁获得了什么范围内的权力、权力何时失效、越界时由谁阻止”。

## 代码题

1. 思路：用 EIP-712 域分隔符绑定链与合约，再把动作、nonce、deadline 放进结构体摘要；消费 nonce 必须在外部交互前完成。
   ```solidity
   struct Redeem {
       address to;
       uint256 amount;
       uint256 nonce;
       uint256 deadline;
   }
   function redeem(Redeem calldata r, bytes calldata sig) external {
       require(block.timestamp <= r.deadline, "expired");
       require(!usedNonce[r.to][r.nonce], "nonce used");
       bytes32 structHash = keccak256(abi.encode(
           keccak256("Redeem(address to,uint256 amount,uint256 nonce,uint256 deadline)"),
           r.to, r.amount, r.nonce, r.deadline
       ));
       bytes32 digest = _hashTypedDataV4(structHash); // 域含 name、version、chainId、verifyingContract
       require(ECDSA.recover(digest, sig) == signer, "bad sig");
       usedNonce[r.to][r.nonce] = true; // 验签通过后消耗 nonce，且在外部交互之前
       token.safeTransfer(r.to, r.amount);
   }
   ```
   片段未展开的域分隔符、`usedNonce` 与 `_hashTypedDataV4` 应由经过审计的 EIP-712 基类或库提供，不能漏掉 `chainId` 和验证合约地址。
2. 思路：让代理与逻辑合约的 slot 布局对齐，用户调用代理后，`delegatecall` 修改的是代理的 `value`，不是逻辑合约自身的状态。
   ```solidity
   contract Logic {
       uint256 public value; // slot 0
       function setValue(uint256 v) external { value = v; }
   }
   contract Proxy {
       uint256 public value;  // slot 0：与 Logic 对齐
       address public impl;   // slot 1
       constructor(address impl_) { impl = impl_; }
       fallback() external payable {
           (bool ok, ) = impl.delegatecall(msg.data);
           require(ok, "delegatecall failed");
       }
   }
   ```
   生产代理还应使用标准 ERC-1967 命名空间避免与业务槽碰撞，并严格保护升级入口、初始化与实现地址。
3. 思路：构造“过期”和“重放”两条失败路径，分别断言拒绝，并用修复后的回归测试永久保留。
   ```solidity
   function test_rejectsExpiredAndReplay() public {
       uint256 nonce = voucher.nextNonce(alice);
       bytes memory sig = _signRedeem(alice, 1 ether, nonce, 100);
       vm.warp(101);
       vm.expectRevert("expired");
       voucher.redeem(_request(alice, 1 ether, nonce, 100), sig);

       vm.warp(10);
       voucher.redeem(_request(alice, 1 ether, nonce, 100), sig); // 首次成功
       vm.expectRevert("nonce used");
       voucher.redeem(_request(alice, 1 ether, nonce, 100), sig); // 重放失败
   }
   ```
   还应补充跨链、跨合约或跨入口的重放测试，并确认测试中的签名与摘要字段完全同口径。

## 实践验收清单

- [ ] 边界审查表列出签名绑定的域名、动作、参数、nonce、deadline；或代理的实现地址、管理员、初始化与存储布局。
- [ ] 至少完成 2 条失败路径测试，覆盖过期、重放、越权升级、重复初始化或跨上下文复用中的实际风险项。
- [ ] 重放测试验证了 nonce 只能在链上消耗一次，且消耗发生在外部调用之前。
- [ ] 代理测试确认初始化和升级入口受权限保护，实现合约自身的初始化已被禁用。
- [ ] 对实现地址变更进行了存储布局对比并用旧状态演练升级，一页复盘说明最易忽略的边界与改进。
- [ ] 审查记录明确了哪些权限仍依赖管理员或签名者，以及对应的多签、时间锁和密钥管理措施。
