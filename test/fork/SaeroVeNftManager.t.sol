// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

import {SaeroVeNftManager} from "../../src/SaeroVeNftManager.sol";
import {ISaeroVeNftManager} from "../../src/ISaeroVeNftManager.sol";
import {AeroBaseAddresses} from "../../src/vendor/aero/AeroBaseAddresses.sol";
import {IAeroVoter} from "../../src/vendor/aero/IAeroVoter.sol";
import {IVotingEscrow} from "../../src/vendor/aero/IVotingEscrow.sol";

contract ForkMockLedger is Ownable {
    constructor(address owner_) Ownable(owner_) {}
}

/// @notice Base mainnet fork: Mezo-shaped SaeroVeNftManager against live VotingEscrow + Voter.
/// @dev Prefers BASE_MAINNET_RPC_URL, then BASE_RPC_URL. Skips when the fork is unavailable.
contract SaeroVeNftManagerForkTest is Test {
    string internal constant DEFAULT_RPC = "https://mainnet.base.org";

    address internal constant SAMPLE_GAUGE = 0x4262b2d1415345b98E656a56c2f12cDBb1118539;
    uint256 internal constant SAMPLE_TOKEN_ID = 10;
    uint256 internal constant ALLOCATE_COOLDOWN = 169_200;

    IVotingEscrow internal ve;
    IAeroVoter internal aeroVoter;
    ForkMockLedger internal ledger;
    SaeroVeNftManager internal manager;

    address internal ledgerOwner = makeAddr("ledgerOwner");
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

        ledger = new ForkMockLedger(ledgerOwner);
        manager = new SaeroVeNftManager(address(ve), address(ledger));

        vm.startPrank(ledgerOwner);
        manager.setVoteMaintainerAllowed(maintainer, true);
        manager.setVoterAllowed(address(aeroVoter), true);
        vm.stopPrank();
    }

    modifier onlyFork() {
        vm.skip(!forkReady);
        _;
    }

    function test_fork_registersManagedTokenViaSafeTransfer() public onlyFork {
        _moveTokenToManager();

        assertEq(manager.mTokenId(), tokenId);
        assertEq(ve.ownerOf(tokenId), address(manager));

        vm.prank(ledgerOwner);
        manager.rescueManagedToken(holder);
        assertEq(manager.mTokenId(), 0);
        assertEq(ve.ownerOf(tokenId), holder);
    }

    function test_fork_allocate_mezoStyleForwarding() public onlyFork {
        _moveTokenToManager();

        uint256 baseBudget =
            aeroVoter.allocationChainAmounts(tokenId, AeroBaseAddresses.BASE_CHAIN_ID);
        vm.skip(baseBudget == 0);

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

        vm.warp(block.timestamp + ALLOCATE_COOLDOWN + 1);

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(ISaeroVeNftManager.UnauthorizedVoteMaintainer.selector, stranger)
        );
        manager.allocate(aeroVoter, chains, gauges, stranger);

        address disallowed = makeAddr("disallowedVoter");
        vm.prank(maintainer);
        vm.expectRevert(
            abi.encodeWithSelector(ISaeroVeNftManager.VoterNotAllowed.selector, disallowed)
        );
        manager.allocate(IAeroVoter(disallowed), chains, gauges, maintainer);

        vm.prank(maintainer);
        manager.allocate(aeroVoter, chains, gauges, maintainer);

        assertEq(ve.ownerOf(tokenId), address(manager));
        assertEq(manager.mTokenId(), tokenId);
        assertEq(
            aeroVoter.allocationChainAmounts(tokenId, AeroBaseAddresses.BASE_CHAIN_ID), baseBudget
        );
    }

    function _moveTokenToManager() internal {
        vm.prank(holder);
        ve.approve(address(this), tokenId);
        // Pull as test contract then safeTransfer so onERC721Received registers mTokenId.
        vm.prank(holder);
        ve.transferFrom(holder, address(this), tokenId);
        ve.safeTransferFrom(address(this), address(manager), tokenId);
    }
}
