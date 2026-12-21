// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {ISaeroVeNftManager} from "./ISaeroVeNftManager.sol";
import {IOwner} from "./vendor/IOwner.sol";
import {IAeroVoter} from "./vendor/aero/IAeroVoter.sol";
import {IVotingEscrow} from "./vendor/aero/IVotingEscrow.sol";

/// @title SaeroVeNftManager
/// @notice Owns one Aero sAERO and forwards allocate through allow-listed voters.
/// @dev Architecture mirrors Mezo `VeNftManager`:
///      - single `mTokenId` registered via `safeTransferFrom` / `onERC721Received`
///      - ledger owner controls vote/swap/voter allow-lists
///      - vote maintainers forward votes; manager is not Ownable
///      Aero has no Mezo MANAGED aggregation type; any sAERO id may become `mTokenId` once.
contract SaeroVeNftManager is ReentrancyGuard, ISaeroVeNftManager {
    using SafeERC20 for IERC20;

    address private immutable _votingEscrow;

    address private _ledger;
    uint256 private _mTokenId;
    mapping(address account => bool allowed) private _voteMaintainers;
    mapping(address account => bool allowed) private _swapMaintainers;
    mapping(address voter => bool allowed) private _allowedVoters;

    modifier onlyLedgerOwner() {
        _onlyLedgerOwner();
        _;
    }

    /// @param votingEscrow_ Aero VotingEscrow (sAERO) collection.
    /// @param ledger_ Ledger contract (must expose `owner()` like Mezo Ledger).
    constructor(address votingEscrow_, address ledger_) {
        if (votingEscrow_ == address(0) || ledger_ == address(0)) revert ZeroAddress();
        _votingEscrow = votingEscrow_;
        _ledger = ledger_;
        emit LedgerUpdated(address(0), ledger_);
    }

    /*//////////////////////////////////////////////////////////////
                           CONFIGURATION VIEWS
    //////////////////////////////////////////////////////////////*/

    /// @inheritdoc ISaeroVeNftManager
    function votingEscrow() external view override returns (address) {
        return _votingEscrow;
    }

    /// @inheritdoc ISaeroVeNftManager
    function ledger() external view override returns (address) {
        return _ledger;
    }

    /// @inheritdoc ISaeroVeNftManager
    function mTokenId() external view override returns (uint256) {
        return _mTokenId;
    }

    /// @inheritdoc ISaeroVeNftManager
    function voteMaintainers(address account) external view override returns (bool) {
        return _voteMaintainers[account];
    }

    /// @inheritdoc ISaeroVeNftManager
    function swapMaintainers(address account) external view override returns (bool) {
        return _swapMaintainers[account];
    }

    /// @inheritdoc ISaeroVeNftManager
    function allowedVoters(address voter) external view override returns (bool) {
        return _allowedVoters[voter];
    }

    /*//////////////////////////////////////////////////////////////
                         ALLOWLIST ADMINISTRATION
    //////////////////////////////////////////////////////////////*/

    /// @inheritdoc ISaeroVeNftManager
    function setLedger(address newLedger) external override onlyLedgerOwner {
        if (newLedger == address(0)) revert ZeroAddress();
        // Touch owner() so a non-Ownable ledger cannot be installed.
        IOwner(newLedger).owner();
        address previous = _ledger;
        _ledger = newLedger;
        emit LedgerUpdated(previous, newLedger);
    }

    /// @inheritdoc ISaeroVeNftManager
    function setVoteMaintainerAllowed(address account, bool allowed)
        external
        override
        onlyLedgerOwner
    {
        if (account == address(0)) revert ZeroAddress();
        _voteMaintainers[account] = allowed;
        emit SetVoteMaintainerAllowed(account, allowed);
    }

    /// @inheritdoc ISaeroVeNftManager
    function setSwapMaintainerAllowed(address account, bool allowed)
        external
        override
        onlyLedgerOwner
    {
        if (account == address(0)) revert ZeroAddress();
        _swapMaintainers[account] = allowed;
        emit SetSwapMaintainerAllowed(account, allowed);
    }

    /// @inheritdoc ISaeroVeNftManager
    function setVoterAllowed(address voter, bool allowed) external override onlyLedgerOwner {
        if (voter == address(0)) revert ZeroAddress();
        _allowedVoters[voter] = allowed;
        emit SetVoterAllowed(voter, allowed);
    }

    /*//////////////////////////////////////////////////////////////
                          VOTE-MAINTAINER ACTIONS
    //////////////////////////////////////////////////////////////*/

    /// @inheritdoc ISaeroVeNftManager
    function allocate(
        IAeroVoter voter,
        IAeroVoter.ChainAllocationDispatch[] calldata chainDispatches,
        IAeroVoter.GaugeAllocationDispatch[] calldata gaugeDispatches,
        address refundRecipient
    ) external payable override nonReentrant {
        address voterAddress = address(voter);
        uint256 managedTokenId = _requireVoteForwarding(voterAddress);
        voter.allocate{value: msg.value}(
            managedTokenId, chainDispatches, gaugeDispatches, refundRecipient
        );
        emit Allocate(msg.sender, voterAddress, managedTokenId);
    }

    /*//////////////////////////////////////////////////////////////
                          SWAP-MAINTAINER ACTIONS
    //////////////////////////////////////////////////////////////*/

    /// @inheritdoc ISaeroVeNftManager
    function withdrawTokens(IERC20 token, uint256 amount) external override nonReentrant {
        if (address(token) == address(0)) revert ZeroAddress();
        if (!_swapMaintainers[msg.sender]) revert UnauthorizedSwapMaintainer(msg.sender);
        token.safeTransfer(msg.sender, amount);
        emit WithdrawTokens(msg.sender, address(token), amount);
    }

    /*//////////////////////////////////////////////////////////////
                            LEDGER-OWNER RESCUE
    //////////////////////////////////////////////////////////////*/

    /// @inheritdoc ISaeroVeNftManager
    /// @dev Mezo keeps the managed NFT on the manager permanently; Base needs an explicit
    ///      rescue until a Vault/Ledger stack owns recovery. Clears `mTokenId` after transfer.
    function rescueManagedToken(address to) external override nonReentrant onlyLedgerOwner {
        if (to == address(0)) revert ZeroAddress();
        uint256 managedTokenId = _requireManagedTokenId();
        _mTokenId = 0;
        IVotingEscrow(_votingEscrow).transferFrom(address(this), to, managedTokenId);
        emit RescueManagedToken(to, managedTokenId);
    }

    /*//////////////////////////////////////////////////////////////
                            ERC721 RECEIVER
    //////////////////////////////////////////////////////////////*/

    /// @dev First sAERO sent with `safeTransferFrom` becomes permanent `mTokenId`.
    ///      Operator/from are unrestricted (Mezo VeNftManager behaviour). Raw `transferFrom`
    ///      bypasses this callback and does not register the token.
    function onERC721Received(address, address, uint256 tokenId, bytes calldata)
        external
        override
        nonReentrant
        returns (bytes4)
    {
        if (msg.sender != _votingEscrow) revert InvalidManagedVeNft(msg.sender);
        if (_mTokenId != 0) revert ManagedTokenAlreadySet(_mTokenId);
        if (tokenId == 0) revert InvalidManagedTokenId(tokenId);

        _mTokenId = tokenId;
        emit ManagedTokenSet(tokenId);
        return IERC721Receiver.onERC721Received.selector;
    }

    /*//////////////////////////////////////////////////////////////
                            ACCESS HELPERS
    //////////////////////////////////////////////////////////////*/

    function _onlyLedgerOwner() internal view {
        if (msg.sender != IOwner(_ledger).owner()) {
            revert UnauthorizedLedgerOwner(msg.sender);
        }
    }

    /// @dev Vote-forwarding entrypoints share this check order: maintainer, nonzero voter,
    ///      allowlisted voter, then a registered managed token id.
    function _requireVoteForwarding(address voterAddress)
        private
        view
        returns (uint256 managedTokenId)
    {
        if (!_voteMaintainers[msg.sender]) revert UnauthorizedVoteMaintainer(msg.sender);
        if (voterAddress == address(0)) revert ZeroAddress();
        if (!_allowedVoters[voterAddress]) revert VoterNotAllowed(voterAddress);
        managedTokenId = _requireManagedTokenId();
    }

    function _requireManagedTokenId() private view returns (uint256 managedTokenId) {
        managedTokenId = _mTokenId;
        if (managedTokenId == 0) revert ManagedTokenNotSet();
    }
}
