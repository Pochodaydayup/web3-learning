// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title MultiSig
/// @notice 教学用 N-of-M 多签：owner 提交交易、确认，达到阈值后执行。
/// @dev 每笔交易获得递增 txId，执行前把 executed 置为 true，两者共同防止重复执行。
///      目标地址、转账金额与 calldata 都在链上记录，执行时通过低级 call 发送。
contract MultiSig {
    struct Transaction {
        address to;
        uint256 value;
        bytes data;
        uint256 numConfirmations;
        bool executed;
    }

    address[] public owners;
    mapping(address => bool) public isOwner;
    uint256 public threshold;

    Transaction[] private _transactions;
    mapping(uint256 => mapping(address => bool)) public isConfirmed;

    event Submitted(
        uint256 indexed txId,
        address indexed owner,
        address indexed to,
        uint256 value,
        bytes data
    );
    event Approved(uint256 indexed txId, address indexed owner);
    event Executed(uint256 indexed txId, address indexed executor);
    event Received(address indexed sender, uint256 amount);

    error NoOwners();
    error InvalidThreshold(uint256 threshold, uint256 ownerCount);
    error ZeroAddress();
    error DuplicateOwner(address owner);
    error NotOwner(address caller);
    error TransactionNotFound(uint256 txId);
    error AlreadyExecuted(uint256 txId);
    error AlreadyConfirmed(uint256 txId, address owner);
    error NotEnoughConfirmations(uint256 confirmations, uint256 required);
    error CallFailed();

    modifier onlyOwner() {
        if (!isOwner[msg.sender]) revert NotOwner(msg.sender);
        _;
    }

    constructor(address[] memory initialOwners, uint256 initialThreshold) {
        if (initialOwners.length == 0) revert NoOwners();
        if (initialThreshold == 0 || initialThreshold > initialOwners.length) {
            revert InvalidThreshold(initialThreshold, initialOwners.length);
        }

        for (uint256 i = 0; i < initialOwners.length; i++) {
            address owner = initialOwners[i];
            if (owner == address(0)) revert ZeroAddress();
            if (isOwner[owner]) revert DuplicateOwner(owner);
            isOwner[owner] = true;
            owners.push(owner);
        }
        threshold = initialThreshold;
    }

    /// @dev 允许多签合约接收 ETH，用于后续执行带 value 的交易。
    receive() external payable {
        emit Received(msg.sender, msg.value);
    }

    /// @notice owner 提交一笔待确认交易，返回递增的 txId。
    function submit(
        address to,
        uint256 value,
        bytes calldata data
    ) external onlyOwner returns (uint256 txId) {
        if (to == address(0)) revert ZeroAddress();

        txId = _transactions.length;
        _transactions.push(
            Transaction({
                to: to,
                value: value,
                data: data,
                numConfirmations: 0,
                executed: false
            })
        );
        emit Submitted(txId, msg.sender, to, value, data);
    }

    /// @notice owner 确认交易；每个 owner 对同一 txId 只能确认一次。
    function approve(uint256 txId) external onlyOwner {
        Transaction storage txn = _getTransaction(txId);
        if (txn.executed) revert AlreadyExecuted(txId);
        if (isConfirmed[txId][msg.sender]) {
            revert AlreadyConfirmed(txId, msg.sender);
        }

        isConfirmed[txId][msg.sender] = true;
        txn.numConfirmations += 1;
        emit Approved(txId, msg.sender);
    }

    /// @notice 确认数达到阈值后，由 owner 触发执行。
    function execute(uint256 txId) external onlyOwner {
        Transaction storage txn = _getTransaction(txId);
        if (txn.executed) revert AlreadyExecuted(txId);
        if (txn.numConfirmations < threshold) {
            revert NotEnoughConfirmations(txn.numConfirmations, threshold);
        }

        // CEI：先把 executed 标记为 true，再调用外部地址。
        // 目标合约若回调 execute，会因为 executed 已经为 true 而被拒绝。
        txn.executed = true;
        bytes memory callData = txn.data;
        (bool success, ) = txn.to.call{value: txn.value}(callData);
        if (!success) revert CallFailed();

        emit Executed(txId, msg.sender);
    }

    /// @notice 返回已提交交易总数，下一个 txId 等于该值。
    function transactionCount() external view returns (uint256) {
        return _transactions.length;
    }

    /// @notice 读取一笔交易的完整字段。
    function getTransaction(
        uint256 txId
    )
        external
        view
        returns (
            address to,
            uint256 value,
            bytes memory data,
            uint256 numConfirmations,
            bool executed
        )
    {
        Transaction storage txn = _getTransaction(txId);
        return (txn.to, txn.value, txn.data, txn.numConfirmations, txn.executed);
    }

    function _getTransaction(uint256 txId) internal view returns (Transaction storage) {
        if (txId >= _transactions.length) revert TransactionNotFound(txId);
        return _transactions[txId];
    }
}
