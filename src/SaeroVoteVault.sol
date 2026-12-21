// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

import {ISaeroVoteVault} from "./ISaeroVoteVault.sol";
import {IAeroVoter} from "./vendor/aero/IAeroVoter.sol";
import {IVotingEscrow} from "./vendor/aero/IVotingEscrow.sol";

/// @title SaeroVoteVault
/// @notice Holds Aero sAERO NFTs for a single ledger and forwards allocate calls for vote maintainers.
/// @dev Mirrors Mezo VeNftManager custody rules at a high level: only `ledger` moves NFTs;
///      vote maintainers allocate through the vault while it owns the token.
contract SaeroVoteVault is Ownable, ReentrancyGuard, ISaeroVoteVault {
    address private immutable _votingEscrow;
    address private immutable _voter;

    address public override ledger;
    mapping(address account => bool allowed) public override voteMaintainers;
    mapping(uint256 tokenId => bool held) public override isHeld;

    modifier onlyLedger() {
        if (msg.sender != ledger) revert InvalidLedgerCaller(msg.sender);
        _;
    }

    modifier onlyVoteMaintainer() {
        if (!voteMaintainers[msg.sender]) revert UnauthorizedVoteMaintainer(msg.sender);
        _;
    }

    /// @param votingEscrow_ Aero VotingEscrow (sAERO) collection.
    /// @param voter_ Aero root Voter.
    /// @param ledger_ Sole account allowed to deposit and withdraw NFTs.
    /// @param owner_ Ownable admin (sets ledger and vote maintainers).
    constructor(address votingEscrow_, address voter_, address ledger_, address owner_)
        Ownable(owner_)
    {
        if (
            votingEscrow_ == address(0) || voter_ == address(0) || ledger_ == address(0)
                || owner_ == address(0)
        ) {
            revert ZeroAddress();
        }
        _votingEscrow = votingEscrow_;
        _voter = voter_;
        ledger = ledger_;
        emit LedgerUpdated(address(0), ledger_);
    }

    /// @inheritdoc ISaeroVoteVault
    function votingEscrow() external view override returns (address) {
        return _votingEscrow;
    }

    /// @inheritdoc ISaeroVoteVault
    function voter() external view override returns (address) {
        return _voter;
    }

    /// @inheritdoc ISaeroVoteVault
    function setLedger(address newLedger) external onlyOwner {
        if (newLedger == address(0)) revert ZeroAddress();
        address previous = ledger;
        ledger = newLedger;
        emit LedgerUpdated(previous, newLedger);
    }

    /// @inheritdoc ISaeroVoteVault
    function setVoteMaintainer(address account, bool allowed) external onlyOwner {
        if (account == address(0)) revert ZeroAddress();
        voteMaintainers[account] = allowed;
        emit SetVoteMaintainerAllowed(account, allowed);
    }

    /// @inheritdoc ISaeroVoteVault
    function deposit(uint256 tokenId) external nonReentrant onlyLedger {
        if (isHeld[tokenId]) revert TokenAlreadyHeld(tokenId);
        isHeld[tokenId] = true;
        IVotingEscrow ve = IVotingEscrow(_votingEscrow);
        ve.transferFrom(msg.sender, address(this), tokenId);
        if (ve.ownerOf(tokenId) != address(this)) revert TokenNotHeld(tokenId);
        emit Deposit(msg.sender, tokenId);
    }

    /// @inheritdoc ISaeroVoteVault
    function withdraw(uint256 tokenId, address to) external nonReentrant onlyLedger {
        if (to == address(0)) revert ZeroAddress();
        if (!isHeld[tokenId]) revert TokenNotHeld(tokenId);
        isHeld[tokenId] = false;
        IVotingEscrow(_votingEscrow).transferFrom(address(this), to, tokenId);
        emit Withdraw(msg.sender, to, tokenId);
    }

    /// @inheritdoc ISaeroVoteVault
    function allocate(
        uint256 tokenId,
        IAeroVoter.ChainAllocationDispatch[] calldata chainDispatches,
        IAeroVoter.GaugeAllocationDispatch[] calldata gaugeDispatches,
        address refundRecipient
    ) external payable nonReentrant onlyVoteMaintainer {
        if (!isHeld[tokenId]) revert TokenNotHeld(tokenId);
        if (IVotingEscrow(_votingEscrow).ownerOf(tokenId) != address(this)) {
            revert TokenNotHeld(tokenId);
        }

        IAeroVoter(_voter).allocate{value: msg.value}(
            tokenId, chainDispatches, gaugeDispatches, refundRecipient
        );
        emit Allocate(msg.sender, tokenId);
    }

    /// @inheritdoc IERC721Receiver
    /// @dev Accepts sAERO only when the ledger is the operator or previous owner, then marks held.
    function onERC721Received(address operator, address from, uint256 tokenId, bytes calldata)
        external
        override
        nonReentrant
        returns (bytes4)
    {
        if (msg.sender != _votingEscrow) revert InvalidCollection(msg.sender);
        if (operator != ledger && from != ledger) revert InvalidLedgerCaller(operator);
        if (isHeld[tokenId]) revert TokenAlreadyHeld(tokenId);

        isHeld[tokenId] = true;
        emit Deposit(ledger, tokenId);
        return IERC721Receiver.onERC721Received.selector;
    }
}
