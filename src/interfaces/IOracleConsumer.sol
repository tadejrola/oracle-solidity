// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title IOracleConsumer
/// @notice Implemented by contracts that receive oracle answers. Inherit `OracleConsumer` instead of
///         implementing this directly: it checks that only the coordinator can call back.
interface IOracleConsumer {
    /// @notice Called by the coordinator with the answer to `requestId`.
    /// @param success True when `result` is the requested value, false when it is an error message.
    /// @param result The value at the requested JSON path, as a string (objects and arrays as JSON text).
    function oracleCallback(bytes32 requestId, bool success, string calldata result) external;
}
