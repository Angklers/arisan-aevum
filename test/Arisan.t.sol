// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console} from "forge-std/Test.sol";
import {ArisanCircle} from "../src/ArisanCircle.sol";
import {ArisanFactory} from "../src/ArisanFactory.sol";
import {MockUSD8} from "../src/MockUSD8.sol";

/// @notice Full test suite for the Arisan contracts.
/// tUSD8 has 6 decimals, so 10 tUSD8 == 10_000_000 base units.
contract ArisanTest is Test {
    MockUSD8 internal token;
    ArisanFactory internal factory;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");
    address internal dave = makeAddr("dave");

    uint256 internal constant CONTRIBUTION = 10_000_000; // 10 tUSD8
    uint256 internal constant ROUND = 1 days;

    ArisanCircle internal circle;

    function setUp() public {
        token = new MockUSD8();
        factory = new ArisanFactory(token);
        // Give every member 1,000 tUSD8 and a standing approval.
        address[4] memory members = [alice, bob, carol, dave];
        for (uint256 i = 0; i < members.length; i++) {
            token.mint(members[i], 1_000_000_000);
        }
    }

    /// @notice Create a 3-member circle (alice creates, bob + carol join).
    /// Auto-starts when full.
    function _threeMemberCircle() internal returns (ArisanCircle c) {
        vm.prank(alice);
        address circleAddr = factory.createCircle("Arisan Keluarga", CONTRIBUTION, 3, ROUND);
        c = ArisanCircle(circleAddr);
        vm.prank(bob);
        c.join();
        vm.prank(carol);
        c.join();
        _approveAll(c);
    }

    function _approveAll(ArisanCircle c) internal {
        address[4] memory members = [alice, bob, carol, dave];
        for (uint256 i = 0; i < members.length; i++) {
            vm.prank(members[i]);
            token.approve(address(c), type(uint256).max);
        }
    }

    function _contribute(ArisanCircle c, address member) internal {
        vm.prank(member);
        c.contribute();
    }

    // ---- happy path ----

    function testFullRotationThreeMembers() public {
        circle = _threeMemberCircle();
        assertEq(uint256(circle.status()), uint256(ArisanCircle.Status.Active));
        assertEq(circle.currentRound(), 1);

        uint256 aliceBefore = token.balanceOf(alice);
        uint256 bobBefore = token.balanceOf(bob);
        uint256 carolBefore = token.balanceOf(carol);

        // Round 1: everyone contributes (10 each), alice (member #0) gets 30.
        _contribute(circle, alice);
        _contribute(circle, bob);
        _contribute(circle, carol);
        assertEq(circle.currentPot(), 30_000_000);
        assertTrue(circle.canAdvance());
        circle.advanceRound();
        assertEq(token.balanceOf(alice), aliceBefore - CONTRIBUTION + 30_000_000);
        assertEq(token.balanceOf(address(circle)), 0, "pot must be fully drained");
        assertEq(circle.roundRecipient(1), alice);
        assertEq(circle.roundPayout(1), 30_000_000);
        assertEq(circle.currentRound(), 2);

        // Round 2: bob (member #1) gets 30.
        _contribute(circle, alice);
        _contribute(circle, bob);
        _contribute(circle, carol);
        circle.advanceRound();
        assertEq(token.balanceOf(bob), bobBefore - 2 * CONTRIBUTION + 30_000_000);
        assertEq(token.balanceOf(address(circle)), 0);
        assertEq(circle.roundRecipient(2), bob);
        assertEq(circle.currentRound(), 3);

        // Round 3: carol (member #2) gets 30, circle finishes.
        _contribute(circle, alice);
        _contribute(circle, bob);
        _contribute(circle, carol);
        circle.advanceRound();
        assertEq(token.balanceOf(carol), carolBefore - 3 * CONTRIBUTION + 30_000_000);
        assertEq(token.balanceOf(address(circle)), 0);
        assertEq(circle.roundRecipient(3), carol);
        assertEq(uint256(circle.status()), uint256(ArisanCircle.Status.Finished));
        assertEq(circle.totalPaidOut(), 90_000_000);

        // Net result: everyone paid 30 and received 30 — a pure rotation.
        assertEq(token.balanceOf(alice), aliceBefore);
        assertEq(token.balanceOf(bob), bobBefore);
        assertEq(token.balanceOf(carol), carolBefore);
    }

    function testCreatorIsFirstMemberAndFirstRecipient() public {
        circle = _threeMemberCircle();
        address[] memory members = circle.getMembers();
        assertEq(members[0], alice);
        assertEq(circle.scheduledRecipient(), alice);
    }

    function testAutoStartWhenFull() public {
        vm.prank(alice);
        address circleAddr = factory.createCircle("Penuh", CONTRIBUTION, 2, ROUND);
        ArisanCircle c = ArisanCircle(circleAddr);
        assertEq(uint256(c.status()), uint256(ArisanCircle.Status.Open));
        vm.prank(bob);
        c.join();
        assertEq(uint256(c.status()), uint256(ArisanCircle.Status.Active));
        assertEq(c.currentRound(), 1);
    }

    function testManualStartWithTwoMembers() public {
        vm.prank(alice);
        address circleAddr = factory.createCircle("Manual", CONTRIBUTION, 3, ROUND);
        ArisanCircle c = ArisanCircle(circleAddr);
        vm.prank(bob);
        c.join();
        assertEq(uint256(c.status()), uint256(ArisanCircle.Status.Open));
        vm.prank(alice);
        c.start();
        assertEq(uint256(c.status()), uint256(ArisanCircle.Status.Active));
        assertEq(c.currentRound(), 1);
    }

    // ---- missed contributions ----

    function testMissedRecipientTurnSkipped() public {
        circle = _threeMemberCircle();
        // Round 1: all contribute, alice gets the pot.
        _contribute(circle, alice);
        _contribute(circle, bob);
        _contribute(circle, carol);
        circle.advanceRound();

        // Round 2: bob is the scheduled recipient but does NOT contribute.
        // alice and carol contribute; the deadline must pass (round is not
        // complete), then the pot (20) must skip bob and go to carol.
        _contribute(circle, alice);
        _contribute(circle, carol);
        vm.warp(block.timestamp + ROUND + 1);
        uint256 carolBefore = token.balanceOf(carol);
        uint256 bobBefore = token.balanceOf(bob);
        circle.advanceRound();
        assertEq(circle.roundRecipient(2), carol, "pot must skip the member who missed");
        assertEq(circle.roundPayout(2), 20_000_000);
        assertEq(token.balanceOf(carol), carolBefore + 20_000_000);
        assertEq(token.balanceOf(bob), bobBefore, "bob gets nothing this round");
        assertEq(circle.missedRounds(bob), 1);
        assertEq(token.balanceOf(address(circle)), 0);

        // Round 3: bob is back in; all contribute, carol (scheduled) gets 30.
        _contribute(circle, alice);
        _contribute(circle, bob);
        _contribute(circle, carol);
        circle.advanceRound();
        assertEq(circle.roundRecipient(3), carol);
        assertEq(uint256(circle.status()), uint256(ArisanCircle.Status.Finished));
    }

    function testNobodyContributesRoundAdvancesWithNoPayout() public {
        circle = _threeMemberCircle();
        vm.warp(block.timestamp + ROUND + 1);
        assertTrue(circle.canAdvance());
        circle.advanceRound();
        assertEq(circle.roundRecipient(1), address(0));
        assertEq(circle.roundPayout(1), 0);
        assertEq(circle.currentRound(), 2);
        assertEq(uint256(circle.status()), uint256(ArisanCircle.Status.Active));
    }

    function testContributionAfterDeadlineStillCounts() public {
        circle = _threeMemberCircle();
        vm.warp(block.timestamp + ROUND + 1);
        // Late contribution before anyone advances the round.
        _contribute(circle, alice);
        assertTrue(circle.hasContributed(alice));
        assertEq(circle.currentPot(), CONTRIBUTION);
    }

    // ---- reverts / access control ----

    function testRevertDoubleContribution() public {
        circle = _threeMemberCircle();
        _contribute(circle, alice);
        vm.prank(alice);
        vm.expectRevert(ArisanCircle.AlreadyContributed.selector);
        circle.contribute();
    }

    function testRevertContributeWithoutAllowance() public {
        circle = _threeMemberCircle();
        // dave is not a member; use a fresh member without approval instead.
        vm.prank(alice);
        address circleAddr = factory.createCircle("NoApproval", CONTRIBUTION, 2, ROUND);
        ArisanCircle c = ArisanCircle(circleAddr);
        vm.prank(bob);
        c.join(); // auto-starts
        // bob never approved this circle
        vm.prank(bob);
        vm.expectRevert();
        c.contribute();
    }

    function testRevertNonMemberContribute() public {
        circle = _threeMemberCircle();
        vm.prank(dave);
        vm.expectRevert(ArisanCircle.NotMember.selector);
        circle.contribute();
    }

    function testRevertContributeBeforeStart() public {
        vm.prank(alice);
        address circleAddr = factory.createCircle("Belum", CONTRIBUTION, 3, ROUND);
        ArisanCircle c = ArisanCircle(circleAddr);
        vm.prank(alice);
        vm.expectRevert(ArisanCircle.NotActive.selector);
        c.contribute();
    }

    function testRevertAdvanceTooEarly() public {
        circle = _threeMemberCircle();
        _contribute(circle, alice);
        // Only 1 of 3 contributed and the deadline has not passed.
        vm.expectRevert(ArisanCircle.RoundNotReady.selector);
        circle.advanceRound();
    }

    function testRevertJoinAfterStart() public {
        circle = _threeMemberCircle(); // already Active
        vm.prank(dave);
        vm.expectRevert(ArisanCircle.NotOpen.selector);
        circle.join();
    }

    function testRevertJoinTwice() public {
        vm.prank(alice);
        address circleAddr = factory.createCircle("Ganda", CONTRIBUTION, 3, ROUND);
        ArisanCircle c = ArisanCircle(circleAddr);
        vm.prank(bob);
        c.join();
        vm.prank(bob);
        vm.expectRevert(ArisanCircle.AlreadyMember.selector);
        c.join();
    }

    function testRevertStartWithOneMember() public {
        vm.prank(alice);
        address circleAddr = factory.createCircle("Sendiri", CONTRIBUTION, 3, ROUND);
        ArisanCircle c = ArisanCircle(circleAddr);
        vm.prank(alice);
        vm.expectRevert(ArisanCircle.TooFewMembers.selector);
        c.start();
    }

    function testRevertStartByNonCreator() public {
        vm.prank(alice);
        address circleAddr = factory.createCircle("Bukan", CONTRIBUTION, 3, ROUND);
        ArisanCircle c = ArisanCircle(circleAddr);
        vm.prank(bob);
        c.join();
        vm.prank(bob);
        vm.expectRevert(ArisanCircle.NotCreator.selector);
        c.start();
    }

    function testRevertContributeAfterFinished() public {
        circle = _threeMemberCircle();
        for (uint256 r = 0; r < 3; r++) {
            _contribute(circle, alice);
            _contribute(circle, bob);
            _contribute(circle, carol);
            circle.advanceRound();
        }
        assertEq(uint256(circle.status()), uint256(ArisanCircle.Status.Finished));
        vm.prank(alice);
        vm.expectRevert(ArisanCircle.NotActive.selector);
        circle.contribute();
    }

    function testRevertInvalidParams() public {
        vm.prank(alice);
        vm.expectRevert(ArisanCircle.InvalidParams.selector);
        factory.createCircle("Nol", 0, 3, ROUND);
        vm.prank(alice);
        vm.expectRevert(ArisanCircle.InvalidParams.selector);
        factory.createCircle("Satu", CONTRIBUTION, 1, ROUND);
        vm.prank(alice);
        vm.expectRevert(ArisanCircle.InvalidParams.selector);
        factory.createCircle("Banyak", CONTRIBUTION, 21, ROUND);
        vm.prank(alice);
        vm.expectRevert(ArisanCircle.InvalidParams.selector);
        factory.createCircle("Cepat", CONTRIBUTION, 3, 30);
    }

    // ---- cancel ----

    function testCancelBeforeStart() public {
        vm.prank(alice);
        address circleAddr = factory.createCircle("Batal", CONTRIBUTION, 3, ROUND);
        ArisanCircle c = ArisanCircle(circleAddr);
        vm.prank(bob);
        c.join();
        vm.prank(alice);
        c.cancel();
        assertEq(uint256(c.status()), uint256(ArisanCircle.Status.Cancelled));
        vm.prank(carol);
        vm.expectRevert(ArisanCircle.NotOpen.selector);
        c.join();
    }

    function testRevertCancelAfterStart() public {
        circle = _threeMemberCircle();
        vm.prank(alice);
        vm.expectRevert(ArisanCircle.NotOpen.selector);
        circle.cancel();
    }

    function testRevertCancelByNonCreator() public {
        vm.prank(alice);
        address circleAddr = factory.createCircle("Batal2", CONTRIBUTION, 3, ROUND);
        ArisanCircle c = ArisanCircle(circleAddr);
        vm.prank(bob);
        vm.expectRevert(ArisanCircle.NotCreator.selector);
        c.cancel();
    }

    // ---- factory ----

    function testFactoryTracksCircles() public {
        assertEq(factory.circlesCount(), 0);
        vm.prank(alice);
        address c1 = factory.createCircle("Satu", CONTRIBUTION, 3, ROUND);
        vm.prank(bob);
        address c2 = factory.createCircle("Dua", CONTRIBUTION, 2, ROUND);
        assertEq(factory.circlesCount(), 2);
        assertTrue(factory.isCircle(c1));
        assertTrue(factory.isCircle(c2));
        address[] memory all = factory.getCircles();
        assertEq(all[0], c1);
        assertEq(all[1], c2);
    }

    // ---- views ----

    function testMemberStatusView() public {
        circle = _threeMemberCircle();
        (bool isM, uint256 idx, uint256 missed, bool contributedNow) = circle.memberStatus(bob);
        assertTrue(isM);
        assertEq(idx, 1);
        assertEq(missed, 0);
        assertFalse(contributedNow);
        _contribute(circle, bob);
        (, , , contributedNow) = circle.memberStatus(bob);
        assertTrue(contributedNow);
        (isM, idx,,) = circle.memberStatus(dave);
        assertFalse(isM);
        assertEq(idx, type(uint256).max);
    }

    function testAdvanceByNonMemberIsAllowed() public {
        circle = _threeMemberCircle();
        _contribute(circle, alice);
        _contribute(circle, bob);
        _contribute(circle, carol);
        // Dave is not a member, but anyone may settle a ready round.
        vm.prank(dave);
        circle.advanceRound();
        assertEq(circle.roundRecipient(1), alice);
    }

    function testDeadlineAdvanceWithPartialContributions() public {
        circle = _threeMemberCircle();
        _contribute(circle, alice);
        _contribute(circle, bob);
        // carol misses round 1; deadline passes; alice (scheduled, contributed) gets 20.
        vm.warp(block.timestamp + ROUND + 1);
        circle.advanceRound();
        assertEq(circle.roundRecipient(1), alice);
        assertEq(circle.roundPayout(1), 20_000_000);
        assertEq(circle.missedRounds(carol), 1);
        assertEq(token.balanceOf(address(circle)), 0);
    }
}
