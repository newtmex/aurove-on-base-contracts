// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";

import {SaeroVoteVault} from "../src/SaeroVoteVault.sol";
import {ISaeroVoteVault} from "../src/ISaeroVoteVault.sol";
import {IAeroVoter} from "../src/vendor/aero/IAeroVoter.sol";

contract MockSaero is ERC721 {
    constructor() ERC721("sAERO", "sAERO") {}

    function mint(address to, uint256 tokenId) external {
        _mint(to, tokenId);
    }
}

contract MockVoter is IAeroVoter {
    uint256 public lastTokenId;
    uint256 public callCount;

    function allocate(
        uint256 tokenId,
        ChainAllocationDispatch[] calldata,
        GaugeAllocationDispatch[] calldata,
        address
    ) external payable override {
        lastTokenId = tokenId;
        callCount += 1;
    }

    function allocationChainAmounts(uint256, uint256) external pure override returns (uint256) {
        return 0;
    }
}

contract SaeroVoteVaultTest is Test {
    MockSaero internal ve;
    MockVoter internal mockVoter;
    SaeroVoteVault internal vault;

    address internal owner = makeAddr("owner");
    address internal ledger = makeAddr("ledger");
    address internal maintainer = makeAddr("maintainer");
    address internal stranger = makeAddr("stranger");

    uint256 internal constant TOKEN_ID = 7;

    function setUp() public {
        ve = new MockSaero();
        mockVoter = new MockVoter();
        vault = new SaeroVoteVault(address(ve), address(mockVoter), ledger, owner);

        vm.prank(owner);
        vault.setVoteMaintainer(maintainer, true);

        ve.mint(ledger, TOKEN_ID);
        vm.prank(ledger);
        ve.approve(address(vault), TOKEN_ID);
    }

    function test_deposit_onlyLedger() public {
        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(ISaeroVoteVault.InvalidLedgerCaller.selector, stranger)
        );
        vault.deposit(TOKEN_ID);

        vm.prank(ledger);
        vault.deposit(TOKEN_ID);

        assertTrue(vault.isHeld(TOKEN_ID));
        assertEq(ve.ownerOf(TOKEN_ID), address(vault));
    }

    function test_withdraw_onlyLedger() public {
        vm.prank(ledger);
        vault.deposit(TOKEN_ID);

        address recipient = makeAddr("recipient");

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(ISaeroVoteVault.InvalidLedgerCaller.selector, stranger)
        );
        vault.withdraw(TOKEN_ID, recipient);

        vm.prank(ledger);
        vault.withdraw(TOKEN_ID, recipient);

        assertFalse(vault.isHeld(TOKEN_ID));
        assertEq(ve.ownerOf(TOKEN_ID), recipient);
    }

    function test_allocate_onlyVoteMaintainer() public {
        vm.prank(ledger);
        vault.deposit(TOKEN_ID);

        IAeroVoter.ChainAllocationDispatch[] memory chains =
            new IAeroVoter.ChainAllocationDispatch[](0);
        IAeroVoter.GaugeAllocationDispatch[] memory gauges =
            new IAeroVoter.GaugeAllocationDispatch[](0);

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(ISaeroVoteVault.UnauthorizedVoteMaintainer.selector, stranger)
        );
        vault.allocate(TOKEN_ID, chains, gauges, stranger);

        vm.prank(maintainer);
        vault.allocate(TOKEN_ID, chains, gauges, maintainer);

        assertEq(mockVoter.callCount(), 1);
        assertEq(mockVoter.lastTokenId(), TOKEN_ID);
        assertEq(ve.ownerOf(TOKEN_ID), address(vault));
    }

    function test_onERC721Received_rejectsNonLedger() public {
        uint256 otherId = 99;
        ve.mint(stranger, otherId);

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(ISaeroVoteVault.InvalidLedgerCaller.selector, stranger)
        );
        ve.safeTransferFrom(stranger, address(vault), otherId);
    }

    function test_onERC721Received_acceptsLedgerSafeTransfer() public {
        uint256 otherId = 42;
        ve.mint(ledger, otherId);

        vm.prank(ledger);
        ve.safeTransferFrom(ledger, address(vault), otherId);

        assertTrue(vault.isHeld(otherId));
        assertEq(ve.ownerOf(otherId), address(vault));
    }
}
