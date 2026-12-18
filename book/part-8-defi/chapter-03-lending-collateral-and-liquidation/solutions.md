# 第 3 章练习题参考答案：借贷、抵押与清算

## 概念题

1. **链上借贷没有身份征信和司法追偿，只能靠超额抵押先锁定担保。** 抵押价值高于债务并留出价格缓冲，即使借款人违约，清算也能覆盖债务，使协议不依赖信用。
2. **LTV 管开仓最多能借多少，清算阈值决定何时被算作不安全，健康因子衡量离清算线的距离。** LTV 通常低于清算阈值；健康因子按清算阈值折算抵押价值再除以债务，低于 1 即进入可清算区。
3. **清算奖励给外部清算者提供执行激励，但过高会伤害借款人和系统稳定。** 没有奖励就无人愿意承担 gas 与滑点；奖励过高会让借款人被过度惩罚，增加挤兑和坏账风险，也削弱借款意愿。
4. **价格决定抵押估值、可借额度、健康因子和清算价，是整套借贷状态的外部前提。** 预言机高估或低估会放大杠杆、错误清算或积累坏账，因此价格源和更新窗口就是风险边界。

## 分析题

1. 高波动小市值资产设为高抵押因子会引入多重风险：
   - 价格下跌时健康因子迅速跌破 1，抵押品流动性差又卖不出足够价值，容易产生坏账；
   - 浅池现货易被操纵，攻击者可推高估值借走资金，或压低价格触发错误清算；
   - 高抵押因子还会鼓励用户借满，参数调整和集中清算可能形成连锁反应，应降低 LTV、设置借贷上限和隔离模式。
2. 短时间剧烈波动下被清算，要同时检查价格源、参数和激励：
   - Oracle 若使用低流动性现货、更新滞后或单块尖峰，可能给出失真价格，使本应健康的仓位被清算；
   - 清算阈值与 LTV 间距过小、借款利率或债务累积会让用户几乎没有缓冲；
   - 清算奖励和 close factor 又会吸引机器人竞价，拥堵时可能先发生过度清算或部分清算后仍不健康，因此需核对清算前 HF、价格时间戳与后续恢复情况。
3. 只允许一次性全额清算会带来工程与市场问题：
   - 大额抵押品一次卖出会形成巨大滑点，借款人被过度惩罚，甚至卖出所得不足以覆盖债务；
   - 清算者需要更大资金或闪电贷，参与门槛升高，竞争减少，拥堵时反而无人及时清算；
   - 因此多采用部分清算与上限控制，让仓位渐进恢复，同时仍需防止多次清算摩擦与坏账。

## 代码题

1. 简化 `borrow` 流程应按“价格、估值、额度、状态”顺序校验：
   ```solidity
   function borrow(uint256 amount) external {
       (uint256 collPrice, uint256 debtPrice) = oraclePrices(); // 统一精度
       require(collPrice > 0 && debtPrice > 0, "invalid price");
       uint256 collValue = collateral[msg.sender] * collPrice / 1e18;
       uint256 newDebtValue = (debt[msg.sender] + amount) * debtPrice / 1e18;
       uint256 maxBorrow = collValue * ltv / 10_000;
       require(newDebtValue <= maxBorrow, "exceeds borrow limit");
       require(debt[msg.sender] + amount <= borrowCap, "exceeds cap");
       debt[msg.sender] += amount;
       // 更新利率索引并转出借款资产
   }
   ```
2. 简化 `liquidate` 流程要核验健康度、限制偿还、同步转移抵押并发出事件：
   ```solidity
   function liquidate(address user, uint256 repayRequested) external {
       require(healthFactor(user) < 1e18, "position healthy");
       (uint256 dPrice, uint256 cPrice) = oraclePrices();
       uint256 maxRepay = debt[user] * closeFactor / 10_000;
       uint256 repay = repayRequested > maxRepay ? maxRepay : repayRequested;
       uint256 seize = repay * dPrice * (10_000 + liquidationBonus)
           / (cPrice * 10_000);
       require(seize <= collateral[user], "collateral too low");
       transferFrom(msg.sender, debtAsset, repay);   // 1. 清算者还债
       debt[user] -= repay;                           // 2. 减少债务
       collateral[user] -= seize;                     // 3. 扣除抵押
       transfer(msg.sender, collateralAsset, seize);  // 4. 转移抵押与奖励
       emit Liquidated(user, msg.sender, repay, seize);
   }
   ```
3. 真实借贷协议的风险字段可按业务意义整理：
   ```markdown
   | 前端字段 | 对应业务意义 | 用户应看到的解释 |
   | --- | --- | --- |
   | Health Factor | 按清算阈值折算的抵押价值 ÷ 债务价值 | 小于 1 时任何人可发起清算 |
   | Borrow Limit | 抵押价值 × LTV 减去已有债务 | 只代表开仓上限，不等于安全额度 |
   | Liquidation Threshold | 计算 HF 时抵押品计入的比例 | 越高表示相同抵押可支撑更多债务 |
   | Liquidation Price | 使 HF 恰好等于 1 的抵押资产价格 | 价格来源与债务变化都会移动该值 |
   | Price Source | 协议实际读取的 Oracle 或 TWAP | 过期、异常或单源操纵会影响所有指标 |
   ```

## 实践验收清单

- [ ] 选择了一个真实借贷界面或公开 demo，并记录一个具体仓位的抵押资产、数量与借款。
- [ ] 记录了仓位的健康度或同类指标，以及协议实际使用的价格来源说明。
- [ ] 用公式复算了至少一次健康因子和简化清算价，并标明价格与参数假设。
- [ ] 健康度变化图覆盖抵押涨价、抵押跌价、追加借款和部分还款四种情形。
- [ ] 对每种变化都能解释影响的是分子、分母还是清算阈值，而不仅写“风险变高”。
- [ ] 最小脚本或伪代码完整展示了“抵押 → 借款 → 价格变化 → 健康度下降 → 清算”的流转。
- [ ] 明确指出协议参数、Oracle 和清算激励中，哪一个最容易在压力时放大风险。
