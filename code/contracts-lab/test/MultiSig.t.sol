// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MultiSig} from "../src/MultiSig.sol";

contract CallReceiver {
    uint256 public storedValue;

    function record(uint256 value) external payable {
        storedValue = value;
    }

    function fail() external pure {
        revert("forced failure");
    }
}

contract MultiSigTest is Test {
    MultiSig internal multisig;
    CallReceiver internal receiver;

    address internal constant ALICE = address(0xA11CE);
    address internal constant BOB = address(0xB0B);
    address internal constant CAROL = address(0xCA401);
    address internal constant DAVE = address(0xDA7E);

    function setUp() public {
        address[] memory initialOwners = new address[](3);
        initialOwners[0] = ALICE;
        initialOwners[1] = BOB;
        initialOwners[2] = CAROL;

        multisig = new MultiSig(initialOwners, 2);
        receiver = new CallReceiver();
        vm.deal(address(multisig), 10 ether);
    }

    function test_SubmitApproveAndExecute() public {
        vm.prank(ALICE);
        uint256 txId = multisig.submit(
            address(receiver),
            1 ether,
            abi.encodeCall(CallReceiver.record, (42))
        );
        assertEq(txId, 0);
        assertEq(multisig.transactionCount(), 1);

        vm.prank(ALICE);
        multisig.approve(txId);
        vm.prank(BOB);
        multisig.approve(txId);

        (
            address to,
            uint256 value,
            bytes memory data,
            uint256 confirmations,
            bool executed
        ) = multisig.getTransaction(txId);
        assertEq(to, address(receiver));
        assertEq(value, 1 ether);
        assertEq(data.length, 36);
        assertEq(confirmations, 2);
        assertFalse(executed);
        assertFalse(multisig.isConfirmed(txId, CAROL));

        vm.prank(CAROL);
        multisig.execute(txId);

        assertEq(receiver.storedValue(), 42);
        assertEq(address(receiver).balance, 1 ether);
        assertEq(address(multisig).balance, 9 ether);

        (
            address finalTo,
            uint256 finalValue,
            bytes memory finalData,
            uint256 finalConfirmations,
            bool finalExecuted
        ) = multisig.getTransaction(txId);
        assertEq(finalTo, address(receiver));
        assertEq(finalValue, 1 ether);
        assertEq(finalData.length, 36);
        assertEq(finalConfirmations, 2);
        assertTrue(finalExecuted);
    }

    function test_RevertWhen_NonOwnerSubmits() public {
        vm.prank(DAVE);
        vm.expectRevert(abi.encodeWithSelector(MultiSig.NotOwner.selector, DAVE));
        multisig.submit(address(receiver), 0, new bytes(0));
    }

    function test_RevertWhen_NonOwnerApproves() public {
        bytes memory emptyData = new bytes(0);
        vm.prank(ALICE);
        uint256 txId = multisig.submit(address(receiver), 0, emptyData);

        vm.prank(DAVE);
        vm.expectRevert(abi.encodeWithSelector(MultiSig.NotOwner.selector, DAVE));
        multisig.approve(txId);
    }

    function test_RevertWhen_ThresholdNotMet() public {
        vm.prank(ALICE);
        uint256 txId = multisig.submit(address(receiver), 0, new bytes(0));

        vm.prank(ALICE);
        multisig.approve(txId);

        vm.prank(BOB);
        vm.expectRevert(
            abi.encodeWithSelector(MultiSig.NotEnoughConfirmations.selector, 1, 2)
        );
        multisig.execute(txId);
    }

    function test_RevertWhen_DoubleApprove() public {
        vm.prank(ALICE);
        uint256 txId = multisig.submit(address(receiver), 0, new bytes(0));

        vm.prank(ALICE);
        multisig.approve(txId);

        vm.prank(ALICE);
        vm.expectRevert(
            abi.encodeWithSelector(MultiSig.AlreadyConfirmed.selector, txId, ALICE)
        );
        multisig.approve(txId);
    }

    function test_RevertWhen_ExecuteTwice() public {
        vm.prank(ALICE);
        uint256 txId = multisig.submit(
            address(receiver),
            0,
            abi.encodeCall(CallReceiver.record, (7))
        );

        vm.prank(ALICE);
        multisig.approve(txId);
        vm.prank(BOB);
        multisig.approve(txId);
        vm.prank(CAROL);
        multisig.execute(txId);

        vm.prank(BOB);
        vm.expectRevert(abi.encodeWithSelector(MultiSig.AlreadyExecuted.selector, txId));
        multisig.execute(txId);
    }

    function test_FailedTargetCallKeepsTransactionRetryable() public {
        vm.prank(ALICE);
        uint256 txId = multisig.submit(
            address(receiver),
            0,
            abi.encodeWithSelector(CallReceiver.fail.selector)
        );

        vm.prank(ALICE);
        multisig.approve(txId);
        vm.prank(BOB);
        multisig.approve(txId);

        vm.prank(CAROL);
        vm.expectRevert(abi.encodeWithSelector(MultiSig.CallFailed.selector));
        multisig.execute(txId);

        (
            address to,
            uint256 value,
            bytes memory data,
            uint256 confirmations,
            bool executed
        ) = multisig.getTransaction(txId);
        assertEq(to, address(receiver));
        assertEq(value, 0);
        assertEq(data.length, 4);
        assertEq(confirmations, 2);
        assertFalse(executed);
    }

    function test_RevertWhen_InvalidConstructorParameters() public {
        address[] memory owners = new address[](2);
        owners[0] = ALICE;
        owners[1] = BOB;

        vm.expectRevert(abi.encodeWithSelector(MultiSig.InvalidThreshold.selector, 3, 2));
        new MultiSig(owners, 3);

        owners[1] = ALICE;
        vm.expectRevert(abi.encodeWithSelector(MultiSig.DuplicateOwner.selector, ALICE));
        new MultiSig(owners, 2);
    }

    function testFuzz_ExecuteAfterThreshold(uint256 callValue, uint256 payload) public {
        callValue = bound(callValue, 0, 5 ether);

        vm.prank(ALICE);
        uint256 txId = multisig.submit(
            address(receiver),
            callValue,
            abi.encodeCall(CallReceiver.record, (payload))
        );

        vm.prank(ALICE);
        multisig.approve(txId);
        vm.prank(BOB);
        multisig.approve(txId);
        vm.prank(CAROL);
        multisig.execute(txId);

        assertEq(receiver.storedValue(), payload);
        assertEq(address(receiver).balance, callValue);
    }
}
