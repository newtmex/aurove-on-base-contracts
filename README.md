# `@aurove/base-contracts`

Foundry contracts package for [Aurove on Base](https://github.com/newtmex/aurove-on-base).

## Pins

| Setting | Value |
| --- | --- |
| solc | `0.8.28` |
| EVM | `cancun` |
| optimizer | on, `200` runs, `via_ir` |
| forge-std | `v1.16.1` (`620536f`) |
| OpenZeppelin | `v5.4.0` (`c64a1ed`) |

Matches `aurove/grow`, `aurove/id20`, and `aurove/horizon-contracts`.

## VeNftManager and Vault

Mezo naming: **`VeNftManager`** forwards allocate for one sAERO (`mTokenId`); **`Vault`** custodies deposit/withdraw. They stay separate.

### VeNftManager

| Concern | Behaviour |
| --- | --- |
| Registration | First `safeTransferFrom` of sAERO into the manager sets `mTokenId` (raw `transferFrom` does not) |
| Allow-lists | Ledger **owner** sets vote maintainers, swap maintainers, allow-listed voters, and the Vault address |
| Voting | Vote maintainers call `allocate(voter, …)` only through an allow-listed Aero `Voter` |
| ERC-20 sweep | Swap maintainers may `withdrawTokens` |
| Release | Only the registered Vault may `releaseManagedToVault` |

The manager is **not** Ownable. Admin authority is `IOwner(ledger).owner()`, as on Mezo.

| Role | Powers |
| --- | --- |
| Ledger owner | `setVoteMaintainerAllowed`, `setSwapMaintainerAllowed`, `setVoterAllowed`, `setLedger`, `setVault` |
| Vote maintainer | `allocate` → allow-listed `IAeroVoter.allocate` with `mTokenId` |
| Swap maintainer | `withdrawTokens` |
| Vault | `releaseManagedToVault` |

### Vault

| Concern | Behaviour |
| --- | --- |
| Deposit | Ledger owner `depositManaged(tokenId, from)` pulls sAERO and `safeTransferFrom`s it into the manager |
| Withdraw | Ledger owner `withdrawManaged(to)` releases via the manager then transfers to `to` |
| Voting | None — allocate stays on `VeNftManager` |

Base mainnet anchors (`src/vendor/aero/AeroBaseAddresses.sol`):

| Contract | Address |
| --- | --- |
| VotingEscrow (sAERO) | `0xBF7977E1521e9a3032bf7243Ee4712f311f13915` |
| Voter | `0x49d7d4f17Ec56Ef8fA04E464AF5D1A4942CC31e6` |
| AERO | `0x3f5bF3EdAc59d650D8fDf9657a71F2f904A3a4Ee` |

Vendor interfaces are clean-room ABI surfaces only. Do not vendor Dromos Restricted Use source.

## Commands

```bash
forge build
forge test
forge fmt

# Base mainnet fork suite (skips if RPC/fork unavailable)
BASE_MAINNET_RPC_URL=https://mainnet.base.org forge test --match-path test/fork -vv
```

`BASE_RPC_URL` is accepted as a fallback when `BASE_MAINNET_RPC_URL` is unset. Optional `FORK_BLOCK` pins the fork height.

## Layout

```text
src/                 VeNftManager, Vault, vendor/aero
test/                Unit tests
test/fork/           Base mainnet fork tests
lib/                 forge-std + openzeppelin-contracts (git submodules)
```

## Nest

Tracked as the `packages/contracts` submodule of `newtmex/aurove-on-base`. Commit and push here first, then bump the submodule pointer in the parent monorepo.
