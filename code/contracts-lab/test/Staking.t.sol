// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Staking} from "../src/Staking.sol";

contract StakingTest is Test {
    Staking internal staking;

    address internal constant ALICE = address(0xA11CE);
    address internal constant BOB = address(0xB0B);

    uint256 internal constant REWARD_RATE = 1e15; // 每秒 0.001 ETH。
    uint256 internal constant REWARD_POOL = 100 ether;

    function setUp() public {
        vm.warp(1_000);
        vm.deal(address(this), 1_000 ether);
        staking = new Staking{value: REWARD_POOL}(REWARD_RATE);

        vm.deal(ALICE, 100 ether);
        vm.deal(BOB, 100 ether);
    }

    function test_StakeEarnAndWithdraw() public {
        vm.prank(ALICE);
        staking.stake{value: 10 ether}();

        assertEq(staking.stakedBalance(ALICE), 10 ether);
        assertEq(staking.totalStaked(), 10 ether);
        assertEq(staking.earned(ALICE), 0);

        vm.warp(block.timestamp + 100);
        assertEq(staking.earned(ALICE), 0.1 ether);

        vm.prank(ALICE);
        staking.withdraw(10 ether);

        assertEq(staking.stakedBalance(ALICE), 0);
        assertEq(staking.totalStaked(), 0);
        assertEq(staking.rewards(ALICE), 0);
        assertEq(staking.earned(ALICE), 0);
        assertEq(ALICE.balance, 100 ether + 0.1 ether);
    }

    function test_MultipleUsersShareRewardsByTime() public {
        vm.prank(ALICE);
        staking.stake{value: 10 ether}();

        vm.warp(block.timestamp + 100);

        vm.prank(BOB);
        staking.stake{value: 10 ether}();
        assertEq(staking.earned(BOB), 0);

        vm.warp(block.timestamp + 100);

        assertEq(staking.earned(ALICE), 0.15 ether);
        assertEq(staking.earned(BOB), 0.05 ether);
    }

    function test_PartialWithdrawKeepsRemainingStakeEarning() public {
        vm.prank(ALICE);
        staking.stake{value: 10 ether}();

        vm.warp(block.timestamp + 100);

        vm.prank(ALICE);
        staking.withdraw(4 ether);

        assertEq(staking.stakedBalance(ALICE), 6 ether);
        assertEq(staking.totalStaked(), 6 ether);
        assertEq(staking.rewards(ALICE), 0);
        assertEq(ALICE.balance, 90 ether + 0.1 ether + 4 ether);

        vm.warp(block.timestamp + 60);
        assertEq(staking.earned(ALICE), 0.06 ether);
    }

    function test_RevertWhen_StakeZero() public {
        vm.prank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(Staking.ZeroAmount.selector));
        staking.stake();
    }

    function test_RevertWhen_WithdrawZero() public {
        vm.prank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(Staking.ZeroAmount.selector));
        staking.withdraw(0);
    }

    function test_RevertWhen_WithdrawMoreThanStaked() public {
        vm.prank(ALICE);
        staking.stake{value: 5 ether}();

        vm.prank(ALICE);
        vm.expectRevert(
            abi.encodeWithSelector(Staking.InsufficientStake.selector, 5 ether, 6 ether)
        );
        staking.withdraw(6 ether);
    }

    function testFuzz_SingleStakerLinearReward(uint256 stakeAmount, uint256 elapsed) public {
        stakeAmount = bound(stakeAmount, 1e9, 100 ether);
        elapsed = bound(elapsed, 1, 10_000);

        vm.prank(ALICE);
        staking.stake{value: stakeAmount}();

        vm.warp(block.timestamp + elapsed);

        uint256 preciseRewardPerToken = (elapsed * REWARD_RATE * 1e18) / stakeAmount;
        uint256 expectedReward = (stakeAmount * preciseRewardPerToken) / 1e18;
        uint256 actualReward = staking.earned(ALICE);

        assertEq(actualReward, expectedReward);
        // 两次整数除法最多损失 100 wei，来源是质押量不超过 100 ether。
        assertLe(actualReward, elapsed * REWARD_RATE);
        assertLe(elapsed * REWARD_RATE - actualReward, 100);

        vm.prank(ALICE);
        staking.withdraw(stakeAmount);

        assertEq(staking.stakedBalance(ALICE), 0);
        assertEq(ALICE.balance, 100 ether + actualReward);
    }
}
