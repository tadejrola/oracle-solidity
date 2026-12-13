// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IOracleCoordinator} from "./interfaces/IOracleCoordinator.sol";
import {IOracleConsumer} from "./interfaces/IOracleConsumer.sol";

/// @title OracleCoordinator
/// @notice A minimal request/response oracle for HTTP JSON data.
///
///         1. A consumer contract calls `request(url, path, gas)`; the coordinator emits `Requested`.
///         2. An off-chain reporter node sees the event, fetches `url`, reads the value at `path`.
///         3. The reporter calls `fulfill`, and the coordinator forwards the value to the consumer's
///            `oracleCallback` with exactly the gas the consumer asked for.
///
///         Trust model: consumers trust the owner-managed set of reporters to report honestly.
///         This is a single-operator oracle, suited to prototypes, hackathons and low-value data.
///         See SECURITY.md before relying on it for anything that holds value.
contract OracleCoordinator is IOracleCoordinator {
    /// @notice Upper bound for the gas a consumer may ask to receive in its callback.
    uint32 public constant MAX_CALLBACK_GAS_LIMIT = 2_000_000;
    /// @notice Upper bound for the byte length of a request's URL and path, to keep events cheap to index.
    uint256 public constant MAX_URL_LENGTH = 2048;
    uint256 public constant MAX_PATH_LENGTH = 256;
    /// @dev Gas the CALL opcode itself may cost before the callee starts (cold account access + base).
    uint256 private constant CALL_OVERHEAD = 5_000;

    struct PendingRequest {
        address consumer;
        uint32 callbackGasLimit;
    }

    address public owner;
    address public pendingOwner;

    /// @inheritdoc IOracleCoordinator
    mapping(address account => bool allowed) public isReporter;

    /// @notice Number of requests filed so far; part of each request id.
    uint256 public requestCount;

    mapping(bytes32 requestId => PendingRequest) private _pending;

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner(msg.sender);
        _;
    }

    /// @param initialOwner Account that manages reporters.
    /// @param initialReporters Accounts allowed to answer requests from the start. Several reporters let
    ///        a node send answers in parallel without nonce contention.
    constructor(address initialOwner, address[] memory initialReporters) {
        if (initialOwner == address(0)) revert ZeroAddress();
        owner = initialOwner;
        emit OwnershipTransferred(address(0), initialOwner);
        for (uint256 i; i < initialReporters.length; ++i) {
            _setReporter(initialReporters[i], true);
        }
    }

    // ---------------------------------------------------------------------------------------------
    // Requests
    // ---------------------------------------------------------------------------------------------

    /// @inheritdoc IOracleCoordinator
    function request(string calldata url, string calldata path, uint32 callbackGasLimit)
        external
        returns (bytes32 requestId)
    {
        if (bytes(url).length == 0) revert EmptyUrl();
        if (bytes(url).length > MAX_URL_LENGTH) revert InputTooLong(bytes(url).length, MAX_URL_LENGTH);
        if (bytes(path).length > MAX_PATH_LENGTH) revert InputTooLong(bytes(path).length, MAX_PATH_LENGTH);
        if (callbackGasLimit == 0 || callbackGasLimit > MAX_CALLBACK_GAS_LIMIT) {
            revert InvalidCallbackGasLimit(callbackGasLimit, MAX_CALLBACK_GAS_LIMIT);
        }

        requestId = keccak256(abi.encode(block.chainid, address(this), msg.sender, requestCount++));
        _pending[requestId] = PendingRequest({consumer: msg.sender, callbackGasLimit: callbackGasLimit});

        emit Requested(requestId, msg.sender, url, path, callbackGasLimit);
    }

    /// @inheritdoc IOracleCoordinator
    function fulfill(bytes32 requestId, bool success, string calldata result) external {
        if (!isReporter[msg.sender]) revert NotReporter(msg.sender);

        PendingRequest memory req = _pending[requestId];
        if (req.consumer == address(0)) revert UnknownRequest(requestId);
        delete _pending[requestId];

        bool callbackSucceeded = _callConsumer(
            req.consumer,
            req.callbackGasLimit,
            abi.encodeCall(IOracleConsumer.oracleCallback, (requestId, success, result))
        );

        emit Fulfilled(requestId, msg.sender, success, callbackSucceeded);
    }

    /// @inheritdoc IOracleCoordinator
    function isPending(bytes32 requestId) external view returns (bool) {
        return _pending[requestId].consumer != address(0);
    }

    /// @notice The consumer and callback gas limit of a pending request (zero values if not pending).
    function pendingRequest(bytes32 requestId) external view returns (address consumer, uint32 callbackGasLimit) {
        PendingRequest memory req = _pending[requestId];
        return (req.consumer, req.callbackGasLimit);
    }

    // ---------------------------------------------------------------------------------------------
    // Administration
    // ---------------------------------------------------------------------------------------------

    /// @notice Allow or disallow `reporter` to answer requests.
    function setReporter(address reporter, bool allowed) external onlyOwner {
        _setReporter(reporter, allowed);
    }

    /// @notice Start a two-step ownership transfer; `newOwner` must call `acceptOwnership`.
    function transferOwnership(address newOwner) external onlyOwner {
        pendingOwner = newOwner;
        emit OwnershipTransferStarted(owner, newOwner);
    }

    /// @notice Complete an ownership transfer started by the current owner.
    function acceptOwnership() external {
        if (msg.sender != pendingOwner) revert NotPendingOwner(msg.sender);
        emit OwnershipTransferred(owner, msg.sender);
        owner = msg.sender;
        pendingOwner = address(0);
    }

    // ---------------------------------------------------------------------------------------------
    // Internal
    // ---------------------------------------------------------------------------------------------

    function _setReporter(address reporter, bool allowed) private {
        if (reporter == address(0)) revert ZeroAddress();
        isReporter[reporter] = allowed;
        emit ReporterUpdated(reporter, allowed);
    }

    /// @dev Calls the consumer without copying its return data, so a consumer cannot burn the reporter's
    ///      gas with a huge revert message ("return bomb"). A revert in the consumer is reported in the
    ///      `Fulfilled` event and never undoes the fulfilment.
    ///      A reporter must not be able to make the callback fail by sending too little gas: after the
    ///      63/64 rule (EIP-150) the consumer must still receive its full gas limit, checked right before
    ///      the call so that encoding a large result cannot eat into it.
    function _callConsumer(address consumer, uint256 gasLimit, bytes memory data) private returns (bool ok) {
        if (consumer.code.length == 0) return false;
        uint256 required = (gasLimit * 64) / 63 + CALL_OVERHEAD;
        if (gasleft() < required) revert InsufficientGasForCallback(gasleft(), required);
        assembly ("memory-safe") {
            ok := call(gasLimit, consumer, 0, add(data, 0x20), mload(data), 0, 0)
        }
    }
}
