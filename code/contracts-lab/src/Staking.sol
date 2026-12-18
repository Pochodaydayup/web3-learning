// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title Staking
/// @notice 教学用 ETH 质押与线性奖励分发，rewardRate 的单位是 wei/秒。
/// @dev 使用全局累加器 rewardPerTokenStored 加每用户 checkpoint 计算奖励。
///      不能在每个用户动作时遍历全部质押者：用户数增长会让 gas 线性上升，
///      最终可能超过区块 gas 上限，而且新用户不应获得加入前的奖励。
///      因此合约只存全局累计值，用户自己保存上次结算时的 checkpoint，单次操作 O(1)。
contract Staking {
    uint256 public constant REWARD_PRECISION = 1e18;

    uint256 public immutable rewardRate;
    uint256 public lastUpdateTime;
    uint256 public rewardPerTokenStored;
    uint256 public totalStaked;

    mapping(address => uint256) public stakedBalance;
    mapping(address => uint256) public userRewardPerTokenPaid;
    mapping(address => uint256) public rewards;

    event Staked(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event RewardPaid(address indexed user, uint256 reward);
    event RewardFunded(address indexed funder, uint256 amount);

    error ZeroAmount();
    error InsufficientStake(uint256 available, uint256 requested);
    error TransferFailed();

    /// @param initialRewardRate 每秒分发的奖励数量，单位为 wei。
    /// @dev 构造时附带的 ETH 作为奖励资金池；奖励资金是否充足由部署方负责。
    constructor(uint256 initialRewardRate) payable {
        rewardRate = initialRewardRate;
        lastUpdateTime = block.timestamp;
        if (msg.value > 0) {
            emit RewardFunded(msg.sender, msg.value);
        }
    }

    /// @dev 直接转入合约的 ETH 只补充奖励资金池，不会改变任何人的质押本金。
    receive() external payable {
        emit RewardFunded(msg.sender, msg.value);
    }

    modifier updateReward(address account) {
        rewardPerTokenStored = rewardPerToken();
        lastUpdateTime = block.timestamp;
        rewards[account] = earned(account);
        userRewardPerTokenPaid[account] = rewardPerTokenStored;
        _;
    }

    /// @notice 当前每个质押 wei 对应的累计奖励，放大 REWARD_PRECISION 倍保存。
    function rewardPerToken() public view returns (uint256) {
        if (totalStaked == 0) return rewardPerTokenStored;
        uint256 elapsed = block.timestamp - lastUpdateTime;
        return rewardPerTokenStored + (elapsed * rewardRate * REWARD_PRECISION) / totalStaked;
    }

    /// @notice 查询某地址截至当前已产生的全部奖励。
    function earned(address account) public view returns (uint256) {
        uint256 delta = rewardPerToken() - userRewardPerTokenPaid[account];
        return rewards[account] + (stakedBalance[account] * delta) / REWARD_PRECISION;
    }

    /// @notice 质押 ETH，先结算历史奖励，再增加质押余额。
    function stake() external payable updateReward(msg.sender) {
        if (msg.value == 0) revert ZeroAmount();

        totalStaked += msg.value;
        stakedBalance[msg.sender] += msg.value;
        emit Staked(msg.sender, msg.value);
    }

    /// @notice 提取部分或全部本金，并同时结清截至当前的全部奖励。
    function withdraw(uint256 amount) external updateReward(msg.sender) {
        if (amount == 0) revert ZeroAmount();

        uint256 balance = stakedBalance[msg.sender];
        if (balance < amount) {
            revert InsufficientStake(balance, amount);
        }

        // 先把本金与奖励状态全部更新，再执行外部转账，保持 CEI 顺序。
        uint256 reward = rewards[msg.sender];
        stakedBalance[msg.sender] = balance - amount;
        totalStaked -= amount;
        rewards[msg.sender] = 0;

        uint256 payout = amount + reward;
        emit Withdrawn(msg.sender, amount);
        emit RewardPaid(msg.sender, reward);

        (bool success, ) = payable(msg.sender).call{value: payout}("");
        if (!success) revert TransferFailed();
    }
}
