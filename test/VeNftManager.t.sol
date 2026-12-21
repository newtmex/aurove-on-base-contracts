// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

import {VeNftManager} from "../src/VeNftManager.sol";
import {IVeNftManager} from "../src/IVeNftManager.sol";
import {Vault} from "../src/Vault.sol";
import {IVault} from "../src/IVault.sol";
import {IAeroVoter} from "../src/vendor/aero/IAeroVoter.sol";

contract MockSaero is ERC721 {
    constructor() ERC721("sAERO", "sAERO") {}

    function mint(address to, uint256 tokenId) external {
        _mint(to, tokenId);
    }
}

contract MockLedger is Ownable {
    constructor(address owner_) Ownable(owner_) {}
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

contract MockERC20 is ERC20 {
    constructor() ERC20("Mock", "MOCK") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract VeNftManagerTest is Test {
    MockSaero internal ve;
    MockVoter internal mockVoter;
    MockLedger internal ledger;
    VeNftManager internal manager;
    Vault internal vault;

    address internal ledgerOwner = makeAddr("ledgerOwner");
    address internal maintainer = makeAddr("maintainer");
    address internal swapper = makeAddr("swapper");
    address internal stranger = makeAddr("stranger");

    uint256 internal constant TOKEN_ID = 7;

    function setUp() public {
        ve = new MockSaero();
        mockVoter = new MockVoter();
        ledger = new MockLedger(ledgerOwner);
        manager = new VeNftManager(address(ve), address(ledger));
        vault = new Vault(address(ve), address(ledger), address(manager));

        vm.startPrank(ledgerOwner);
        manager.setVault(address(vault));
        manager.setVoteMaintainerAllowed(maintainer, true);
        manager.setSwapMaintainerAllowed(swapper, true);
        manager.setVoterAllowed(address(mockVoter), true);
        vm.stopPrank();

        ve.mint(address(this), TOKEN_ID);
    }

    function test_registersFirstSafeTransferAsMTokenId() public {
        ve.safeTransferFrom(address(this), address(manager), TOKEN_ID);
        assertEq(manager.mTokenId(), TOKEN_ID);
        assertEq(ve.ownerOf(TOKEN_ID), address(manager));
    }

    function test_rejectsSecondManagedToken() public {
        ve.safeTransferFrom(address(this), address(manager), TOKEN_ID);

        uint256 otherId = 99;
        ve.mint(address(this), otherId);
        vm.expectRevert(
            abi.encodeWithSelector(IVeNftManager.ManagedTokenAlreadySet.selector, TOKEN_ID)
        );
        ve.safeTransferFrom(address(this), address(manager), otherId);
    }

    function test_rawTransferFromDoesNotRegister() public {
        ve.transferFrom(address(this), address(manager), TOKEN_ID);
        assertEq(manager.mTokenId(), 0);
        assertEq(ve.ownerOf(TOKEN_ID), address(manager));
    }

    function test_allowlists_onlyLedgerOwner() public {
        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(IVeNftManager.UnauthorizedLedgerOwner.selector, stranger)
        );
        manager.setVoteMaintainerAllowed(stranger, true);

        vm.prank(ledgerOwner);
        manager.setVoteMaintainerAllowed(stranger, true);
        assertTrue(manager.voteMaintainers(stranger));
    }

    function test_allocate_requiresMaintainerAllowlistedVoterAndMToken() public {
        IAeroVoter.ChainAllocationDispatch[] memory chains =
            new IAeroVoter.ChainAllocationDispatch[](0);
        IAeroVoter.GaugeAllocationDispatch[] memory gauges =
            new IAeroVoter.GaugeAllocationDispatch[](0);

        vm.prank(maintainer);
        vm.expectRevert(IVeNftManager.ManagedTokenNotSet.selector);
        manager.allocate(IAeroVoter(address(mockVoter)), chains, gauges, maintainer);

        ve.safeTransferFrom(address(this), address(manager), TOKEN_ID);

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(IVeNftManager.UnauthorizedVoteMaintainer.selector, stranger)
        );
        manager.allocate(IAeroVoter(address(mockVoter)), chains, gauges, stranger);

        address otherVoter = makeAddr("otherVoter");
        vm.prank(maintainer);
        vm.expectRevert(abi.encodeWithSelector(IVeNftManager.VoterNotAllowed.selector, otherVoter));
        manager.allocate(IAeroVoter(otherVoter), chains, gauges, maintainer);

        vm.prank(maintainer);
        manager.allocate(IAeroVoter(address(mockVoter)), chains, gauges, maintainer);

        assertEq(mockVoter.callCount(), 1);
        assertEq(mockVoter.lastTokenId(), TOKEN_ID);
    }

    function test_withdrawTokens_onlySwapMaintainer() public {
        MockERC20 token = new MockERC20();
        token.mint(address(manager), 100);

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(IVeNftManager.UnauthorizedSwapMaintainer.selector, stranger)
        );
        manager.withdrawTokens(IERC20(address(token)), 50);

        vm.prank(swapper);
        manager.withdrawTokens(IERC20(address(token)), 50);
        assertEq(token.balanceOf(swapper), 50);
    }

    function test_releaseManagedToVault_onlyVault() public {
        ve.safeTransferFrom(address(this), address(manager), TOKEN_ID);

        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IVeNftManager.UnauthorizedVault.selector, stranger));
        manager.releaseManagedToVault();

        vm.prank(ledgerOwner);
        vault.withdrawManaged(ledgerOwner);

        assertEq(manager.mTokenId(), 0);
        assertEq(ve.ownerOf(TOKEN_ID), ledgerOwner);
    }

    function test_vault_depositAndWithdrawManaged() public {
        ve.approve(address(vault), TOKEN_ID);

        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IVault.UnauthorizedLedgerOwner.selector, stranger));
        vault.depositManaged(TOKEN_ID, address(this));

        vm.prank(ledgerOwner);
        vault.depositManaged(TOKEN_ID, address(this));

        assertEq(manager.mTokenId(), TOKEN_ID);
        assertEq(ve.ownerOf(TOKEN_ID), address(manager));

        address recipient = makeAddr("recipient");
        vm.prank(ledgerOwner);
        vault.withdrawManaged(recipient);

        assertEq(manager.mTokenId(), 0);
        assertEq(ve.ownerOf(TOKEN_ID), recipient);
    }
}
