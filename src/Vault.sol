// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {IVault} from "./IVault.sol";
import {IVeNftManager} from "./IVeNftManager.sol";
import {IOwner} from "./vendor/IOwner.sol";
import {IVotingEscrow} from "./vendor/aero/IVotingEscrow.sol";

/// @title Vault
/// @notice Custodies sAERO and deposits/withdraws the managed position into `VeNftManager`.
/// @dev Vote allocate stays on the manager. This contract is not Ownable; admin is ledger owner.
contract Vault is ReentrancyGuard, IVault {
    address private immutable _votingEscrow;
    address private immutable _ledger;
    address private _manager;

    modifier onlyLedgerOwner() {
        if (msg.sender != IOwner(_ledger).owner()) {
            revert UnauthorizedLedgerOwner(msg.sender);
        }
        _;
    }

    /// @param votingEscrow_ Aero VotingEscrow (sAERO) collection.
    /// @param ledger_ Ledger contract exposing `owner()`.
    /// @param manager_ VeNftManager that will hold `mTokenId` after deposit.
    constructor(address votingEscrow_, address ledger_, address manager_) {
        if (votingEscrow_ == address(0) || ledger_ == address(0) || manager_ == address(0)) {
            revert ZeroAddress();
        }
        _votingEscrow = votingEscrow_;
        _ledger = ledger_;
        _manager = manager_;
        emit ManagerUpdated(address(0), manager_);
    }

    /// @inheritdoc IVault
    function votingEscrow() external view override returns (address) {
        return _votingEscrow;
    }

    /// @inheritdoc IVault
    function ledger() external view override returns (address) {
        return _ledger;
    }

    /// @inheritdoc IVault
    function manager() external view override returns (address) {
        return _manager;
    }

    /// @inheritdoc IVault
    function setManager(address newManager) external override onlyLedgerOwner {
        if (newManager == address(0)) revert ZeroAddress();
        address previous = _manager;
        _manager = newManager;
        emit ManagerUpdated(previous, newManager);
    }

    /// @inheritdoc IVault
    function depositManaged(uint256 tokenId, address from)
        external
        override
        nonReentrant
        onlyLedgerOwner
    {
        if (from == address(0)) revert ZeroAddress();
        IVeNftManager mgr = IVeNftManager(_manager);
        uint256 existing = mgr.mTokenId();
        if (existing != 0) revert ManagerHasManagedToken(existing);

        IVotingEscrow ve = IVotingEscrow(_votingEscrow);
        if (ve.ownerOf(tokenId) != address(this)) {
            ve.transferFrom(from, address(this), tokenId);
        }
        ve.safeTransferFrom(address(this), address(mgr), tokenId);
        if (mgr.mTokenId() != tokenId) revert ManagerMissingManagedToken();
        emit DepositManaged(tokenId, from);
    }

    /// @inheritdoc IVault
    function withdrawManaged(address to) external override nonReentrant onlyLedgerOwner {
        if (to == address(0)) revert ZeroAddress();
        IVeNftManager mgr = IVeNftManager(_manager);
        uint256 managedTokenId = mgr.mTokenId();
        if (managedTokenId == 0) revert ManagerMissingManagedToken();

        mgr.releaseManagedToVault();
        if (IVotingEscrow(_votingEscrow).ownerOf(managedTokenId) != address(this)) {
            revert ManagedTokenNotHeld();
        }
        IVotingEscrow(_votingEscrow).transferFrom(address(this), to, managedTokenId);
        emit WithdrawManaged(managedTokenId, to);
    }

    /// @dev Accept incidental safe transfers (e.g. staging before `depositManaged`).
    function onERC721Received(address, address, uint256, bytes calldata)
        external
        pure
        override
        returns (bytes4)
    {
        return IERC721Receiver.onERC721Received.selector;
    }
}
