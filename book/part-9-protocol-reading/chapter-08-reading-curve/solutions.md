# 第 8 章练习题参考答案：阅读 Curve

## 概念题

1. **因为 StableSwap 的全部设计都建立在“池内资产价格本应接近”的假设上。** 先确认资产关系（稳定币、锚定资产、包装资产）、池子类型（plain、metapool、StableSwapNG、CryptoSwap）和 `rates` 来源，才知道 `A`、`D`、滑点与脱锚风险该如何理解，也才知道该用哪套曲线。
2. **`A` 在“恒定和”与“恒定乘积”之间调节曲线形状。** `A` 越大，平衡附近曲线越平、滑点越低、越像恒定和；`A` 越小越像 `x × y = k`。所以它既是资本效率参数，也是风险参数：高 `A` 在脱锚时会更快让 LP 被换走健康资产，读时还要确认 `A_PRECISION` 与是否在 `ramp_A`。
3. **因为交易者路径只看到报价，LP 路径才看到价值如何产生、分配和受损。** LP 价值由 `D / totalSupply`（`virtual_price`）体现，手续费一部分留池归 LP、一部分记入 `admin_balances`；单边存取有失衡费；脱锚损失体现在 LP 持有的资产构成上，而不是 `swap` 输出里。
4. **`virtual_price` 是 LP 份额的内部名义价值尺。** 定义为 `D × 1e18 / totalSupply`，随手续费留存上升，可作为 LP 内部价值和 metapool 的 rate 输入；但它不是市场价格，脱锚时 `D` 按名义值计算可能不跌，且不含 admin fee，不能直接当抵押估值或跨池比较。

## 分析题

1. **这是 StableSwap 用“资产相关性假设”换低滑点的必然取舍。**
   - 平衡附近高 `A` 让曲线接近恒定和，资产轻微偏离时边际价格仍接近 1:1，滑点很低；
   - 极端偏离或脱锚时，曲线必须越来越像恒定乘积，滑点显著上升，单边操作还会叠加失衡费；
   - 更关键的是，高 `A` 会在脱锚初期仍按接近 1:1 报价，套利者持续用贬值资产换走池内健康资产，直到池子被大量失衡资产填满，LP 实际损失被放大。
2. **应把“治理控制面”当作系统假设与风险的一部分来读。**
   - “自动”只描述交易与定价路径，不覆盖参数和升级路径；要检查 `owner` / `admin` / `future_owner` 是谁，是否多签或时间锁；
   - 关键参数的修改速度决定 LP 风险：`ramp_A` 是否有合理时长、费率变更是否需提交与延迟生效、能否被紧急修改；
   - 要单独画一张权限表，标明谁能改 `A`、费率、提取 admin fee、迁移或升级池子；
   - 若控制权集中在少数角色且可快速改参数，结论应写成“去中心化定价 + 中心化参数治理”，而不是无条件相信宣传。
3. **会漏掉价值分配、LP 风险和系统扩展三个层面。**
   - 手续费路径：`fee` 如何从输出中扣除，多少留池归 LP，多少按 `admin_fee` 记入 `admin_balances` 并可被提取；
   - LP 路径：`add_liquidity` 按 `D` 增量铸份额、不平衡存入收失衡费，`remove_liquidity_one_coin` 单边取出有额外成本，按比例赎回则同步改变 `totalSupply` 与 `D`；
   - 资金效率与风险：`D`、`virtual_price` 如何随交易和存取变化，脱锚时名义价值与真实价值如何背离；
   - 扩展与版本：metapool 的 `rates` 依赖 base pool 的 `virtual_price`，风险会嵌套传导；不同版本的费率与参数机制也有差异。

## 代码题

1. Curve 源码阅读路线图：

   ```text
   1. 先确认池型与资产关系：plain / metapool / StableSwapNG / CryptoSwap，资产是稳定币还是锚定衍生品，rates 来自哪里。
   2. 看核心状态：balances、xp（归一化余额）、amp、fee、admin_fee、admin_balances、totalSupply。
   3. 看数学骨架：get_D(xp, amp)、get_y(i, j, x, xp, amp)、get_virtual_price() = D × 1e18 / totalSupply。
   4. 追三条主流程：exchange、add_liquidity、remove_liquidity / one_coin / imbalance。
   5. 看控制面：owner / admin / future_owner、ramp_A、费率提交与延迟生效。
   6. 最后看 metapool 的 base pool 依赖与版本差异，再读优化与边界实现。
   ```
2. classic StableSwap 的核心状态与关键入口（简化）：

   ```solidity
   contract StableSwap {
       uint256[2] public balances;          // 池内各币记账余额（LP 可分享部分）
       uint256 public amp;                  // 放大系数 A × A_PRECISION
       uint256 public fee;                  // 交易费率（1e10 精度）
       uint256 public admin_fee;            // 手续费中归 admin 的比例
       uint256[2] public admin_balances;    // admin 待提取手续费
       uint256 public totalSupply;          // LP 份额总量

       function get_D(uint256[2] memory xp, uint256 _amp) internal view returns (uint256);
       function get_y(uint256 i, uint256 j, uint256 x, uint256[2] memory xp, uint256 _amp) internal view returns (uint256);
       function get_virtual_price() external view returns (uint256); // D * 1e18 / totalSupply
       function exchange(int128 i, int128 j, uint256 dx, uint256 min_dy) external;
       function add_liquidity(uint256[2] memory amounts, uint256 min_mint_amount) external;
       function remove_liquidity(uint256 amount, uint256[2] memory min_amounts) external;
       function remove_liquidity_one_coin(uint256 amount, int128 i, uint256 min_amount) external;
       function ramp_A(uint256 _future_A, uint256 _future_time) external; // 仅 admin
   }
   ```
3. 一页 LP 视角笔记：

   ```text
   初始：存入 1,000 USDC + 1,000 USDT → 2,000 LP，D ≈ 2,000，virtual_price = D / totalSupply ≈ 1.0。
   手续费积累：每笔 exchange 从输出扣 fee；留给 LP 的部分留在池内，D 上升而 totalSupply 不变，
     virtual_price 缓慢上升；admin 部分记入 admin_balances，不进入 LP 可分享的 D。
   流动性操作：按比例 add / remove 时 D 与 totalSupply 同步变化，virtual_price 基本不变；
     单边存入或单边取出会改变失衡并收取失衡费，费用归 LP，但 LP 自身承担失衡与滑点。
   失衡与脱锚：失衡时换稀缺资产更贵；若某币脱锚，高 A 让套利者按接近 1:1 换走健康币，
     LP 的 virtual_price 可能看似稳定，但真实可赎回资产价值已下降。
   结论：LP 收益来自手续费与失衡费，风险来自 A 假设破裂、资产脱锚与 metapool 的嵌套传导。
   ```

## 实践验收清单

- [ ] 选择一个 Curve 或稳定交换实现，并注明池型（plain / metapool / StableSwapNG 等）与版本。
- [ ] 写清了池子的资产关系假设、核心参数（`A`、`fee`、`admin_fee`、`rates`）及来源。
- [ ] 有一张源码阅读结构图，标出交易、LP、fee、admin 四条路径。
- [ ] 三条主流程笔记覆盖 `swap` / `add liquidity` / `remove liquidity` 各自读写哪些状态。
- [ ] 写清了 `virtual_price` 的计算、上升原因以及为什么它不等于市场价格。
- [ ] 有一份 stable-swap 风险总结，覆盖高 `A` 脱锚、失衡费、admin 权限与 metapool 传导。
- [ ] 能指出至少一处与普通恒定乘积 AMM 的核心差异，并解释原因。
