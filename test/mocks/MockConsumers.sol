// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {OracleConsumer} from "../../src/OracleConsumer.sol";
import {IOracleCoordinator} from "../../src/interfaces/IOracleCoordinator.sol";

/// Records every answer it receives.
contract RecordingConsumer is OracleConsumer {
    bytes32 public lastId;
    bool public lastSuccess;
    string public lastResult;
    uint256 public calls;

    constructor(IOracleCoordinator c) OracleConsumer(c) {}

    function ask(string calldata url, string calldata path) external returns (bytes32) {
        return _requestData(url, path);
    }

    function askWithGas(string calldata url, string calldata path, uint32 gasLimit) external returns (bytes32) {
        return _requestData(url, path, gasLimit);
    }

    function _onOracleResult(bytes32 id, bool success, string calldata result) internal override {
        lastId = id;
        lastSuccess = success;
        lastResult = result;
        ++calls;
    }
}

/// Always reverts in its callback.
contract RevertingConsumer is OracleConsumer {
    constructor(IOracleCoordinator c) OracleConsumer(c) {}

    function ask() external returns (bytes32) {
        return _requestData("https://example.com", "");
    }

    function _onOracleResult(bytes32, bool, string calldata) internal pure override {
        revert("consumer says no");
    }
}

/// Reverts with a huge revert message to try to burn the reporter's gas on return-data copying.
contract ReturnBombConsumer is OracleConsumer {
    constructor(IOracleCoordinator c) OracleConsumer(c) {}

    function ask() external returns (bytes32) {
        return _requestData("https://example.com", "", 1_000_000);
    }

    function _onOracleResult(bytes32, bool, string calldata) internal pure override {
        assembly {
            revert(0, 500000)
        }
    }
}

/// Uses up all the gas it is given and records how much that was.
contract GasMeterConsumer is OracleConsumer {
    uint256 public gasReceived;

    constructor(IOracleCoordinator c) OracleConsumer(c) {}

    function ask(uint32 gasLimit) external returns (bytes32) {
        return _requestData("https://example.com", "", gasLimit);
    }

    function _onOracleResult(bytes32, bool, string calldata) internal override {
        gasReceived = gasleft();
    }
}
