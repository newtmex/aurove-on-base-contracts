// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice Canonical Aero core addresses on Base mainnet (chain id 8453).
/// @dev Sourced from app.aero.xyz/docs/security. Re-verify before production use.
library AeroBaseAddresses {
    uint256 internal constant BASE_CHAIN_ID = 8453;

    address internal constant AERO = 0x3f5bF3EdAc59d650D8fDf9657a71F2f904A3a4Ee;
    address internal constant VOTING_ESCROW = 0xBF7977E1521e9a3032bf7243Ee4712f311f13915;
    address internal constant VOTER = 0x49d7d4f17Ec56Ef8fA04E464AF5D1A4942CC31e6;
    address internal constant LEAF_VOTER = 0x382409fad8503FbCdbB27A4211551fa03e884078;
}
