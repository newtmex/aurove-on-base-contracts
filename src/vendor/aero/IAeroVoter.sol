// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice Clean-room subset of the Aero root Voter allocate surface.
/// @dev Selector `0xf02e634e` matches live Base Voter:
///      allocate(uint256,(uint256,uint128,uint256,uint256)[],(uint256,uint256,uint256,(address,uint128,bytes)[])[],address)
///      No Dromos source.
interface IAeroVoter {
    /// @notice Per-chain additive dispatch when moving power off virtual chain 0.
    struct ChainAllocationDispatch {
        uint256 chainId;
        uint128 delta;
        uint256 gasLimit;
        uint256 value;
    }

    /// @notice Absolute gauge weight for one gauge on a chain.
    struct GaugeAllocation {
        address gauge;
        uint128 allocated;
        bytes data;
    }

    /// @notice Gauge overwrite for a single chain, with optional leaf-message funding.
    struct GaugeAllocationDispatch {
        uint256 chainId;
        uint256 gasLimit;
        uint256 value;
        GaugeAllocation[] gauges;
    }

    /// @notice Allocate voting power for an sAERO `tokenId`.
    /// @param tokenId sAERO id owned or authorized by the caller.
    /// @param chainDispatches Additive chain deltas.
    /// @param gaugeDispatches Absolute gauge weights per chain; gauges ascending by address.
    /// @param refundRecipient Recipient of unused dispatch value.
    function allocate(
        uint256 tokenId,
        ChainAllocationDispatch[] calldata chainDispatches,
        GaugeAllocationDispatch[] calldata gaugeDispatches,
        address refundRecipient
    ) external payable;

    /// @notice Free (unallocated) weight parked on a chain for `tokenId`.
    function allocationChainAmounts(uint256 tokenId, uint256 chainId)
        external
        view
        returns (uint256);
}
