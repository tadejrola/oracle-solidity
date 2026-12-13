# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [1.0.0] - Unreleased

A rewrite of the 2018 prototype into a maintained package.

### Added
- `OracleCoordinator`: request ids, an owner-managed set of reporters, two-step ownership,
  guaranteed callback gas (EIP-150 safe), protection against reverting and return-bomb consumers,
  explicit success/failure answers and input length limits.
- `OracleConsumer` base contract that only accepts callbacks from its coordinator.
- `PriceConsumer` example, Foundry deploy script and a full Foundry test suite with fuzzing.
- Reference reporter node in TypeScript (viem): event watching and backfill, JSON path reader,
  timeouts, response/result size limits, SSRF protection and a host allowlist.
- MIT license, contributing guide, security policy, code of conduct and CI.

### Changed
- Solidity `^0.4.24` → `^0.9.0` (the first breaking compiler release since 0.8; 0.8 projects cannot import these files); the package installs with Foundry or npm instead of a
  `github.com/...` import.
- Callbacks go through the coordinator (`oracleCallback`) instead of the reporter calling the
  consumer's `__callback` directly, so consumers can verify where an answer came from.

### Removed
- `Oracle_Ropsten*.sol`, `Oracle_Feri.sol` and `OracleService*.sol`, which were tied to
  hard-coded Ropsten addresses (Ropsten was shut down in 2022). They remain in git history
  up to commit `2f02283`.

## [0.1.0] - 2018-06-27

- Prototype: `OracleService` emitting `API_call` events and an `Oracle` base contract for Ropsten.
