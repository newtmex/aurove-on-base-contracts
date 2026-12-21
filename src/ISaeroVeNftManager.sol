// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

import {IAeroVoter} from "./vendor/aero/IAeroVoter.sol";

/// @title ISaeroVeNftManager
/// @notice Mezo-shaped manager for one Aero sAERO position: allow-lists + vote forwarding.
/// @dev Mirrors `aurove/core` VeNftManager architecture without Mezo managed-aggregation or rebases.
interface ISaeroVeNftManager is IERC721Receiver {
    error ZeroAddress();
    error InvalidLedgerCaller(address caller);
    error UnauthorizedLedgerOwner(address caller);
    error UnauthorizedVoteMaintainer(address account);
    error UnauthorizedSwapMaintainer(address account);
    error VoterNotAllowed(address voter);
    error InvalidManagedVeNft(address veNft);
    error InvalidManagedTokenId(uint256 tokenId);
    error ManagedTokenNotSet();
    error ManagedTokenAlreadySet(uint256 mTokenId);

    event SetVoteMaintainerAllowed(address indexed account, bool allowed);
    event SetSwapMaintainerAllowed(address indexed account, bool allowed);
    event SetVoterAllowed(address indexed voter, bool allowed);
    event LedgerUpdated(address indexed previousLedger, address indexed newLedger);
    event ManagedTokenSet(uint256 indexed mTokenId);
    event Allocate(address indexed maintainer, address indexed voter, uint256 indexed mTokenId);
    event WithdrawTokens(address indexed caller, address indexed token, uint256 amount);
    event RescueManagedToken(address indexed to, uint256 indexed mTokenId);

    function votingEscrow() external view returns (address);
    function ledger() external view returns (address);
    function mTokenId() external view returns (uint256);
    function voteMaintainers(address account) external view returns (bool);
    function swapMaintainers(address account) external view returns (bool);
    function allowedVoters(address voter) external view returns (bool);

    function setLedger(address newLedger) external;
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

    /// @notice Ledger-owner rescue of the managed NFT (Base stand-in until a full Vault exists).
    function rescueManagedToken(address to) external;
}
