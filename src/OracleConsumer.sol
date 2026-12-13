// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IOracleCoordinator} from "./interfaces/IOracleCoordinator.sol";
import {IOracleConsumer} from "./interfaces/IOracleConsumer.sol";

/// @title OracleConsumer
/// @notice Base contract for contracts that request off-chain JSON data.
/// @dev Inherit it, call `_requestData` to ask for a value and override `_onOracleResult` to receive it.
///      The callback can only come from the coordinator given at deployment.
abstract contract OracleConsumer is IOracleConsumer {
    /// @notice Gas forwarded to `_onOracleResult` when none is given; enough to store a short string.
    uint32 public constant DEFAULT_CALLBACK_GAS_LIMIT = 200_000;

    IOracleCoordinator public immutable coordinator;

    error OnlyCoordinator(address caller);

    constructor(IOracleCoordinator coordinator_) {
        coordinator = coordinator_;
    }

    /// @inheritdoc IOracleConsumer
    function oracleCallback(bytes32 requestId, bool success, string calldata result) external {
        if (msg.sender != address(coordinator)) revert OnlyCoordinator(msg.sender);
        _onOracleResult(requestId, success, result);
    }

    /// @notice Ask the oracle for the value at `path` in the JSON returned by `url`.
    /// @param path Dot/bracket path such as `data.price`, `[0].price_usd` or `items[2].name`;
    ///        empty for the whole document.
    function _requestData(string memory url, string memory path) internal returns (bytes32 requestId) {
        return coordinator.request(url, path, DEFAULT_CALLBACK_GAS_LIMIT);
    }

    /// @notice Same as `_requestData(url, path)`, with a custom gas limit for the callback.
    function _requestData(string memory url, string memory path, uint32 callbackGasLimit)
        internal
        returns (bytes32 requestId)
    {
        return coordinator.request(url, path, callbackGasLimit);
    }

    /// @notice Receives the answer to `requestId`.
    /// @param success True when `result` holds the value, false when it holds the reporter's error message.
    function _onOracleResult(bytes32 requestId, bool success, string calldata result) internal virtual;
}
