// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

import {IAeroVoter} from "./vendor/aero/IAeroVoter.sol";

/// @title IVeNftManager
/// @notice Mezo-named manager for one Aero sAERO position: allow-lists + vote forwarding.
/// @dev Mirrors `aurove/core` VeNftManager. Custody deposit/withdraw lives on `Vault`, not here.
interface IVeNftManager is IERC721Receiver {
    error ZeroAddress();
    error UnauthorizedLedgerOwner(address caller);
    error UnauthorizedVault(address caller);
    error UnauthorizedVoteMaintainer(address account);
    error UnauthorizedSwapMaintainer(address account);
    error VoterNotAllowed(address voter);
    error InvalidManagedVeNft(address veNft);
    error InvalidManagedTokenId(uint256 tokenId);
    error ManagedTokenNotSet();
    error ManagedTokenAlreadySet(uint256 mTokenId);
    error VaultNotSet();

    event SetVoteMaintainerAllowed(address indexed account, bool allowed);
    event SetSwapMaintainerAllowed(address indexed account, bool allowed);
    event SetVoterAllowed(address indexed voter, bool allowed);
    event LedgerUpdated(address indexed previousLedger, address indexed newLedger);
    event VaultUpdated(address indexed previousVault, address indexed newVault);
    event ManagedTokenSet(uint256 indexed mTokenId);
    event ManagedTokenReleased(address indexed vault, uint256 indexed mTokenId);
    event Allocate(address indexed maintainer, address indexed voter, uint256 indexed mTokenId);
    event WithdrawTokens(address indexed caller, address indexed token, uint256 amount);

    function votingEscrow() external view returns (address);
    function ledger() external view returns (address);
    function vault() external view returns (address);
    function mTokenId() external view returns (uint256);
    function voteMaintainers(address account) external view returns (bool);
    function swapMaintainers(address account) external view returns (bool);
    function allowedVoters(address voter) external view returns (bool);

    function setLedger(address newLedger) external;
    function setVault(address newVault) external;
    function setVoteMaintainerAllowed(address account, bool allowed) external;
    function setSwapMaintainerAllowed(address account, bool allowed) external;
    function setVoterAllowed(address voter, bool allowed) external;

    /// @notice Forward allocate for the managed sAERO through an allow-listed Aero voter.
    function allocate(
        IAeroVoter voter,
        IAeroVoter.ChainAllocationDispatch[] calldata chainDispatches,
        IAeroVoter.GaugeAllocationDispatch[] calldata gaugeDispatches,
        address refundRecipient
    ) external payable;

    function withdrawTokens(IERC20 token, uint256 amount) external;

    /// @notice Release `mTokenId` to the registered Vault. Vault-only; clears registration.
    function releaseManagedToVault() external;
}
