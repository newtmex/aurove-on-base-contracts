// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

import {IAeroVoter} from "./vendor/aero/IAeroVoter.sol";

/// @title ISaeroVoteVault
/// @notice Custodial sAERO vault with ledger-only deposit/withdraw and vote-maintainer allocate.
interface ISaeroVoteVault is IERC721Receiver {
    error ZeroAddress();
    error InvalidLedgerCaller(address caller);
    error UnauthorizedVoteMaintainer(address account);
    error TokenNotHeld(uint256 tokenId);
    error TokenAlreadyHeld(uint256 tokenId);
    error InvalidCollection(address collection);

    event LedgerUpdated(address indexed previousLedger, address indexed newLedger);
    event SetVoteMaintainerAllowed(address indexed account, bool allowed);
    event Deposit(address indexed ledger, uint256 indexed tokenId);
    event Withdraw(address indexed ledger, address indexed to, uint256 indexed tokenId);
    event Allocate(address indexed maintainer, uint256 indexed tokenId);

    function votingEscrow() external view returns (address);
    function voter() external view returns (address);
    function ledger() external view returns (address);
    function voteMaintainers(address account) external view returns (bool);
    function isHeld(uint256 tokenId) external view returns (bool);

    function setLedger(address newLedger) external;
    function setVoteMaintainer(address account, bool allowed) external;

    function deposit(uint256 tokenId) external;
    function withdraw(uint256 tokenId, address to) external;

    function allocate(
        uint256 tokenId,
        IAeroVoter.ChainAllocationDispatch[] calldata chainDispatches,
        IAeroVoter.GaugeAllocationDispatch[] calldata gaugeDispatches,
        address refundRecipient
    ) external payable;
}
