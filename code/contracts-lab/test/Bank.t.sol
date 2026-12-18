// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Bank} from "../src/Bank.sol";

/// @dev 在 receive 中尝试重入 withdraw，用来验证 CEI 是否关闭了重入窗口。
contract ReenterOnWithdraw {
    Bank public immutable bank;
    uint256 public reenterAmount;
    bool public reentryAttempted;
    bool public reentrySucceeded;

    constructor(Bank bank_) {
        bank = bank_;
    }

    receive() external payable {
        if (!reentryAttempted) {
            reentryAttempted = true;
            (bool ok, ) = address(bank).call(abi.encodeCall(Bank.withdraw, (reenterAmount)));
            reentrySucceeded = ok;
        }
    }

    function attack(uint256 amount) external {
        reenterAmount = amount;
        bank.deposit{value: amount}();
        bank.withdraw(amount);
    }
}

/// @dev 提款时拒绝接收 ETH，用来触发 Bank.TransferFailed 并检查状态回滚。
contract RejectingReceiver {
    Bank public immutable bank;

    constructor(Bank bank_) {
        bank = bank_;
    }

    receive() external payable {
        revert("reject ETH");
    }

    function depositAndWithdraw() external payable {
        bank.deposit{value: msg.value}();
        bank.withdraw(msg.value);
    }
}

contract BankTest is Test {
    Bank internal bank;

    address internal constant ALICE = address(0xA11CE);

    function setUp() public {
        bank = new Bank();
    }

    function test_DepositAndWithdraw() public {
        vm.deal(ALICE, 10 ether);

        vm.prank(ALICE);
        bank.deposit{value: 4 ether}();
        assertEq(bank.balances(ALICE), 4 ether);
        assertEq(bank.balanceOf(ALICE), 4 ether);
        assertEq(bank.totalDeposits(), 4 ether);
        assertEq(address(bank).balance, 4 ether);
        assertEq(ALICE.balance, 6 ether);

        vm.prank(ALICE);
        bank.withdraw(1.5 ether);
        assertEq(bank.balances(ALICE), 2.5 ether);
        assertEq(bank.totalDeposits(), 2.5 ether);
        assertEq(address(bank).balance, 2.5 ether);
        assertEq(ALICE.balance, 7.5 ether);
    }

    function test_RevertWhen_DepositZero() public {
        vm.expectRevert(abi.encodeWithSelector(Bank.ZeroAmount.selector));
        bank.deposit();
    }

    function test_RevertWhen_WithdrawZero() public {
        vm.expectRevert(abi.encodeWithSelector(Bank.ZeroAmount.selector));
        bank.withdraw(0);
    }

    function test_RevertWhen_WithdrawMoreThanBalance() public {
        vm.deal(ALICE, 3 ether);

        vm.prank(ALICE);
        bank.deposit{value: 1 ether}();

        vm.prank(ALICE);
        vm.expectRevert(
            abi.encodeWithSelector(Bank.InsufficientBalance.selector, 1 ether, 2 ether)
        );
        bank.withdraw(2 ether);
    }

    function test_ReentrantWithdrawCannotReuseStaleBalance() public {
        ReenterOnWithdraw attacker = new ReenterOnWithdraw(bank);
        vm.deal(address(attacker), 2 ether);

        attacker.attack(1 ether);

        assertTrue(attacker.reentryAttempted());
        assertFalse(attacker.reentrySucceeded());
        assertEq(bank.balances(address(attacker)), 0);
        assertEq(bank.totalDeposits(), 0);
        assertEq(address(bank).balance, 0);
        assertEq(address(attacker).balance, 2 ether);
    }

    function test_WithdrawFailureRevertsStateChanges() public {
        RejectingReceiver rejector = new RejectingReceiver(bank);
        vm.deal(address(rejector), 1 ether);
        vm.deal(address(this), 1 ether);

        vm.expectRevert(abi.encodeWithSelector(Bank.TransferFailed.selector));
        rejector.depositAndWithdraw{value: 1 ether}();

        assertEq(bank.balances(address(rejector)), 0);
        assertEq(bank.totalDeposits(), 0);
        assertEq(address(bank).balance, 0);
        assertEq(address(rejector).balance, 1 ether);
    }

    function testFuzz_DepositAndWithdraw(uint256 amount) public {
        amount = bound(amount, 1, 100 ether);
        vm.deal(ALICE, amount);

        vm.prank(ALICE);
        bank.deposit{value: amount}();
        assertEq(bank.balances(ALICE), amount);
        assertEq(bank.totalDeposits(), amount);

        vm.prank(ALICE);
        bank.withdraw(amount);
        assertEq(bank.balances(ALICE), 0);
        assertEq(bank.totalDeposits(), 0);
        assertEq(ALICE.balance, amount);
    }
}
