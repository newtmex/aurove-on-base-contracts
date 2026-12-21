// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";

import {SaeroVoteVault} from "../../src/SaeroVoteVault.sol";
import {ISaeroVoteVault} from "../../src/ISaeroVoteVault.sol";
import {AeroBaseAddresses} from "../../src/vendor/aero/AeroBaseAddresses.sol";
import {IAeroVoter} from "../../src/vendor/aero/IAeroVoter.sol";
import {IVotingEscrow} from "../../src/vendor/aero/IVotingEscrow.sol";

/// @notice Base mainnet fork: ledger-only sAERO custody and vote-maintainer allocate.
/// @dev Prefers BASE_MAINNET_RPC_URL, then BASE_RPC_URL. Skips when the fork is unavailable.
contract SaeroVoteVaultForkTest is Test {
    string internal constant DEFAULT_RPC = "https://mainnet.base.org";

    /// @dev Live activated Aero gauge observed in a successful Base allocate tx.
    address internal constant SAMPLE_GAUGE = 0x4262b2d1415345b98E656a56c2f12cDBb1118539;

    /// @dev sAERO with non-zero Base chain budget at recent tip (re-checked in setUp).
    uint256 internal constant SAMPLE_TOKEN_ID = 10;

    /// @dev Aero allocation cooldown (~47 hours) documented by iaero / public notes.
    uint256 internal constant ALLOCATE_COOLDOWN = 169_200;

    IVotingEscrow internal ve;
    IAeroVoter internal aeroVoter;
    SaeroVoteVault internal vault;

    address internal owner = makeAddr("owner");
    address internal ledger = makeAddr("ledger");
    address internal maintainer = makeAddr("maintainer");
    address internal stranger = makeAddr("stranger");

    bool internal forkReady;
    uint256 internal tokenId;
    address internal holder;

    function setUp() public {
        string memory rpc = vm.envOr("BASE_MAINNET_RPC_URL", vm.envOr("BASE_RPC_URL", DEFAULT_RPC));
        try vm.envUint("FORK_BLOCK") returns (uint256 blockNumber) {
            vm.createSelectFork(rpc, blockNumber);
        } catch {
            try vm.createSelectFork(rpc) {}
            catch {
                forkReady = false;
                return;
            }
        }

        ve = IVotingEscrow(AeroBaseAddresses.VOTING_ESCROW);
        aeroVoter = IAeroVoter(AeroBaseAddresses.VOTER);

        forkReady = block.chainid == AeroBaseAddresses.BASE_CHAIN_ID && address(ve).code.length > 0
            && address(aeroVoter).code.length > 0 && SAMPLE_GAUGE.code.length > 0;

        if (!forkReady) return;

        tokenId = SAMPLE_TOKEN_ID;
        try ve.ownerOf(tokenId) returns (address ownerOfToken) {
            holder = ownerOfToken;
        } catch {
            forkReady = false;
            return;
        }

        if (holder == address(0) || holder.code.length > 0) {
            // Prefer an EOA holder so transferFrom works without special vault logic.
            // Fall back to still attempting; many contracts allow transfer when authorized.
        }

        vault = new SaeroVoteVault(address(ve), address(aeroVoter), ledger, owner);
        vm.prank(owner);
        vault.setVoteMaintainer(maintainer, true);
    }

    modifier onlyFork() {
        vm.skip(!forkReady);
        _;
    }

    function test_fork_depositWithdraw_onlyLedger() public onlyFork {
        _depositFromHolder();

        assertTrue(vault.isHeld(tokenId));
        assertEq(ve.ownerOf(tokenId), address(vault));

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(ISaeroVoteVault.InvalidLedgerCaller.selector, stranger)
        );
        vault.deposit(tokenId);

        address recipient = makeAddr("recipient");

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(ISaeroVoteVault.InvalidLedgerCaller.selector, stranger)
        );
        vault.withdraw(tokenId, recipient);

        vm.prank(ledger);
        vault.withdraw(tokenId, recipient);

        assertFalse(vault.isHeld(tokenId));
        assertEq(ve.ownerOf(tokenId), recipient);
    }

    function test_fork_allocate_onlyVoteMaintainer_andSucceeds() public onlyFork {
        _depositFromHolder();

        uint256 baseBudget =
            aeroVoter.allocationChainAmounts(tokenId, AeroBaseAddresses.BASE_CHAIN_ID);
        vm.skip(baseBudget == 0);

        // Live selector nests gauges per chain: (chainId, gasLimit, value, GaugeAllocation[]).
        IAeroVoter.ChainAllocationDispatch[] memory chains =
            new IAeroVoter.ChainAllocationDispatch[](0);

        IAeroVoter.GaugeAllocation[] memory gaugeWeights = new IAeroVoter.GaugeAllocation[](1);
        gaugeWeights[0] = IAeroVoter.GaugeAllocation({
            gauge: SAMPLE_GAUGE, allocated: uint128(baseBudget), data: ""
        });

        IAeroVoter.GaugeAllocationDispatch[] memory gauges =
            new IAeroVoter.GaugeAllocationDispatch[](1);
        gauges[0] = IAeroVoter.GaugeAllocationDispatch({
            chainId: AeroBaseAddresses.BASE_CHAIN_ID, gasLimit: 0, value: 0, gauges: gaugeWeights
        });

        // Advance past allocate cooldown if the stake was recently allocated.
        vm.warp(block.timestamp + ALLOCATE_COOLDOWN + 1);

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(ISaeroVoteVault.UnauthorizedVoteMaintainer.selector, stranger)
        );
        vault.allocate(tokenId, chains, gauges, stranger);

        vm.prank(maintainer);
        vault.allocate(tokenId, chains, gauges, maintainer);

        assertEq(ve.ownerOf(tokenId), address(vault));
        assertTrue(vault.isHeld(tokenId));
        assertEq(
            aeroVoter.allocationChainAmounts(tokenId, AeroBaseAddresses.BASE_CHAIN_ID), baseBudget
        );
    }

    function _depositFromHolder() internal {
        vm.prank(holder);
        ve.approve(ledger, tokenId);

        vm.prank(holder);
        ve.transferFrom(holder, ledger, tokenId);

        vm.prank(ledger);
        ve.approve(address(vault), tokenId);

        vm.prank(ledger);
        vault.deposit(tokenId);
    }
}
