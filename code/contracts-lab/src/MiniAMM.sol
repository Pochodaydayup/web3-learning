// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IAMMToken {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/// @title MiniAMM
/// @notice 教学用恒定乘积 AMM：x * y = k，swap 收取 0.3% 手续费。
/// @dev 池子没有 price 变量，价格由 reserve0 与 reserve1 的比值隐含决定。
///      输入越大，成交均价相对当前价格越差，这就是曲线带来的价格影响。
///      手续费按 997/1000 计入公式，输出后新储备的乘积不会小于交易前。
contract MiniAMM {
    uint256 public constant FEE_NUMERATOR = 997;
    uint256 public constant FEE_DENOMINATOR = 1000;
    uint256 public constant MINIMUM_LIQUIDITY = 1_000;

    IAMMToken public immutable token0;
    IAMMToken public immutable token1;
    uint256 public reserve0;
    uint256 public reserve1;
    uint256 public totalSupply;
    mapping(address => uint256) public lpBalances;

    event Mint(address indexed provider, uint256 amount0, uint256 amount1, uint256 liquidity);
    event Burn(address indexed provider, uint256 amount0, uint256 amount1, uint256 liquidity);
    event Swap(address indexed sender, address indexed tokenIn, uint256 amountIn, uint256 amountOut, address indexed to);

    error ZeroAddress();
    error ZeroAmount();
    error IdenticalTokens();
    error InvalidToken(address token);
    error InsufficientLiquidity();
    error InsufficientShares(uint256 available, uint256 requested);
    error InsufficientOutput();
    error SlippageExceeded(uint256 minimum, uint256 actual);
    error TokenTransferFailed();

    constructor(address token0_, address token1_) {
        if (token0_ == address(0) || token1_ == address(0)) revert ZeroAddress();
        if (token0_ == token1_) revert IdenticalTokens();
        token0 = IAMMToken(token0_);
        token1 = IAMMToken(token1_);
    }

    function getReserves() external view returns (uint256, uint256) { return (reserve0, reserve1); }

    /// @dev 首次按 sqrt(amount0 * amount1) 铸造 LP 份额并永久锁定 MINIMUM_LIQUIDITY；
    ///      后续按当前储备比例铸造。只拉取实际用到的数量，避免多余资金被捐给池子。
    function addLiquidity(uint256 amount0, uint256 amount1) external returns (uint256 used0, uint256 used1, uint256 liquidity) {
        if (amount0 == 0 || amount1 == 0) revert ZeroAmount();

        uint256 supply = totalSupply;
        if (supply == 0) {
            uint256 initialLiquidity = _sqrt(amount0 * amount1);
            if (initialLiquidity <= MINIMUM_LIQUIDITY) revert InsufficientLiquidity();

            used0 = amount0;
            used1 = amount1;
            liquidity = initialLiquidity - MINIMUM_LIQUIDITY;
            lpBalances[address(0)] = MINIMUM_LIQUIDITY;
            totalSupply = initialLiquidity;
        } else {
            uint256 liquidity0 = (amount0 * supply) / reserve0;
            uint256 liquidity1 = (amount1 * supply) / reserve1;
            liquidity = liquidity0 < liquidity1 ? liquidity0 : liquidity1;
            if (liquidity == 0) revert InsufficientLiquidity();

            used0 = (liquidity * reserve0) / supply;
            used1 = (liquidity * reserve1) / supply;
            if (used0 == 0 || used1 == 0) revert InsufficientLiquidity();
            totalSupply = supply + liquidity;
        }
        lpBalances[msg.sender] += liquidity;
        reserve0 += used0;
        reserve1 += used1;
        emit Mint(msg.sender, used0, used1, liquidity);

        if (!token0.transferFrom(msg.sender, address(this), used0)) revert TokenTransferFailed();
        if (!token1.transferFrom(msg.sender, address(this), used1)) revert TokenTransferFailed();
    }

    /// @dev 按 LP 份额占比赎回两种资产；minAmount0 与 minAmount1 用于限制滑点。
    function removeLiquidity(uint256 liquidity, uint256 minAmount0, uint256 minAmount1) external returns (uint256 amount0, uint256 amount1) {
        if (liquidity == 0) revert ZeroAmount();

        uint256 shares = lpBalances[msg.sender];
        if (shares < liquidity) revert InsufficientShares(shares, liquidity);

        uint256 supply = totalSupply;
        amount0 = (liquidity * reserve0) / supply;
        amount1 = (liquidity * reserve1) / supply;
        if (amount0 == 0 || amount1 == 0) revert InsufficientLiquidity();
        if (amount0 < minAmount0) revert SlippageExceeded(minAmount0, amount0);
        if (amount1 < minAmount1) revert SlippageExceeded(minAmount1, amount1);

        lpBalances[msg.sender] = shares - liquidity;
        totalSupply = supply - liquidity;
        reserve0 -= amount0;
        reserve1 -= amount1;
        emit Burn(msg.sender, amount0, amount1, liquidity);

        if (!token0.transfer(msg.sender, amount0)) revert TokenTransferFailed();
        if (!token1.transfer(msg.sender, amount1)) revert TokenTransferFailed();
    }

    /// @dev 根据当前储备计算扣费后的输出；手续费保留在池内，归全部 LP 所有。
    function getAmountOut(address tokenIn, uint256 amountIn) public view returns (uint256 amountOut) {
        if (amountIn == 0) revert ZeroAmount();
        bool zeroForOne = tokenIn == address(token0);
        if (!zeroForOne && tokenIn != address(token1)) revert InvalidToken(tokenIn);

        (uint256 reserveIn, uint256 reserveOut) = zeroForOne
            ? (reserve0, reserve1)
            : (reserve1, reserve0);
        if (reserveIn == 0 || reserveOut == 0) revert InsufficientLiquidity();

        uint256 amountInWithFee = amountIn * FEE_NUMERATOR;
        amountOut = (amountInWithFee * reserveOut) / (reserveIn * FEE_DENOMINATOR + amountInWithFee);
    }

    /// @dev 用 tokenIn 换出另一种代币；amountOutMin 是滑点保护，输出不足时回滚。
    function swap(address tokenIn, uint256 amountIn, uint256 amountOutMin, address to) external returns (uint256 amountOut) {
        if (to == address(0)) revert ZeroAddress();

        amountOut = getAmountOut(tokenIn, amountIn);
        if (amountOut == 0) revert InsufficientOutput();
        if (amountOut < amountOutMin) revert SlippageExceeded(amountOutMin, amountOut);

        bool zeroForOne = tokenIn == address(token0);
        if (zeroForOne) {
            reserve0 += amountIn;
            reserve1 -= amountOut;
        } else {
            reserve1 += amountIn;
            reserve0 -= amountOut;
        }
        emit Swap(msg.sender, tokenIn, amountIn, amountOut, to);

        if (!IAMMToken(tokenIn).transferFrom(msg.sender, address(this), amountIn)) {
            revert TokenTransferFailed();
        }
        IAMMToken tokenOut = zeroForOne ? token1 : token0;
        if (!tokenOut.transfer(to, amountOut)) revert TokenTransferFailed();
    }

    /// @dev 巴比伦平方根，向下取整，用于计算首次流动性份额。
    function _sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) { z = 1; }
    }
}
