// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";

/// @notice Clean-room subset of Aero VotingEscrow (sAERO) used by VeNftManager, Vault, and fork tests.
/// @dev Do not vendor Dromos Restricted Use source. Extend only with public ABI surface as needed.
interface IVotingEscrow is IERC721 {
    /// @notice Whether `account` may operate on `tokenId` (owner or approved).
    function isAuthorized(address account, uint256 tokenId) external view returns (bool);

    /// @notice Locked AERO amount for a stake, when exposed by the live escrow.
    function staked(uint256 tokenId)
        external
        view
        returns (uint128 amount, uint128 end, bool permanent);
}
