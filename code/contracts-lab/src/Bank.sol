// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * @title Bank
 * @notice 教学用 ETH 存取合约，演示自定义错误、事件、CEI 与 call 转账。
 *
 * 设计要点：
 * 1. balances 记录每个地址在合约中的 ETH 余额，合约真实 ETH 余额应能覆盖这些负债。
 * 2. totalDeposits 记录全部用户存款之和，正常情况下等于 address(this).balance。
 * 3. deposit 通过 msg.value 入账，不提供 receive，避免直接转账被静默接收。
 * 4. withdraw 严格遵循 Checks-Effects-Interactions：先检查，再改状态，最后外部调用。
 * 5. 重入窗口：如果先 call 再扣余额，接收方在 receive 中重入 withdraw 时，
 *    会再次看到尚未扣减的旧余额，可能重复提款。先改状态可以关闭这个窗口。
 * 6. 外部调用通过 call 发送 ETH，必须检查 success；失败时 revert 会回滚整笔交易。
 * 7. totalDeposits 只统计通过 deposit 入账的资金；强制转入的 ETH 不会改变账本。
 * 8. 余额不足、金额为零与转账失败都使用自定义错误，便于链下精确识别失败原因。
 * 9. 测试中的重入合约会尝试在 receive 中再次调用 withdraw，用于验证 CEI 的保护效果。
 *
 * 本合约仅用于课程实验，不处理强制转入 ETH、利息、权限或紧急暂停。
 */
contract Bank {
    // 每个地址的存款余额。
    mapping(address => uint256) public balances;

    // 已入账存款总额，用于观察合约负债与真实 ETH 余额是否一致。
    uint256 public totalDeposits;

    // 事件只记录成功执行的状态变化；交易回滚时日志也会一起撤销。
    event Deposited(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);

    // 自定义错误比字符串 revert 更省 gas，也便于前端和测试按 selector 匹配。

    error ZeroAmount();
    error InsufficientBalance(uint256 available, uint256 requested);
    error TransferFailed();

    /// @notice 存入 ETH，msg.value 就是本次存款金额。
    /// @dev 存款只改账本，不发生外部调用；事件记录链下可追踪的入账动作。
    ///      这里不接受零金额存款，避免产生没有信息量的状态写入和日志。
    function deposit() external payable {
        if (msg.value == 0) revert ZeroAmount();

        // 余额与总存款同步增加，保证账本内部的加法关系保持一致。
        balances[msg.sender] += msg.value;
        totalDeposits += msg.value;
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice 提取 amount wei 的 ETH。
    /// @dev 先检查、再改余额和 totalDeposits、最后 call，是典型的 CEI 顺序。
    ///      无论 call 成功还是失败，调用者都不可能基于旧余额完成第二次提款。
    function withdraw(uint256 amount) external {
        // Checks：先检查输入和余额，不满足时立即回滚。
        if (amount == 0) revert ZeroAmount();

        uint256 balance = balances[msg.sender];
        if (balance < amount) {
            revert InsufficientBalance(balance, amount);
        }

        // Effects：先修改状态并发出事件，再进入外部调用。
        // 这样即使接收方重入 withdraw，看到的也是已经扣减后的余额。
        balances[msg.sender] = balance - amount;
        totalDeposits -= amount;
        emit Withdrawn(msg.sender, amount);

        // Interactions：最后才把 ETH 转给调用者。
        // 若 call 失败，整笔交易回滚，上面的状态修改也会被恢复。
        (bool success, ) = payable(msg.sender).call{value: amount}("");
        if (!success) revert TransferFailed();
    }

    /// @notice 查询账号在 Bank 中记录的存款余额。
    /// @dev 与 public mapping 自动生成的 getter 等价，便于调用方按函数形式读取。
    function balanceOf(address account) external view returns (uint256) {
        return balances[account];
    }
}
