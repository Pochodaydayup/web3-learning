// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {SimpleERC20} from "../src/SimpleERC20.sol";
import {MiniAMM} from "../src/MiniAMM.sol";

contract MiniAMMTest is Test {
    SimpleERC20 internal token0;
    SimpleERC20 internal token1;
    MiniAMM internal amm;

    address internal constant ALICE = address(0xA11CE);

    function setUp() public {
        token0 = new SimpleERC20(address(this), 2_000_000 ether);
        token1 = new SimpleERC20(address(this), 2_000_000 ether);
        amm = new MiniAMM(address(token0), address(token1));

        token0.approve(address(amm), type(uint256).max);
        token1.approve(address(amm), type(uint256).max);
    }

    function _addInitialLiquidity() internal {
        amm.addLiquidity(100 ether, 400 ether);
    }

    function test_AddInitialLiquidityMintsSharesAndLocksMinimum() public {
        (uint256 used0, uint256 used1, uint256 minted) = amm.addLiquidity(100 ether, 400 ether);

        assertEq(used0, 100 ether);
        assertEq(used1, 400 ether);
        assertEq(minted, 200 ether - 1_000);
        assertEq(amm.lpBalances(address(this)), minted);
        assertEq(amm.lpBalances(address(0)), 1_000);
        assertEq(amm.totalSupply(), 200 ether);

        (uint256 reserve0, uint256 reserve1) = amm.getReserves();
        assertEq(reserve0, 100 ether);
        assertEq(reserve1, 400 ether);
        assertEq(token0.balanceOf(address(amm)), 100 ether);
        assertEq(token1.balanceOf(address(amm)), 400 ether);
    }

    function test_AddLiquiditySubsequentUsesCurrentRatio() public {
        _addInitialLiquidity();
        uint256 supplyBefore = amm.totalSupply();

        (uint256 used0, uint256 used1, uint256 minted) = amm.addLiquidity(10 ether, 40 ether);

        assertEq(used0, 10 ether);
        assertEq(used1, 40 ether);
        assertEq(minted, 20 ether);
        assertEq(amm.totalSupply(), supplyBefore + minted);

        (uint256 reserve0, uint256 reserve1) = amm.getReserves();
        assertEq(reserve0, 110 ether);
        assertEq(reserve1, 440 ether);
    }

    function test_RemoveLiquidityReturnsProportionalAssets() public {
        _addInitialLiquidity();
        uint256 shares = amm.lpBalances(address(this));
        uint256 half = shares / 2;
        uint256 supplyBefore = amm.totalSupply();
        uint256 balance0Before = token0.balanceOf(address(this));
        uint256 balance1Before = token1.balanceOf(address(this));

        (uint256 amount0, uint256 amount1) = amm.removeLiquidity(half, 0, 0);

        uint256 expected0 = (half * 100 ether) / supplyBefore;
        uint256 expected1 = (half * 400 ether) / supplyBefore;
        assertEq(amount0, expected0);
        assertEq(amount1, expected1);
        assertEq(token0.balanceOf(address(this)), balance0Before + expected0);
        assertEq(token1.balanceOf(address(this)), balance1Before + expected1);
        assertEq(amm.lpBalances(address(this)), shares - half);
        assertEq(amm.totalSupply(), supplyBefore - half);

        (uint256 reserve0, uint256 reserve1) = amm.getReserves();
        assertEq(reserve0, 100 ether - expected0);
        assertEq(reserve1, 400 ether - expected1);
    }

    function test_SwapAppliesFeeAndUpdatesReserves() public {
        _addInitialLiquidity();
        uint256 amountIn = 10 ether;
        uint256 expectedOut = amm.getAmountOut(address(token0), amountIn);

        assertGt(expectedOut, 0);
        assertLt(expectedOut, 40 ether);

        uint256 token1Before = token1.balanceOf(address(this));
        (uint256 reserve0Before, uint256 reserve1Before) = amm.getReserves();
        uint256 invariantBefore = reserve0Before * reserve1Before;

        uint256 actualOut = amm.swap(address(token0), amountIn, expectedOut, address(this));

        assertEq(actualOut, expectedOut);
        assertEq(token1.balanceOf(address(this)), token1Before + expectedOut);

        (uint256 reserve0After, uint256 reserve1After) = amm.getReserves();
        assertEq(reserve0After, reserve0Before + amountIn);
        assertEq(reserve1After, reserve1Before - expectedOut);
        assertGe(reserve0After * reserve1After, invariantBefore);
    }

    function test_RevertWhen_AddLiquidityZeroAmount() public {
        vm.expectRevert(abi.encodeWithSelector(MiniAMM.ZeroAmount.selector));
        amm.addLiquidity(0, 1 ether);
    }

    function test_RevertWhen_InitialLiquidityIsTooSmall() public {
        MiniAMM tinyAmm = new MiniAMM(address(token0), address(token1));

        vm.expectRevert(abi.encodeWithSelector(MiniAMM.InsufficientLiquidity.selector));
        tinyAmm.addLiquidity(1, 1);
    }

    function test_RevertWhen_SwapTokenIsInvalid() public {
        vm.expectRevert(abi.encodeWithSelector(MiniAMM.InvalidToken.selector, ALICE));
        amm.swap(ALICE, 1 ether, 0, address(this));
    }

    function test_RevertWhen_SwapSlippageExceeded() public {
        _addInitialLiquidity();
        uint256 expectedOut = amm.getAmountOut(address(token0), 1 ether);

        vm.expectRevert(
            abi.encodeWithSelector(MiniAMM.SlippageExceeded.selector, expectedOut + 1, expectedOut)
        );
        amm.swap(address(token0), 1 ether, expectedOut + 1, address(this));
    }

    function test_RevertWhen_RemoveMoreSharesThanOwned() public {
        _addInitialLiquidity();
        uint256 shares = amm.lpBalances(address(this));

        vm.expectRevert(
            abi.encodeWithSelector(MiniAMM.InsufficientShares.selector, shares, shares + 1)
        );
        amm.removeLiquidity(shares + 1, 0, 0);
    }

    function test_RevertWhen_TokensAreIdentical() public {
        vm.expectRevert(abi.encodeWithSelector(MiniAMM.IdenticalTokens.selector));
        new MiniAMM(address(token0), address(token0));
    }

    function testFuzz_SwapMaintainsInvariant(uint256 amountIn) public {
        _addInitialLiquidity();
        amountIn = bound(amountIn, 1e12, 50 ether);

        uint256 expectedOut = amm.getAmountOut(address(token0), amountIn);
        (uint256 reserve0Before, uint256 reserve1Before) = amm.getReserves();
        uint256 token1Before = token1.balanceOf(address(this));

        uint256 actualOut = amm.swap(address(token0), amountIn, expectedOut, address(this));

        assertEq(actualOut, expectedOut);
        assertEq(token1.balanceOf(address(this)), token1Before + actualOut);

        (uint256 reserve0After, uint256 reserve1After) = amm.getReserves();
        assertEq(reserve0After, reserve0Before + amountIn);
        assertEq(reserve1After, reserve1Before - actualOut);
        assertGe(reserve0After * reserve1After, reserve0Before * reserve1Before);
    }
}
