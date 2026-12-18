# 第 2 章练习题参考答案：AMM 与流动性池设计

## 概念题

1. **AMM 没有名为 `price` 的状态变量，价格来自储备比例和曲线公式。** 恒定乘积池的价格是 `y / x` 的读数，真实成交均价则取决于沿曲线移动的规模与手续费。
2. **交易量相对池子深度越大，沿曲线移动越远，滑点就越高。** 池内储备越浅，同样数量的输入占当前储备比例越高，输出越不成正比，价格影响也越明显。
3. **LP 提供可交换深度，并按份额共同持有池子资产、分享手续费。** 同时 LP 也承担资产价格变化带来的无常损失、套利再平衡和合约风险，不是固定收益存款人。
4. **手续费直接影响用户实际到手数量和 LP 收入，是成交体验的一部分。** 手续费会先作用于输入或输出，再与价格影响叠加；比较池子时必须同时看费率与深度，不能只看其中一个。

## 分析题

1. 大额 swap 在浅池子中滑点明显，是因为恒定乘积曲线是非线性的：
   - 池子只有 `100 ETH + 200,000 USDC` 时，卖出 `10 ETH` 已占 ETH 储备的 10%，成交均价约 1813，而池内初始价格是 2,000；
   - 同样卖 `10 ETH` 到 `1,000 ETH + 2,000,000 USDC` 的深池，成交均价约 1974；
   - 因此流动性不是“池子大不大”的固定标签，而是“在目标交易规模下曲线能把价格推多远”。
2. 把 LP 理解成“存钱自动挖收益”遗漏了所有权和风险：
   - LP token 代表按当前储备比例赎回一篮子资产的权利，价格变化后拿回的资产组合会改变；
   - 价格上涨时套利者会换走升值资产，LP 相对单纯持有两种资产可能出现无常损失；
   - APY 还受手续费交易量、激励代币价格和合约安全影响，不能把展示年化当成保证收益。
3. 只展示报价而不解释滑点和深度，会让用户把“池内价格”误当成成交价：
   - 用户可能用 `输入量 × 池内价格` 估算到手，却忽略自己这笔大单的价格影响与手续费；
   - 基于错误预期设置的 `amountOutMin` 会导致交易必然 revert，或在容忍过宽时被三明治；
   - 正确界面应同时展示基于当前储备模拟的预计输出、价格影响、手续费和最小收到量。

## 代码题

1. 最小池子状态图可以按“储备、曲线、输出与下一次报价”组织：
   ```mermaid
   graph TD
     A["reserve0 = x，reserve1 = y"] --> B["不变量 k = x × y"]
     B --> C["用户输入 Δx"]
     C --> D["Δx_eff = Δx × (1 - fee)"]
     D --> E["输出 Δy = y × Δx_eff / (x + Δx_eff)"]
     E --> F["更新储备：x'=x+Δx，y'=y-Δy，k'≥k"]
     F --> G["池内价格变为 y'/x'，LP 份额按比例持有新储备"]
   ```
2. 一次 swap 的前后变化可以用整数公式复现：
   ```solidity
   function getAmountOut(uint amountIn, uint reserveIn, uint reserveOut)
       internal pure returns (uint amountOut)
   {
       uint amountInWithFee = amountIn * 997; // 0.3% 手续费
       amountOut = (amountInWithFee * reserveOut)
           / (reserveIn * 1000 + amountInWithFee);
   }
   // 示例：100 ETH / 200,000 USDC，输入 10 ETH：
   // amountOut ≈ 18,132.2 USDC；池子收到完整 10 ETH，
   // 输出按 9.97 ETH 定价，手续费留在池中使 k 略增。
   ```
   说明中要分别写出：交易前储备、扣费后的有效输入、输出公式、用户实际收到的数量、新储备与新池内价格，并强调结果按整数向下取整。
3. 最小 AMM 示例应标出核心状态和事件：
   ```solidity
   contract MiniPool {
       address public token0;
       address public token1;
       uint112 public reserve0;
       uint112 public reserve1;
       uint256 public totalSupply;
       mapping(address => uint256) public balanceOf;

       event Mint(address indexed provider, uint256 amount0, uint256 amount1, uint256 shares);
       event Burn(address indexed provider, uint256 amount0, uint256 amount1, uint256 shares);
       event Swap(address indexed sender, uint256 amount0In, uint256 amount1In,
                  uint256 amount0Out, uint256 amount1Out, address indexed to);
       event Sync(uint112 newReserve0, uint112 newReserve1);
   }
   ```

## 实践验收清单

- [ ] 选择了一个真实 AMM 页面和一笔具体 swap 案例，并记录输入资产与输出资产。
- [ ] 记录了滑点设置、手续费提示、报价时间和所在区块，便于复现当时状态。
- [ ] 已写出交易前后储备变化、实际输出、成交均价与池内新价格的计算或模拟结果。
- [ ] 池子状态图明确标出了储备、总份额、LP 份额、手续费与 `k` 约束。
- [ ] 滑点与深度复盘区分了自身价格影响、手续费、市场波动和可能的排序竞争。
- [ ] 若实现了最小模拟脚本，计算结果与链上公式在整数舍入口径下保持一致。
- [ ] 前端体验建议同时展示预计得到、最小收到、价格影响与手续费，而非只给一个报价。
