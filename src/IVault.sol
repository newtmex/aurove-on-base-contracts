// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

/// @title IVault
/// @notice Custodies sAERO inventory and deposits it into `VeNftManager`.
/// @dev Separate from vote forwarding. Mirrors Mezo Vault vs VeNftManager split at a minimal Base surface.
interface IVault is IERC721Receiver {
    error ZeroAddress();
    error UnauthorizedLedgerOwner(address caller);
    error ManagedTokenNotHeld();
    error ManagerHasManagedToken(uint256 mTokenId);
    error ManagerMissingManagedToken();

    event ManagerUpdated(address indexed previousManager, address indexed newManager);
    event DepositManaged(uint256 indexed tokenId, address indexed from);
    event WithdrawManaged(uint256 indexed tokenId, address indexed to);

    function votingEscrow() external view returns (address);
    function ledger() external view returns (address);
    function manager() external view returns (address);

    function setManager(address newManager) external;

    /// @notice Pull `tokenId` from `from` (or use vault-held id) and deposit into the manager.
    /// @dev Requires manager `mTokenId == 0`. Uses `safeTransferFrom` so the manager registers.
    function depositManaged(uint256 tokenId, address from) external;

    /// @notice Release managed NFT from the manager back through this vault to `to`.
    function withdrawManaged(address to) external;
}
