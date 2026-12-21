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

## Commands

```bash
forge build
forge test
forge fmt
```

## Layout

```text
src/        Solidity sources
test/       Foundry tests
script/     Forge scripts
lib/        forge-std + openzeppelin-contracts (git submodules)
```

`Counter` is a compile/test scaffold only. Replace it when Base architecture ADRs land.

## Nest

Tracked as the `packages/contracts` submodule of `newtmex/aurove-on-base`. Commit and push here first, then bump the submodule pointer in the parent monorepo.
