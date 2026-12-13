// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title IOracleCoordinator
/// @notice On-chain entry point of the oracle. Consumers file requests ("fetch this URL, read this JSON
///         path"), off-chain reporters fetch the value and deliver it back through `fulfill`.
interface IOracleCoordinator {
    /// @notice Emitted for every new request. Off-chain reporter nodes listen for this event.
    /// @param requestId Unique id of the request, also passed to the consumer's callback.
    /// @param consumer Contract that filed the request and receives the callback.
    /// @param url HTTP(S) URL the reporter fetches. It must return JSON.
    /// @param path Path to the value inside the JSON document, e.g. `data.price` or `[0].price_usd`.
    /// @param callbackGasLimit Gas the reporter must forward to the consumer's callback.
    event Requested(
        bytes32 indexed requestId, address indexed consumer, string url, string path, uint32 callbackGasLimit
    );

    /// @notice Emitted when a reporter answers a request.
    /// @param success Whether the reporter could fetch and read the value (false: `result` holds an error message).
    /// @param callbackSucceeded Whether the consumer's callback ran without reverting.
    event Fulfilled(
        bytes32 indexed requestId, address indexed reporter, bool success, bool callbackSucceeded
    );

    event ReporterUpdated(address indexed reporter, bool allowed);
    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    error NotOwner(address caller);
    error NotPendingOwner(address caller);
    error NotReporter(address caller);
    error UnknownRequest(bytes32 requestId);
    error InvalidCallbackGasLimit(uint32 requested, uint32 max);
    error InputTooLong(uint256 length, uint256 max);
    error EmptyUrl();
    error InsufficientGasForCallback(uint256 available, uint256 required);
    error ZeroAddress();

    /// @notice File a request. The caller (a contract) receives `IOracleConsumer.oracleCallback`.
    /// @return requestId Unique id of the request.
    function request(string calldata url, string calldata path, uint32 callbackGasLimit)
        external
        returns (bytes32 requestId);

    /// @notice Deliver the answer to a pending request. Only allowed reporters may call this.
    /// @param success True when `result` is the value read from the JSON, false when it is an error message.
    function fulfill(bytes32 requestId, bool success, string calldata result) external;

    /// @notice Whether `requestId` is waiting for an answer.
    function isPending(bytes32 requestId) external view returns (bool);

    /// @notice Whether `account` may answer requests.
    function isReporter(address account) external view returns (bool);
}
