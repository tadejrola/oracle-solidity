# oracle-solidity

[![CI](https://github.com/tadejrola/oracle-solidity/actions/workflows/ci.yml/badge.svg)](https://github.com/tadejrola/oracle-solidity/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Solidity ^0.9.0](https://img.shields.io/badge/solidity-%5E0.9.0-363636.svg)](https://soliditylang.org)

**Bring any HTTP JSON value into a smart contract with a single request.** Your contract asks for
*"this URL, this field"*, and a reporter node fetches it and calls your contract back with the value.

```solidity
contract PriceConsumer is OracleConsumer {
    string public latestPrice;

    constructor(IOracleCoordinator c) OracleConsumer(c) {}

    function requestPrice() external {
        _requestData("https://api.coinbase.com/v2/prices/ETH-USD/spot", "data.amount");
    }

    function _onOracleResult(bytes32, bool success, string calldata result) internal override {
        if (success) latestPrice = result; // "3141.59"
    }
}
```

It is deliberately small: two contracts with no dependencies, about 200 lines of Solidity, and
a reference node of a few hundred lines of TypeScript. You can read all of it in one sitting,
deploy it in minutes, and adapt it to your own use.

> **Trust model.** This is a *single-operator* oracle: consumers trust the reporters that the
> coordinator's owner allows. Use it for prototypes, hackathons, internal tools and low-value data.
> Do not use it to secure significant funds. See [SECURITY.md](SECURITY.md).

## How it works

```mermaid
sequenceDiagram
    participant C as Your contract<br/>(OracleConsumer)
    participant O as OracleCoordinator
    participant R as Reporter node
    participant A as HTTP API

    C->>O: request(url, path, callbackGasLimit)
    O-->>R: event Requested(requestId, consumer, url, path)
    R->>A: GET url
    A-->>R: JSON
    R->>R: read value at path
    R->>O: fulfill(requestId, success, result)
    O->>C: oracleCallback(requestId, success, result)
```

- **`OracleCoordinator`** stores pending requests, emits `Requested`, and accepts answers only from
  reporters the owner has allowed. It forwards each answer to the consumer exactly once.
- **`OracleConsumer`** is the base contract you inherit. It only accepts callbacks from its
  coordinator, so nobody can feed your contract a forged answer.
- **The reporter node** (`node/`) watches for requests, fetches the URL, reads the value at the
  path, and calls `fulfill`. If the fetch fails, it answers with `success = false` and an error
  message, so your contract is never left guessing.

Guarantees the coordinator enforces:

| | |
|---|---|
| Authenticated answers | Only allowed reporters can fulfil requests, and only the coordinator can call consumers. |
| Exactly-once delivery | A request is removed before the callback runs, so it cannot be answered twice. |
| Guaranteed callback gas | A reporter cannot starve your callback: the coordinator reverts unless your full `callbackGasLimit` is available (EIP-150 63/64 rule). |
| Isolated consumers | A consumer whose callback reverts or returns a huge payload cannot block the reporter or other requests. |

## Install

Requires **Solidity 0.9** (`pragma solidity ^0.9.0`) and a toolchain that can fetch solc 0.9.0,
such as any recent Foundry or Hardhat.

**Foundry**

```sh
forge install tadejrola/oracle-solidity
```

```solidity
import {OracleConsumer} from "oracle-solidity/src/OracleConsumer.sol";
import {IOracleCoordinator} from "oracle-solidity/src/interfaces/IOracleCoordinator.sol";
```

**npm (Hardhat and others)**

```sh
npm install github:tadejrola/oracle-solidity
```

```solidity
import {OracleConsumer} from "oracle-solidity/src/OracleConsumer.sol";
```

## Use it

### 1. Write a consumer

Inherit `OracleConsumer`, call `_requestData(url, path)` and override `_onOracleResult`:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.9.0;

import {OracleConsumer} from "oracle-solidity/src/OracleConsumer.sol";
import {IOracleCoordinator} from "oracle-solidity/src/interfaces/IOracleCoordinator.sol";

contract WeatherBet is OracleConsumer {
    mapping(bytes32 requestId => bool) public pending;
    string public temperature;

    constructor(IOracleCoordinator coordinator) OracleConsumer(coordinator) {}

    function checkWeather() external {
        bytes32 id = _requestData(
            "https://api.open-meteo.com/v1/forecast?latitude=46.05&longitude=14.51&current=temperature_2m",
            "current.temperature_2m"
        );
        pending[id] = true;
    }

    function _onOracleResult(bytes32 id, bool success, string calldata result) internal override {
        if (!pending[id]) return;
        delete pending[id];
        if (success) temperature = result;
        // On failure, `result` is the reporter's error message, e.g. "HTTP 503".
    }
}
```

- **Results are strings.** Strings arrive as they are, and numbers, booleans and `null` arrive as
  their JSON text (`"42"`, `"true"`). Objects and arrays arrive as JSON. Parse numbers on-chain if
  you need them, or pick an API that returns the exact field you want.
- **Paths** use dots for keys and brackets for indices: `data.amount`, `[0].price_usd`,
  `items[2].name`, `rates["USD.cash"]`. Use an empty path for the whole document.
- **Callback gas** defaults to 200,000. Pass a third argument, `_requestData(url, path, gasLimit)`,
  for heavier callbacks (maximum 2,000,000).
- **Answers can fail or never come.** Handle `success == false` and don't design flows that lock
  funds while waiting for an answer.

A complete example with tests is in [`examples/PriceConsumer.sol`](examples/PriceConsumer.sol).

### 2. Deploy a coordinator

There is no shared public deployment. You run your own coordinator and reporter, which is the
point: you control who reports.

```sh
OWNER=0xYourOwner REPORTERS=0xYourReporter \
forge script script/Deploy.s.sol --rpc-url $RPC_URL --account deployer --broadcast
```

The owner can add or remove reporters later with `setReporter(address, bool)`, and hand over
ownership with `transferOwnership` followed by `acceptOwnership`.

### 3. Run a reporter node

```sh
cd node
npm install
cp .env.example .env   # set RPC_URL, COORDINATOR_ADDRESS, REPORTER_PRIVATE_KEY
node --env-file=.env src/index.ts
```

Or with Docker: `docker build -t oracle-reporter node && docker run --env-file node/.env oracle-reporter`.

The node logs JSON lines and answers requests one at a time. On startup, it can also pick up
requests that are still pending from `START_BLOCK`. Important settings:

| Variable | Default | |
|---|---|---|
| `ALLOWED_HOSTS` | *(any)* | Comma-separated hosts the node may fetch. Strongly recommended in production. |
| `MAX_RESULT_BYTES` | `1024` | Larger values are answered as a failure instead of being written on-chain. |
| `MAX_RESPONSE_BYTES` | `1000000` | Largest HTTP body the node will read. |
| `HTTP_TIMEOUT_MS` | `10000` | Per-request timeout. |
| `ALLOW_PRIVATE_NETWORKS` | `false` | Allow `localhost` and private IPs (local development only). |

## Develop

```sh
git clone --recurse-submodules https://github.com/tadejrola/oracle-solidity
cd oracle-solidity
forge test                 # contracts: unit and fuzz tests
cd node && npm install && npm test && npm run typecheck
```

```
src/
  OracleCoordinator.sol        requests, reporters, callbacks
  OracleConsumer.sol           base contract for consumers
  interfaces/                  IOracleCoordinator, IOracleConsumer
examples/PriceConsumer.sol     example consumer
script/Deploy.s.sol            deployment script
test/                          Foundry tests
node/                          reference reporter node (TypeScript, viem)
```

## Roadmap

Ideas that fit the project's "small and readable" goal, and where contributions are welcome:

- Request fees paid to reporters, with a refund after a timeout.
- Typed answers (`uint256`/`int256` with decimals) next to strings.
- Answers from *n-of-m* reporters, with the median or majority delivered.
- Deployments and reporter health on public testnets.

## History

This project started in 2018 as a Ropsten-only prototype with hard-coded addresses. Version 1.0 is
a full rewrite for Solidity 0.9 that keeps the original idea of URL plus JSON path. The old
contracts remain in git history up to commit `2f02283`. See [CHANGELOG.md](CHANGELOG.md).

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md). Please report security issues
privately, as described in [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE) © Tadej Rola
