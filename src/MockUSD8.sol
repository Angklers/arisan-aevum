// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title MockUSD8 — test-only stand-in for tUSD8 (6 decimals)
/// @notice NEVER deploy this on the Aevum testnet. It exists only so the
/// Arisan contracts and the local anvil demo can run without faucet funds.
/// On the Aevum testnet the real token is tUSD8 at
/// 0x456569838f1d43009A91ebA4263147Afd7233483 (6 decimals).
contract MockUSD8 is ERC20 {
    constructor() ERC20("Mock USD8", "mUSD8") {}

    function decimals() public pure override returns (uint8) {
        return 6;
    }

    /// @notice Anyone can mint in tests / local demo. Test-only.
    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}
