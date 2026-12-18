// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title SimpleERC20
/// @notice 教学用的最小 ERC20 风格实现，不依赖 OpenZeppelin。
/// @dev 对应卷二第 3 章：balances 是余额账本，allowances 是授权账本。
///      approve 写入授权，transferFrom 检查并扣减授权，两张表共同维护所有权与授权语义。
contract SimpleERC20 {
    string public constant name = "Course Credit";
    string public constant symbol = "CC";
    uint8 public constant decimals = 18;

    uint256 public totalSupply;

    // 账本一：记录每个地址实际拥有的代币数量。
    mapping(address => uint256) public balances;

    // 账本二：记录 owner 允许 spender 代转的额度。
    mapping(address => mapping(address => uint256)) public allowances;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error ZeroAddress();
    error InsufficientBalance(uint256 available, uint256 requested);
    error InsufficientAllowance(uint256 available, uint256 requested);

    constructor(address initialHolder, uint256 initialSupply) {
        if (initialHolder == address(0)) revert ZeroAddress();
        if (initialSupply > 0) {
            _mint(initialHolder, initialSupply);
        }
    }

    /// @notice 返回账号余额，兼容 ERC20 的 balanceOf 查询方式。
    function balanceOf(address account) external view returns (uint256) {
        return balances[account];
    }

    /// @notice 返回 owner 给 spender 的剩余授权额度。
    function allowance(address owner, address spender) external view returns (uint256) {
        return allowances[owner][spender];
    }

    /// @notice 从调用者账户转账给 to。
    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    /// @notice 授权 spender 最多代转 amount 个代币。
    /// @dev 授权表的第一笔操作：只写入额度并发 Approval，不会立即移动余额。
    function approve(address spender, uint256 amount) external returns (bool) {
        if (spender == address(0)) revert ZeroAddress();
        allowances[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    /// @notice spender 在授权额度内从 from 转出代币。
    /// @dev 授权表的第二次使用：先检查额度，再扣减额度，最后移动余额。
    ///      无限额度 type(uint256).max 不扣减，表示长期授权，风险也更高。
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowances[from][msg.sender];
        if (allowed < amount) {
            revert InsufficientAllowance(allowed, amount);
        }

        if (allowed != type(uint256).max) {
            uint256 remaining = allowed - amount;
            allowances[from][msg.sender] = remaining;
            emit Approval(from, msg.sender, remaining);
        }

        _transfer(from, to, amount);
        return true;
    }

    /// @dev 内部转账：更新余额表并发出标准 Transfer 事件。
    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0)) revert ZeroAddress();

        uint256 fromBalance = balances[from];
        if (fromBalance < amount) {
            revert InsufficientBalance(fromBalance, amount);
        }

        balances[from] = fromBalance - amount;
        balances[to] += amount;
        emit Transfer(from, to, amount);
    }

    /// @dev 内部铸造：从零地址向 to 增加供应，发出 from 为零地址的 Transfer 事件。
    function _mint(address to, uint256 amount) internal {
        if (to == address(0)) revert ZeroAddress();

        totalSupply += amount;
        balances[to] += amount;
        emit Transfer(address(0), to, amount);
    }
}
