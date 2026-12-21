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

## SaeroVoteVault

Custodial vault over Aero **sAERO** (VotingEscrow ERC-721). Mirrors Mezo `VeNftManager` custody at a high level: only a configured **ledger** may deposit or withdraw NFTs; **vote maintainers** call `allocate` through the vault while it owns the token.

| Role | Powers |
| --- | --- |
| `owner` | `setLedger`, `setVoteMaintainer` |
| `ledger` | `deposit`, `withdraw`; also the only accepted operator/`from` in `onERC721Received` |
| `voteMaintainer` | `allocate` → Aero root `Voter.allocate` |

Base mainnet anchors (see `src/vendor/aero/AeroBaseAddresses.sol`):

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
src/                 Solidity sources (SaeroVoteVault + vendor/aero)
test/                Unit tests
test/fork/           Base mainnet fork tests
lib/                 forge-std + openzeppelin-contracts (git submodules)
```

## Nest

Tracked as the `packages/contracts` submodule of `newtmex/aurove-on-base`. Commit and push here first, then bump the submodule pointer in the parent monorepo.
