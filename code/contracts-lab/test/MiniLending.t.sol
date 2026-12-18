// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {SimpleERC20} from "../src/SimpleERC20.sol";
import {MiniLending, PriceOracle} from "../src/MiniLending.sol";

contract MockOracle is PriceOracle {
    mapping(address => uint256) public prices;

    function setPrice(address asset, uint256 price) external {
        prices[asset] = price;
    }

    function getPrice(address asset) external view override returns (uint256) {
        return prices[asset];
    }
}

contract MiniLendingTest is Test {
    SimpleERC20 internal collateralToken;
    SimpleERC20 internal debtToken;
    MockOracle internal oracle;
    MiniLending internal lending;

    address internal constant ALICE = address(0xA11CE);
    address internal constant BOB = address(0xB0B);

    function setUp() public {
        collateralToken = new SimpleERC20(address(this), 1_000_000 ether);
        debtToken = new SimpleERC20(address(this), 10_000_000 ether);
        oracle = new MockOracle();

        oracle.setPrice(address(collateralToken), 2_000 ether);
        oracle.setPrice(address(debtToken), 1 ether);

        lending = new MiniLending(address(collateralToken), address(debtToken), oracle);

        debtToken.transfer(address(lending), 1_000_000 ether);
        collateralToken.transfer(ALICE, 1_000 ether);
        debtToken.transfer(ALICE, 100_000 ether);
        debtToken.transfer(BOB, 100_000 ether);

        vm.prank(ALICE);
        collateralToken.approve(address(lending), type(uint256).max);
        vm.prank(ALICE);
        debtToken.approve(address(lending), type(uint256).max);
        vm.prank(BOB);
        debtToken.approve(address(lending), type(uint256).max);
    }

    function test_DepositBorrowRepay() public {
        vm.prank(ALICE);
        lending.depositCollateral(2 ether);

        assertEq(lending.collateral(ALICE), 2 ether);
        assertEq(lending.collateralValue(ALICE), 4_000 ether);
        assertEq(lending.maxBorrowValue(ALICE), 3_000 ether);

        vm.prank(ALICE);
        lending.borrow(2_000 ether);

        assertEq(lending.debt(ALICE), 2_000 ether);
        assertEq(lending.debtValue(ALICE), 2_000 ether);
        assertEq(lending.healthFactor(ALICE), 1_600_000_000_000_000_000);
        assertEq(debtToken.balanceOf(ALICE), 102_000 ether);
        assertEq(debtToken.balanceOf(address(lending)), 998_000 ether);

        vm.prank(ALICE);
        lending.repay(1_000 ether);

        assertEq(lending.debt(ALICE), 1_000 ether);
        assertEq(lending.healthFactor(ALICE), 3_200_000_000_000_000_000);
        assertEq(debtToken.balanceOf(ALICE), 101_000 ether);

        vm.prank(ALICE);
        lending.repay(5_000 ether);

        assertEq(lending.debt(ALICE), 0);
        assertEq(lending.healthFactor(ALICE), type(uint256).max);
        assertEq(debtToken.balanceOf(ALICE), 100_000 ether);
    }

    function test_BorrowAtExactMaxLtv() public {
        vm.prank(ALICE);
        lending.depositCollateral(2 ether);

        vm.prank(ALICE);
        lending.borrow(3_000 ether);

        assertEq(lending.debt(ALICE), 3_000 ether);
        assertGt(lending.healthFactor(ALICE), 1e18);
    }

    function test_LiquidateUnhealthyPosition() public {
        vm.prank(ALICE);
        lending.depositCollateral(2 ether);
        vm.prank(ALICE);
        lending.borrow(2_400 ether);

        assertGt(lending.healthFactor(ALICE), 1e18);

        oracle.setPrice(address(collateralToken), 1_000 ether);
        uint256 hfAfterDrop = lending.healthFactor(ALICE);
        assertLt(hfAfterDrop, 1e18);

        uint256 bobCollateralBefore = collateralToken.balanceOf(BOB);
        vm.prank(BOB);
        lending.liquidate(ALICE, 1_000 ether);

        assertEq(lending.debt(ALICE), 1_400 ether);
        assertEq(lending.collateral(ALICE), 0.95 ether);
        assertEq(collateralToken.balanceOf(BOB), bobCollateralBefore + 1.05 ether);
        assertEq(debtToken.balanceOf(BOB), 99_000 ether);
        assertEq(collateralToken.balanceOf(address(lending)), 0.95 ether);
    }

    function test_RevertWhen_BorrowExceedsMaxLtv() public {
        vm.prank(ALICE);
        lending.depositCollateral(2 ether);

        vm.prank(ALICE);
        vm.expectRevert(
            abi.encodeWithSelector(MiniLending.ExceedsMaxLtv.selector, 3_000 ether, 3_001 ether)
        );
        lending.borrow(3_001 ether);
    }

    function test_RevertWhen_LiquidatingHealthyPosition() public {
        vm.prank(ALICE);
        lending.depositCollateral(2 ether);
        vm.prank(ALICE);
        lending.borrow(2_400 ether);

        uint256 hf = lending.healthFactor(ALICE);
        vm.prank(BOB);
        vm.expectRevert(abi.encodeWithSelector(MiniLending.PositionHealthy.selector, hf));
        lending.liquidate(ALICE, 100 ether);
    }

    function test_RevertWhen_RepayWithoutDebt() public {
        vm.prank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(MiniLending.NoDebt.selector));
        lending.repay(1 ether);
    }

    function test_RevertWhen_DepositZero() public {
        vm.prank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(MiniLending.ZeroAmount.selector));
        lending.depositCollateral(0);
    }

    function test_RevertWhen_OraclePriceIsZero() public {
        vm.prank(ALICE);
        lending.depositCollateral(1 ether);
        oracle.setPrice(address(collateralToken), 0);

        vm.prank(ALICE);
        vm.expectRevert(
            abi.encodeWithSelector(MiniLending.InvalidPrice.selector, address(collateralToken))
        );
        lending.borrow(1 ether);
    }

    function testFuzz_BorrowWithinMaxLtv(uint256 collateralAmount, uint256 borrowAmount) public {
        collateralAmount = bound(collateralAmount, 0.01 ether, 10 ether);
        uint256 maxBorrow = collateralAmount * 1_500;
        borrowAmount = bound(borrowAmount, 1, maxBorrow);

        vm.prank(ALICE);
        lending.depositCollateral(collateralAmount);

        vm.prank(ALICE);
        lending.borrow(borrowAmount);

        assertEq(lending.collateral(ALICE), collateralAmount);
        assertEq(lending.debt(ALICE), borrowAmount);
        assertEq(debtToken.balanceOf(ALICE), 100_000 ether + borrowAmount);
        assertGe(lending.healthFactor(ALICE), 1e18);
    }
}
