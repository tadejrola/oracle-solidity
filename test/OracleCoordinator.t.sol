// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {OracleCoordinator} from "../src/OracleCoordinator.sol";
import {OracleConsumer} from "../src/OracleConsumer.sol";
import {IOracleCoordinator} from "../src/interfaces/IOracleCoordinator.sol";
import {
    RecordingConsumer, RevertingConsumer, ReturnBombConsumer, GasMeterConsumer
} from "./mocks/MockConsumers.sol";
import {PriceConsumer} from "../examples/PriceConsumer.sol";

contract OracleCoordinatorTest is Test {
    OracleCoordinator internal coordinator;
    RecordingConsumer internal consumer;

    address internal owner = makeAddr("owner");
    address internal reporter = makeAddr("reporter");
    address internal stranger = makeAddr("stranger");

    string internal constant URL = "https://api.example.com/price";
    string internal constant PATH = "data.amount";

    function setUp() public {
        address[] memory reporters = new address[](1);
        reporters[0] = reporter;
        coordinator = new OracleCoordinator(owner, reporters);
        consumer = new RecordingConsumer(coordinator);
    }

    // ------------------------------------------------------------------ construction

    function test_constructor_setsOwnerAndReporters() public view {
        assertEq(coordinator.owner(), owner);
        assertTrue(coordinator.isReporter(reporter));
        assertFalse(coordinator.isReporter(stranger));
    }

    function test_constructor_rejectsZeroOwner() public {
        vm.expectRevert(IOracleCoordinator.ZeroAddress.selector);
        new OracleCoordinator(address(0), new address[](0));
    }

    // ------------------------------------------------------------------ request

    function test_request_emitsEventAndStoresPending() public {
        bytes32 expectedId = keccak256(abi.encode(block.chainid, address(coordinator), address(consumer), uint256(0)));

        vm.expectEmit(address(coordinator));
        emit IOracleCoordinator.Requested(expectedId, address(consumer), URL, PATH, 200_000);
        bytes32 id = consumer.ask(URL, PATH);

        assertEq(id, expectedId);
        assertTrue(coordinator.isPending(id));
        (address c, uint32 gasLimit) = coordinator.pendingRequest(id);
        assertEq(c, address(consumer));
        assertEq(gasLimit, 200_000);
        assertEq(coordinator.requestCount(), 1);
    }

    function test_request_idsAreUnique() public {
        bytes32 a = consumer.ask(URL, PATH);
        bytes32 b = consumer.ask(URL, PATH);
        assertTrue(a != b);
    }

    function test_request_rejectsEmptyUrl() public {
        vm.expectRevert(IOracleCoordinator.EmptyUrl.selector);
        consumer.ask("", PATH);
    }

    function test_request_rejectsTooLongUrl() public {
        string memory url = string(new bytes(2049));
        vm.expectRevert(abi.encodeWithSelector(IOracleCoordinator.InputTooLong.selector, 2049, 2048));
        consumer.ask(url, PATH);
    }

    function test_request_rejectsTooLongPath() public {
        string memory path = string(new bytes(257));
        vm.expectRevert(abi.encodeWithSelector(IOracleCoordinator.InputTooLong.selector, 257, 256));
        consumer.ask(URL, path);
    }

    function test_request_rejectsBadGasLimits() public {
        vm.expectRevert(abi.encodeWithSelector(IOracleCoordinator.InvalidCallbackGasLimit.selector, 0, 2_000_000));
        consumer.askWithGas(URL, PATH, 0);

        vm.expectRevert(
            abi.encodeWithSelector(IOracleCoordinator.InvalidCallbackGasLimit.selector, 2_000_001, 2_000_000)
        );
        consumer.askWithGas(URL, PATH, 2_000_001);
    }

    function testFuzz_request_acceptsAnyBoundedInput(string calldata url, string calldata path, uint32 gasLimit)
        public
    {
        vm.assume(bytes(url).length > 0 && bytes(url).length <= 2048);
        vm.assume(bytes(path).length <= 256);
        gasLimit = uint32(bound(gasLimit, 1, 2_000_000));

        bytes32 id = consumer.askWithGas(url, path, gasLimit);
        assertTrue(coordinator.isPending(id));
    }

    // ------------------------------------------------------------------ fulfill

    function test_fulfill_deliversValue() public {
        bytes32 id = consumer.ask(URL, PATH);

        vm.expectEmit(address(coordinator));
        emit IOracleCoordinator.Fulfilled(id, reporter, true, true);
        vm.prank(reporter);
        coordinator.fulfill(id, true, "3141.59");

        assertEq(consumer.lastId(), id);
        assertTrue(consumer.lastSuccess());
        assertEq(consumer.lastResult(), "3141.59");
        assertFalse(coordinator.isPending(id));
    }

    function test_fulfill_deliversFailure() public {
        bytes32 id = consumer.ask(URL, PATH);
        vm.prank(reporter);
        coordinator.fulfill(id, false, "HTTP 404");

        assertFalse(consumer.lastSuccess());
        assertEq(consumer.lastResult(), "HTTP 404");
    }

    function test_fulfill_onlyReporter() public {
        bytes32 id = consumer.ask(URL, PATH);
        vm.expectRevert(abi.encodeWithSelector(IOracleCoordinator.NotReporter.selector, stranger));
        vm.prank(stranger);
        coordinator.fulfill(id, true, "1");
    }

    function test_fulfill_unknownRequest() public {
        vm.expectRevert(abi.encodeWithSelector(IOracleCoordinator.UnknownRequest.selector, bytes32("nope")));
        vm.prank(reporter);
        coordinator.fulfill(bytes32("nope"), true, "1");
    }

    function test_fulfill_cannotAnswerTwice() public {
        bytes32 id = consumer.ask(URL, PATH);
        vm.startPrank(reporter);
        coordinator.fulfill(id, true, "1");
        vm.expectRevert(abi.encodeWithSelector(IOracleCoordinator.UnknownRequest.selector, id));
        coordinator.fulfill(id, true, "2");
        vm.stopPrank();
        assertEq(consumer.calls(), 1);
    }

    function test_fulfill_revertingConsumerDoesNotBlock() public {
        RevertingConsumer bad = new RevertingConsumer(coordinator);
        bytes32 id = bad.ask();

        vm.expectEmit(address(coordinator));
        emit IOracleCoordinator.Fulfilled(id, reporter, true, false);
        vm.prank(reporter);
        coordinator.fulfill(id, true, "1");
        assertFalse(coordinator.isPending(id));
    }

    function test_fulfill_returnBombCostsLittle() public {
        ReturnBombConsumer bomb = new ReturnBombConsumer(coordinator);
        bytes32 id = bomb.ask();

        vm.prank(reporter);
        uint256 before = gasleft();
        coordinator.fulfill{gas: 1_500_000}(id, true, "1");
        uint256 used = before - gasleft();
        // Copying 500 kB of return data would cost far more than the consumer's own 1M limit.
        assertLt(used, 1_100_000);
    }

    function test_fulfill_consumerGetsItsFullGas() public {
        GasMeterConsumer meter = new GasMeterConsumer(coordinator);
        bytes32 id = meter.ask(500_000);

        vm.prank(reporter);
        coordinator.fulfill{gas: 700_000}(id, true, "1");
        // The callback starts with the whole limit minus the dispatch and calldata cost.
        assertGt(meter.gasReceived(), 490_000);
    }

    function test_fulfill_rejectsTooLittleGas() public {
        GasMeterConsumer meter = new GasMeterConsumer(coordinator);
        bytes32 id = meter.ask(500_000);

        vm.prank(reporter);
        vm.expectPartialRevert(IOracleCoordinator.InsufficientGasForCallback.selector);
        coordinator.fulfill{gas: 400_000}(id, true, "1");
        assertTrue(coordinator.isPending(id), "request stays pending for a retry");
    }

    function test_fulfill_toEOAConsumerIsHarmless() public {
        vm.prank(stranger); // an EOA can file a request, but nothing can be called back
        bytes32 id = coordinator.request(URL, PATH, 100_000);

        vm.expectEmit(address(coordinator));
        emit IOracleCoordinator.Fulfilled(id, reporter, true, false);
        vm.prank(reporter);
        coordinator.fulfill(id, true, "1");
    }

    function testFuzz_fulfill_deliversAnyResult(string calldata result, bool success) public {
        vm.assume(bytes(result).length <= 1024);
        bytes32 id = consumer.askWithGas(URL, PATH, 2_000_000);
        vm.prank(reporter);
        coordinator.fulfill(id, success, result);
        assertEq(consumer.lastResult(), result);
        assertEq(consumer.lastSuccess(), success);
    }

    // ------------------------------------------------------------------ consumer

    function test_consumer_rejectsCallbackFromOthers() public {
        vm.expectRevert(abi.encodeWithSelector(OracleConsumer.OnlyCoordinator.selector, stranger));
        vm.prank(stranger);
        consumer.oracleCallback(bytes32(0), true, "forged");
    }

    function test_example_priceConsumer() public {
        PriceConsumer price = new PriceConsumer(coordinator);
        bytes32 first = price.requestPrice();
        bytes32 second = price.requestPrice();

        vm.startPrank(reporter);
        coordinator.fulfill(second, true, "3500.12");
        coordinator.fulfill(first, true, "3000.00"); // stale answer is ignored
        vm.stopPrank();
        assertEq(price.latestPrice(), "3500.12");
    }

    // ------------------------------------------------------------------ administration

    function test_setReporter_onlyOwner() public {
        vm.expectRevert(abi.encodeWithSelector(IOracleCoordinator.NotOwner.selector, stranger));
        vm.prank(stranger);
        coordinator.setReporter(stranger, true);

        vm.expectEmit(address(coordinator));
        emit IOracleCoordinator.ReporterUpdated(stranger, true);
        vm.prank(owner);
        coordinator.setReporter(stranger, true);
        assertTrue(coordinator.isReporter(stranger));

        vm.prank(owner);
        coordinator.setReporter(stranger, false);
        assertFalse(coordinator.isReporter(stranger));
    }

    function test_setReporter_rejectsZero() public {
        vm.expectRevert(IOracleCoordinator.ZeroAddress.selector);
        vm.prank(owner);
        coordinator.setReporter(address(0), true);
    }

    function test_removedReporterCannotFulfill() public {
        bytes32 id = consumer.ask(URL, PATH);
        vm.prank(owner);
        coordinator.setReporter(reporter, false);
        vm.expectRevert(abi.encodeWithSelector(IOracleCoordinator.NotReporter.selector, reporter));
        vm.prank(reporter);
        coordinator.fulfill(id, true, "1");
    }

    function test_ownership_twoStep() public {
        address next = makeAddr("next");
        vm.prank(owner);
        coordinator.transferOwnership(next);
        assertEq(coordinator.owner(), owner, "unchanged until accepted");

        vm.expectRevert(abi.encodeWithSelector(IOracleCoordinator.NotPendingOwner.selector, stranger));
        vm.prank(stranger);
        coordinator.acceptOwnership();

        vm.prank(next);
        coordinator.acceptOwnership();
        assertEq(coordinator.owner(), next);
        assertEq(coordinator.pendingOwner(), address(0));
    }
}
