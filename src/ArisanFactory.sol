// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ArisanCircle} from "./ArisanCircle.sol";

/// @title ArisanFactory — deploys ArisanCircle contracts and indexes them
/// @notice One factory per token. On the Aevum testnet the token is tUSD8
/// (0x456569838f1d43009A91ebA4263147Afd7233483); locally it is MockUSD8.
/// The factory holds no funds and takes no fees.
contract ArisanFactory {
    IERC20 public immutable token;

    address[] public circles;
    mapping(address => bool) public isCircle;

    event CircleCreated(
        address indexed circle, address indexed creator, string name, uint256 contribution, uint256 maxMembers, uint256 roundDuration
    );

    error InvalidParams();

    constructor(IERC20 _token) {
        if (address(_token) == address(0)) revert InvalidParams();
        token = _token;
    }

    /// @notice Deploy a new circle. The caller becomes its creator (and
    /// member #0, so they receive the first round's pot).
    function createCircle(string memory name, uint256 contribution, uint256 maxMembers, uint256 roundDuration)
        external
        returns (address circle)
    {
        circle = address(new ArisanCircle(token, msg.sender, name, contribution, maxMembers, roundDuration));
        circles.push(circle);
        isCircle[circle] = true;
        emit CircleCreated(circle, msg.sender, name, contribution, maxMembers, roundDuration);
    }

    function getCircles() external view returns (address[] memory) {
        return circles;
    }

    function circlesCount() external view returns (uint256) {
        return circles.length;
    }
}
