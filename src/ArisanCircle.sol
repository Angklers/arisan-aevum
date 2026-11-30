// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title ArisanCircle — an on-chain rotating savings circle (arisan) in tUSD8
/// @notice A group of members agrees on a fixed contribution per round. Every
/// round each member contributes that amount; the whole pot is paid to one
/// member, rotating in join order, until every member has received the pot
/// once. This is the Indonesian arisan pattern, enforced by the contract.
///
/// Round rules:
///  - The circle is created Open; members join until it is full (auto-start)
///    or the creator starts it with at least 2 members.
///  - Each round a member contributes exactly `contribution` of the token
///    (via `transferFrom`, so an approval is needed first).
///  - Anyone can call `advanceRound()` once every member has contributed OR
///    the round deadline has passed. The pot goes to the member whose turn
///    it is; if that member missed this round, the pot goes to the next
///    member in rotation order who did contribute. A member who misses a
///    round loses that cycle's turn (recorded in `missedRounds`) but stays
///    in the circle for later rounds. If nobody contributed, the round just
///    advances with no payout.
///  - After `memberCount` rounds every member has had one scheduled turn
///    and the circle is Finished. The pot is paid out in full every round,
///    so the contract never holds funds after a round settles.
///  - Contributions are still accepted after the deadline until the round is
///    advanced (late payers keep their turn).
///  - The creator can only cancel while the circle is Open, before any
///    contribution is possible — so no funds can ever be trapped by a cancel.
///
/// Security: reentrancy guard on state-changing external calls,
/// checks-effects-interactions (all state is updated before the payout
/// transfer), no owner backdoor, no upgradeability, bounded loops
/// (maxMembers is capped at 20).
contract ArisanCircle is ReentrancyGuard {
    using SafeERC20 for IERC20;

    enum Status {
        Open,
        Active,
        Finished,
        Cancelled
    }

    uint256 public constant MIN_MEMBERS = 2;
    uint256 public constant MAX_MEMBERS = 20;
    uint256 public constant MIN_ROUND_DURATION = 60; // seconds

    IERC20 public immutable token;
    address public immutable creator;
    string public name;
    uint256 public immutable contribution;
    uint256 public immutable maxMembers;
    uint256 public immutable roundDuration;

    Status public status;
    address[] public members;
    mapping(address => bool) public isMember;
    mapping(address => uint256) public memberIndex; // 0 = not a member, else index + 1

    uint256 public currentRound; // 0 while Open, 1-based while Active/Finished
    uint256 public roundDeadline;
    uint256 public totalPaidOut;

    mapping(uint256 => mapping(address => bool)) public contributed;
    mapping(uint256 => uint256) public roundPot;
    mapping(uint256 => uint256) public roundContributors;
    mapping(uint256 => address) public roundRecipient;
    mapping(uint256 => uint256) public roundPayout;
    mapping(address => uint256) public missedRounds;

    event MemberJoined(address indexed circle, address indexed member, uint256 memberCount);
    event CircleStarted(address indexed circle, uint256 firstDeadline);
    event Contributed(address indexed circle, uint256 indexed round, address indexed member, uint256 amount);
    event RoundAdvanced(address indexed circle, uint256 indexed round, address indexed recipient, uint256 amount);
    event Payout(address indexed circle, uint256 indexed round, address indexed recipient, uint256 amount);
    event CircleFinished(address indexed circle);
    event CircleCancelled(address indexed circle);

    error NotOpen();
    error NotActive();
    error AlreadyMember();
    error CircleFull();
    error NotMember();
    error NotCreator();
    error TooFewMembers();
    error AlreadyContributed();
    error RoundNotReady();
    error InvalidParams();

    constructor(
        IERC20 _token,
        address _creator,
        string memory _name,
        uint256 _contribution,
        uint256 _maxMembers,
        uint256 _roundDuration
    ) {
        if (
            address(_token) == address(0) || _creator == address(0) || _contribution == 0 || _maxMembers < MIN_MEMBERS
                || _maxMembers > MAX_MEMBERS || _roundDuration < MIN_ROUND_DURATION
        ) revert InvalidParams();
        token = _token;
        creator = _creator;
        name = _name;
        contribution = _contribution;
        maxMembers = _maxMembers;
        roundDuration = _roundDuration;
        status = Status.Open;

        // The creator is member #0 and therefore receives the first pot.
        members.push(_creator);
        isMember[_creator] = true;
        memberIndex[_creator] = 1;
        emit MemberJoined(address(this), _creator, 1);
    }

    /// @notice Join the circle while it is Open.
    function join() external {
        if (status != Status.Open) revert NotOpen();
        if (isMember[msg.sender]) revert AlreadyMember();
        if (members.length >= maxMembers) revert CircleFull();

        members.push(msg.sender);
        isMember[msg.sender] = true;
        memberIndex[msg.sender] = members.length; // index + 1
        emit MemberJoined(address(this), msg.sender, members.length);

        if (members.length == maxMembers) _start();
    }

    /// @notice Start the circle early (creator only, needs at least 2 members).
    function start() external {
        if (msg.sender != creator) revert NotCreator();
        if (status != Status.Open) revert NotOpen();
        if (members.length < MIN_MEMBERS) revert TooFewMembers();
        _start();
    }

    /// @notice Cancel before the circle starts (creator only). No funds can
    /// be held yet because contributions require an Active circle.
    function cancel() external {
        if (msg.sender != creator) revert NotCreator();
        if (status != Status.Open) revert NotOpen();
        status = Status.Cancelled;
        emit CircleCancelled(address(this));
    }

    /// @notice Contribute this round's fixed amount. Caller must have
    /// approved the circle to pull `contribution` of the token first.
    function contribute() external nonReentrant {
        if (status != Status.Active) revert NotActive();
        if (!isMember[msg.sender]) revert NotMember();
        if (contributed[currentRound][msg.sender]) revert AlreadyContributed();

        contributed[currentRound][msg.sender] = true;
        roundPot[currentRound] += contribution;
        roundContributors[currentRound] += 1;
        token.safeTransferFrom(msg.sender, address(this), contribution);
        emit Contributed(address(this), currentRound, msg.sender, contribution);
    }

    /// @notice Settle the current round and open the next one. Callable by
    /// anyone once every member contributed or the round deadline passed.
    function advanceRound() external nonReentrant {
        if (status != Status.Active) revert NotActive();
        if (!canAdvance()) revert RoundNotReady();

        uint256 round = currentRound;
        uint256 pot = roundPot[round];

        // The scheduled recipient is the member whose turn this round is,
        // rotating in join order. If they missed the round, the pot goes to
        // the next member in rotation who did contribute.
        address recipient = address(0);
        uint256 scheduled = (round - 1) % members.length;
        for (uint256 k = 0; k < members.length; k++) {
            address candidate = members[(scheduled + k) % members.length];
            if (contributed[round][candidate]) {
                recipient = candidate;
                break;
            }
        }

        // Record missed rounds for transparency.
        for (uint256 i = 0; i < members.length; i++) {
            if (!contributed[round][members[i]]) missedRounds[members[i]] += 1;
        }

        roundRecipient[round] = recipient;
        roundPayout[round] = recipient == address(0) ? 0 : pot;
        totalPaidOut += roundPayout[round];

        emit RoundAdvanced(address(this), round, recipient, roundPayout[round]);

        // Effects before the external transfer.
        if (round >= members.length) {
            status = Status.Finished;
            currentRound = round + 1;
            roundDeadline = 0;
            emit CircleFinished(address(this));
        } else {
            currentRound = round + 1;
            roundDeadline = block.timestamp + roundDuration;
        }

        if (recipient != address(0)) {
            token.safeTransfer(recipient, pot);
            emit Payout(address(this), round, recipient, pot);
        }
    }

    // ---- views ----

    function getMembers() external view returns (address[] memory) {
        return members;
    }

    function memberCount() external view returns (uint256) {
        return members.length;
    }

    function totalRounds() external view returns (uint256) {
        return members.length;
    }

    /// @notice The member scheduled to receive this round's pot.
    function scheduledRecipient() external view returns (address) {
        if (status != Status.Active) revert NotActive();
        return members[(currentRound - 1) % members.length];
    }

    /// @notice The pot collected so far this round.
    function currentPot() external view returns (uint256) {
        return roundPot[currentRound];
    }

    function hasContributed(address member) external view returns (bool) {
        return contributed[currentRound][member];
    }

    function isRoundComplete() public view returns (bool) {
        return status == Status.Active && roundContributors[currentRound] == members.length;
    }

    function canAdvance() public view returns (bool) {
        return status == Status.Active && (isRoundComplete() || block.timestamp >= roundDeadline);
    }

    function memberStatus(address member)
        external
        view
        returns (bool isMember_, uint256 joinedIndex, uint256 missed, bool contributedThisRound)
    {
        isMember_ = isMember[member];
        joinedIndex = isMember_ ? memberIndex[member] - 1 : type(uint256).max;
        missed = missedRounds[member];
        contributedThisRound = status == Status.Active ? contributed[currentRound][member] : false;
    }

    function _start() internal {
        status = Status.Active;
        currentRound = 1;
        roundDeadline = block.timestamp + roundDuration;
        emit CircleStarted(address(this), roundDeadline);
    }
}
