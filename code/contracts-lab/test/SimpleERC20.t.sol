// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {SimpleERC20} from "../src/SimpleERC20.sol";

contract SimpleERC20Test is Test {
    SimpleERC20 internal token;

    address internal constant ALICE = address(0xA11CE);
    address internal constant BOB = address(0xB0B);
    address internal constant CAROL = address(0xCA401);

    uint256 internal constant INITIAL_SUPPLY = 1_000_000 ether;

    function setUp() public {
        token = new SimpleERC20(address(this), INITIAL_SUPPLY);
    }

    function test_InitialState() public {
        assertEq(token.name(), "Course Credit");
        assertEq(token.symbol(), "CC");
        assertEq(uint256(token.decimals()), 18);
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
        assertEq(token.balances(address(this)), INITIAL_SUPPLY);
        assertEq(token.balanceOf(address(this)), INITIAL_SUPPLY);
    }

    function test_Transfer() public {
        token.transfer(ALICE, 100 ether);

        assertEq(token.balances(address(this)), INITIAL_SUPPLY - 100 ether);
        assertEq(token.balances(ALICE), 100 ether);
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
    }

    function test_ApproveAndTransferFrom() public {
        token.approve(BOB, 500 ether);
        assertEq(token.allowances(address(this), BOB), 500 ether);
        assertEq(token.allowance(address(this), BOB), 500 ether);

        vm.prank(BOB);
        token.transferFrom(address(this), ALICE, 200 ether);

        assertEq(token.balances(ALICE), 200 ether);
        assertEq(token.allowances(address(this), BOB), 300 ether);
        assertEq(token.allowance(address(this), BOB), 300 ether);
    }

    function test_InfiniteAllowanceIsNotDecremented() public {
        token.approve(BOB, type(uint256).max);

        vm.prank(BOB);
        token.transferFrom(address(this), ALICE, 100 ether);

        assertEq(token.allowances(address(this), BOB), type(uint256).max);
        assertEq(token.balances(ALICE), 100 ether);
    }

    function test_RevertWhen_TransferExceedsBalance() public {
        vm.prank(ALICE);
        vm.expectRevert(
            abi.encodeWithSelector(SimpleERC20.InsufficientBalance.selector, 0, 1 ether)
        );
        token.transfer(BOB, 1 ether);
    }

    function test_RevertWhen_TransferFromExceedsAllowance() public {
        token.approve(BOB, 10 ether);

        vm.prank(BOB);
        vm.expectRevert(
            abi.encodeWithSelector(SimpleERC20.InsufficientAllowance.selector, 10 ether, 20 ether)
        );
        token.transferFrom(address(this), ALICE, 20 ether);
    }

    function test_RevertWhen_RecipientIsZeroAddress() public {
        vm.expectRevert(abi.encodeWithSelector(SimpleERC20.ZeroAddress.selector));
        token.transfer(address(0), 1 ether);
    }

    function test_RevertWhen_ApproveZeroSpender() public {
        vm.expectRevert(abi.encodeWithSelector(SimpleERC20.ZeroAddress.selector));
        token.approve(address(0), 1 ether);
    }

    function test_RevertWhen_ConstructorHolderIsZero() public {
        vm.expectRevert(abi.encodeWithSelector(SimpleERC20.ZeroAddress.selector));
        new SimpleERC20(address(0), 1 ether);
    }

    function testFuzz_TransferAndTransferFrom(uint256 firstAmount, uint256 secondAmount) public {
        firstAmount = bound(firstAmount, 0, INITIAL_SUPPLY / 2);
        secondAmount = bound(secondAmount, 0, firstAmount);

        token.transfer(ALICE, firstAmount);

        vm.prank(ALICE);
        token.approve(BOB, firstAmount);

        vm.prank(BOB);
        token.transferFrom(ALICE, CAROL, secondAmount);

        assertEq(token.balances(CAROL), secondAmount);
        assertEq(token.balances(ALICE), firstAmount - secondAmount);
        assertEq(token.allowances(ALICE, BOB), firstAmount - secondAmount);
        assertEq(
            token.balances(address(this)) + token.balances(ALICE) + token.balances(BOB) +
                token.balances(CAROL),
            INITIAL_SUPPLY
        );
    }
}
