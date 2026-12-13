// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {OracleConsumer} from "../src/OracleConsumer.sol";
import {IOracleCoordinator} from "../src/interfaces/IOracleCoordinator.sol";

/// @title PriceConsumer
/// @notice Example: asks for the ETH price in USD from a public API and keeps the latest answer.
contract PriceConsumer is OracleConsumer {
    string public constant URL = "https://api.coinbase.com/v2/prices/ETH-USD/spot";
    string public constant PATH = "data.amount";

    string public latestPrice;
    bytes32 public lastRequestId;
    string public lastError;

    event PriceRequested(bytes32 indexed requestId);
    event PriceUpdated(bytes32 indexed requestId, string price);
    event PriceFailed(bytes32 indexed requestId, string reason);

    constructor(IOracleCoordinator coordinator_) OracleConsumer(coordinator_) {}

    function requestPrice() external returns (bytes32 requestId) {
        requestId = _requestData(URL, PATH);
        lastRequestId = requestId;
        emit PriceRequested(requestId);
    }

    function _onOracleResult(bytes32 requestId, bool success, string calldata result) internal override {
        if (requestId != lastRequestId) return; // ignore answers to superseded requests
        if (success) {
            latestPrice = result;
            emit PriceUpdated(requestId, result);
        } else {
            lastError = result;
            emit PriceFailed(requestId, result);
        }
    }
}
