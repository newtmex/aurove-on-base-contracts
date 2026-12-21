// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice Minimal Ownable surface used like Mezo's ledger-owner checks.
interface IOwner {
    function owner() external view returns (address);
}
