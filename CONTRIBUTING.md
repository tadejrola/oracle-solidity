# Contributing

Thanks for helping. Issues and pull requests are welcome: bug reports, docs fixes, new examples
and features alike. For larger changes, please open an issue first so we can agree on the approach.

## Setup

You need [Foundry](https://book.getfoundry.sh/getting-started/installation) and Node.js 22.18+.

```sh
git clone --recurse-submodules https://github.com/tadejrola/oracle-solidity
cd oracle-solidity
forge build
forge test

cd node
npm install
npm test
npm run typecheck
```

## Before you open a pull request

- `forge fmt` and `forge test` pass; new contract behaviour comes with a test.
- `npm test` and `npm run typecheck` pass in `node/` if you touched the reporter.
- Public functions, events and errors have NatSpec comments.
- User-visible changes are listed under *Unreleased* in `CHANGELOG.md`.
- Commits are small and their messages say *why*, e.g. `fix(coordinator): ...`, `docs: ...`.

## Security issues

Please report vulnerabilities privately, as described in [SECURITY.md](SECURITY.md), not in an issue.

## Code of conduct

This project follows the [Contributor Covenant](CODE_OF_CONDUCT.md). By taking part you agree to uphold it.
