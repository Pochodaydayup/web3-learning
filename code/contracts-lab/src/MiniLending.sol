// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface ILendingToken {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

interface PriceOracle {
    /// @notice 返回资产以 USD 计价的价格，固定为 1e18 精度。
    function getPrice(address asset) external view returns (uint256);
}

/// @title MiniLending
/// @notice 教学用超额抵押借贷：存入抵押品、借款、还款与清算。
/// @dev 价格为 1e18 精度的 USD 价格，由外部 PriceOracle 注入。
///      若直接信任可被单笔交易操纵的现货价，攻击者会抬高抵押价多借或压低价格触发清算。
///      真实协议需要 TWAP 或多源预言机、新鲜度检查、利息、清算系数和坏账处理。
///      对应卷八第 3、4 章以及卷六第 3 章。
contract MiniLending {
    uint256 public constant PRECISION = 1e18;
    uint256 public constant MAX_LTV = 75e16; // 最高可借价值为抵押价值的 75%。
    uint256 public constant LIQUIDATION_THRESHOLD = 80e16; // 健康因子所用的 80% 阈值。
    uint256 public constant LIQUIDATION_BONUS = 5e16; // 清算者获得 5% 的抵押品奖励。

    ILendingToken public immutable collateralToken;
    ILendingToken public immutable debtToken;
    PriceOracle public immutable oracle;

    mapping(address => uint256) public collateral;
    mapping(address => uint256) public debt;

    event CollateralDeposited(address indexed user, uint256 amount);
    event Borrowed(address indexed user, uint256 amount);
    event Repaid(address indexed user, uint256 amount);
    event Liquidated(address indexed liquidator, address indexed borrower, uint256 debtRepaid, uint256 collateralSeized);

    error ZeroAddress();
    error ZeroAmount();
    error InvalidPrice(address asset);
    error TokenTransferFailed();
    error ExceedsMaxLtv(uint256 maxBorrowValue, uint256 attemptedDebtValue);
    error NoDebt();
    error PositionHealthy(uint256 healthFactorValue);
    error LiquidationTooSmall();

    constructor(address collateralAsset, address debtAsset, PriceOracle priceOracle) {
        if (collateralAsset == address(0) || debtAsset == address(0) || address(priceOracle) == address(0)) {
            revert ZeroAddress();
        }
        collateralToken = ILendingToken(collateralAsset);
        debtToken = ILendingToken(debtAsset);
        oracle = priceOracle;
    }

    /// @notice 存入抵押品，合约通过 transferFrom 拉取代币。
    function depositCollateral(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();

        collateral[msg.sender] += amount;
        emit CollateralDeposited(msg.sender, amount);
        if (!collateralToken.transferFrom(msg.sender, address(this), amount)) {
            revert TokenTransferFailed();
        }
    }

    /// @notice 借出债务代币；新债务价值不能超过抵押价值的 MAX_LTV。
    function borrow(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();

        uint256 newDebt = debt[msg.sender] + amount;
        uint256 maxBorrowValue_ = maxBorrowValue(msg.sender);
        uint256 newDebtValue = _valueOf(address(debtToken), newDebt);
        if (newDebtValue > maxBorrowValue_) {
            revert ExceedsMaxLtv(maxBorrowValue_, newDebtValue);
        }

        debt[msg.sender] = newDebt;
        emit Borrowed(msg.sender, amount);
        if (!debtToken.transfer(msg.sender, amount)) revert TokenTransferFailed();
    }

    /// @notice 偿还债务；amount 超过当前债务时，只扣取实际欠款。
    function repay(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();

        uint256 currentDebt = debt[msg.sender];
        if (currentDebt == 0) revert NoDebt();
        uint256 repayAmount = amount > currentDebt ? currentDebt : amount;

        debt[msg.sender] = currentDebt - repayAmount;
        emit Repaid(msg.sender, repayAmount);
        if (!debtToken.transferFrom(msg.sender, address(this), repayAmount)) {
            revert TokenTransferFailed();
        }
    }

    /// @notice 健康因子低于 1e18 时，清算者代还债务并按比例获得含奖励的抵押品。
    function liquidate(address borrower, uint256 repayAmount) external {
        if (borrower == address(0)) revert ZeroAddress();
        if (repayAmount == 0) revert ZeroAmount();

        uint256 hf = healthFactor(borrower);
        if (hf >= PRECISION) revert PositionHealthy(hf);

        uint256 currentDebt = debt[borrower];
        if (currentDebt == 0) revert NoDebt();
        uint256 actualRepay = repayAmount > currentDebt ? currentDebt : repayAmount;

        uint256 repayValue = _valueOf(address(debtToken), actualRepay);
        uint256 seizeValue = (repayValue * (PRECISION + LIQUIDATION_BONUS)) / PRECISION;
        uint256 seizeAmount = (seizeValue * PRECISION) / _price(address(collateralToken));

        uint256 available = collateral[borrower];
        if (seizeAmount > available) seizeAmount = available;
        if (seizeAmount == 0) revert LiquidationTooSmall();

        debt[borrower] = currentDebt - actualRepay;
        collateral[borrower] = available - seizeAmount;
        emit Liquidated(msg.sender, borrower, actualRepay, seizeAmount);

        if (!debtToken.transferFrom(msg.sender, address(this), actualRepay)) {
            revert TokenTransferFailed();
        }
        if (!collateralToken.transfer(msg.sender, seizeAmount)) {
            revert TokenTransferFailed();
        }
    }

    function collateralValue(address user) public view returns (uint256) {
        return _valueOf(address(collateralToken), collateral[user]);
    }

    function debtValue(address user) public view returns (uint256) {
        return _valueOf(address(debtToken), debt[user]);
    }

    function maxBorrowValue(address user) public view returns (uint256) {
        return (collateralValue(user) * MAX_LTV) / PRECISION;
    }

    /// @notice 健康因子以 1e18 为 1.0；无债务时返回最大值，低于 1e18 时可清算。
    function healthFactor(address user) public view returns (uint256) {
        uint256 userDebtValue = debtValue(user);
        if (userDebtValue == 0) return type(uint256).max;
        return (collateralValue(user) * LIQUIDATION_THRESHOLD) / userDebtValue;
    }

    function _valueOf(address asset, uint256 amount) internal view returns (uint256) {
        return (amount * _price(asset)) / PRECISION;
    }

    function _price(address asset) internal view returns (uint256 price) {
        price = oracle.getPrice(asset);
        if (price == 0) revert InvalidPrice(asset);
    }
}
