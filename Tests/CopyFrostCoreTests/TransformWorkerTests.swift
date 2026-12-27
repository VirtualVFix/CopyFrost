// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import os
@testable import CopyFrostCore
@testable import CopyFrostTransformRuntime

/// The shipping host has neither a link to this module nor a local runner.
struct TestRecipeRunner: RecipeExecuting {
    func execute(_ request: RecipeRequest) async throws -> RecipeReply {
        RecipeWorker.evaluate(mode: request.mode, source: request.source, input: request.input)
    }
}

private final class TestChannel: RecipeChannel {
    typealias Callback = @Sendable (RecipeReply) -> Void
    private struct State: Sendable {
        var callback: Callback?
        var sends = 0
        var closes = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let immediate: RecipeReply?
    private let onSend: @Sendable () -> Void
    var sends: Int { state.withLock { $0.sends } }
    var closes: Int { state.withLock { $0.closes } }

    init(reply: RecipeReply? = nil, onSend: @escaping @Sendable () -> Void = {}) {
        immediate = reply
        self.onSend = onSend
    }

    func send(_ request: RecipeRequest, completion: @escaping Callback) {
        state.withLock {
            $0.sends += 1
            $0.callback = completion
        }
        onSend()
        if let immediate { completion(immediate) }
    }

    func deliver(_ reply: RecipeReply) {
        let callback = state.withLock { $0.callback }
        callback?(reply)
    }

    func close() { state.withLock { $0.closes += 1 } }
}

final class TransformWorkerTests: XCTestCase {
    private func savedRecipe() async throws -> Transform {
        var config = TransformConfig()
        var draft = TransformDraft()
        draft.name = "Example"
        let tested = try await TransformEngine(runner: TestRecipeRunner()).test(draft)
        try config.save(tested)
        return .recipe(try XCTUnwrap(config.recipes.first))
    }

    func testUnavailableWorkerAdviceDistinguishesBuildPackageAndConnectionIssues() {
        let diagnostic = TransformFailure.serviceGuidance
        XCTAssertTrue(diagnostic(false, false, false).contains("signed CopyFrost.app"))
        XCTAssertTrue(diagnostic(true, false, true).contains("missing its transform helper"))
        XCTAssertTrue(diagnostic(true, true, false).contains("Apple Developer team"))
        XCTAssertTrue(diagnostic(true, true, true).contains("same team"))
        XCTAssertTrue(TransformFailure.workerUnavailable.presentationMessage.contains("signed CopyFrost.app"))
        XCTAssertEqual(TransformFailure.workerTimeout.presentationMessage, "The transform service timed out.")
        XCTAssertEqual(TransformFailure("Invalid step.", line: 2).presentationMessage, "Line 2 · Invalid step.")
    }

    func testPackageHostCannotSilentlyEvaluateLocally() async throws {
        let engine = TransformEngine()
        let choice = try await savedRecipe()
        await XCTAssertThrowsErrorAsync(try await engine.test(TransformDraft())) { error in
            XCTAssertEqual(error as? TransformFailure, .workerUnavailable)
        }
        await XCTAssertThrowsErrorAsync(try await engine.apply(choice, to: "sample")) { error in
            XCTAssertEqual(error as? TransformFailure, .workerUnavailable)
        }
        let builtin = try await engine.apply(.builtin(.trimWhitespace), to: "  sample  ")
        XCTAssertEqual(builtin, "sample")
    }

    func testClientRejectsBadSizesAndConcealedBeforeDispatch() async throws {
        let channel = TestChannel(reply: .unavailable)
        let engine = TransformEngine(runner: TransformWorkerClient(timeout: .seconds(1)) { channel })
        var draft = TransformDraft()
        draft.source = String(repeating: "é", count: 2_049)
        await XCTAssertThrowsErrorAsync(try await engine.test(draft))
        draft.source = "trim()"
        draft.sample = String(repeating: "é", count: 32_769)
        await XCTAssertThrowsErrorAsync(try await engine.test(draft))
        let choice = try await savedRecipe()
        let hidden = PasteRequest(formats: [], plainText: "sample", concealed: true, sourceBundleID: nil)
        await XCTAssertThrowsErrorAsync(try await engine.preparePaste(hidden, transform: choice))
        let absent = PasteRequest(formats: [], plainText: nil, concealed: false, sourceBundleID: nil)
        await XCTAssertThrowsErrorAsync(try await engine.preparePaste(absent, transform: choice))
        XCTAssertEqual(channel.sends, 0)
    }

    /// Reads the messages from the source, so a new one can't be forgotten in the list.
    func testEveryMessageOfTheRecipeRuntimeReachesTheApp() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources", isDirectory: true)
        let runtime = root.appendingPathComponent("CopyFrostTransformService/Runtime", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: runtime, includingPropertiesForKeys: nil)
            + [root.appendingPathComponent("CopyFrostCore/Transform/TransformColor.swift")]
        var reasons: Set<String> = ["Text exceeds 64 KiB.", "The result is empty."]
        for file in files where file.pathExtension == "swift" {
            for match in try String(contentsOf: file, encoding: .utf8).matches(of: /(?:TransformFailure|issue)\("([^"]+)"/) {
                reasons.insert(String(match.1))
            }
        }
        XCTAssertNotNil(reasons.remove(#"Use at most \(limit) instructions."#))
        reasons.formUnion(["Use at most 16 instructions.", "Use at most 100 instructions."])
        XCTAssertGreaterThan(reasons.count, 40)
        for reason in reasons {
            let failure = TransformFailure(reason, line: 2)
            XCTAssertThrowsError(try RecipeReply.failure(failure).validatedOutput()) { error in
                XCTAssertEqual(error as? TransformFailure, failure)
            }
        }
    }

    func testAnEmptyAdditionSaysWhatIsMissing() async throws {
        let engine = TransformEngine(runner: TestRecipeRunner())
        for step in ["prefix", "suffix"] {
            var draft = TransformDraft()
            draft.source = "\(step)(\"\")"
            draft.sample = "sample"
            await XCTAssertThrowsErrorAsync(try await engine.test(draft)) { error in
                XCTAssertEqual((error as? TransformFailure)?.reason, "Enter the text to add.")
            }
        }
    }

    func testServiceRejectsCapabilitiesBeyondSandboxAndSigningIdentity() {
        let sandbox = "com.apple.security.app-sandbox"
        XCTAssertTrue(TransformPeer.permitsServiceEntitlements([sandbox]))
        XCTAssertTrue(TransformPeer.permitsServiceEntitlements([sandbox, "com.apple.developer.team-identifier"]))
        XCTAssertFalse(TransformPeer.permitsServiceEntitlements([]))
        for key in ["keychain-access-groups", "com.apple.security.inherit", "com.apple.security.network.client",
                    "com.apple.security.network.server", "com.apple.security.application-groups",
                    "com.apple.security.files.user-selected.read-only", "com.apple.security.get-task-allow"] {
            XCTAssertFalse(TransformPeer.permitsServiceEntitlements([sandbox, key]))
        }
    }

    func testWorkerProcessBudgetRejectsMissingUsageDeadlineAndExcessMemory() {
        let start = DispatchTime(uptimeNanoseconds: 1)
        let deadline = start + RecipeProcessLimits.deadline
        let limit = RecipeProcessLimits.maxResidentBytes
        XCTAssertTrue(RecipeProcessLimits.permits(now: start, deadline: deadline, residentBytes: limit))
        XCTAssertFalse(RecipeProcessLimits.permits(now: start, deadline: deadline, residentBytes: 0))
        XCTAssertFalse(RecipeProcessLimits.permits(now: start, deadline: deadline, residentBytes: limit + 1))
        XCTAssertFalse(RecipeProcessLimits.permits(now: deadline, deadline: deadline, residentBytes: 1))
    }

    func testWorkerValidatesWireValuesAndUTF8Boundaries() throws {
        let source = Data("trim()".utf8)
        let input = Data(" example ".utf8)
        let control = RecipeWorker.evaluate(mode: 1, source: source, input: input)
        XCTAssertEqual(try control.validatedOutput(), "example")
        let code = Data("def transform(text):\n    return text".utf8)
        let exact = Data(repeating: 65, count: 65_536)
        let allowed = RecipeWorker.evaluate(mode: 2, source: code, input: exact)
        XCTAssertEqual(try allowed.validatedOutput().utf8.count, 65_536)
        let padded = source + Data(repeating: 32, count: 4096 - source.count)
        XCTAssertEqual(RecipeWorker.evaluate(mode: 1, source: padded, input: input).code, 0)
        for (mode, program, sample) in [
            (0, source, input), (3, source, input), (1, Data(), input),
            (1, Data([0xff]), input), (1, source, Data([0xff])),
            (1, padded + Data([32]), input), (2, code, exact + Data([65])),
            (1, source, Data([32]))
        ] {
            let response = RecipeWorker.evaluate(mode: mode, source: program, input: sample)
            XCTAssertNotEqual(response.code, 0)
            XCTAssertTrue(response.output.isEmpty)
            XCTAssertThrowsError(try response.validatedOutput())
        }
    }

    func testWorkerRejectsExpansionAndClosesDiagnosticChannel() {
        let source = Data(#"replaceAll("x", "xxxx")"#.utf8)
        let oversized = RecipeWorker.evaluate(mode: 1, source: source, input: Data(repeating: 120, count: 17_000))
        XCTAssertNotEqual(oversized.code, 0)
        XCTAssertTrue(oversized.output.isEmpty)
        let marker = "SyntheticPrivateValue"
        let failed = RecipeWorker.evaluate(mode: 1, source: Data("trim()\n\(marker)()".utf8), input: Data(marker.utf8))
        XCTAssertEqual(failed.line, 2)
        XCTAssertTrue(failed.output.isEmpty)
        XCTAssertThrowsError(try failed.validatedOutput()) { error in
            XCTAssertFalse(error.localizedDescription.contains(marker))
        }
        let unknown = RecipeReply.failure(TransformFailure(marker))
        XCTAssertThrowsError(try unknown.validatedOutput()) { error in
            XCTAssertFalse(error.localizedDescription.contains(marker))
        }
    }

    func testHostRejectsCorruptOversizedAndInconsistentReplies() async {
        let invalid = [
            RecipeReply(code: 0), RecipeReply(code: 0, output: Data([0xff])),
            RecipeReply(code: 0, output: Data(repeating: 120, count: 65_537)),
            RecipeReply(code: 0, line: 1, output: Data([65])), RecipeReply(code: -1),
            RecipeReply(code: Int.max), RecipeReply(code: 1, line: -1),
            RecipeReply(code: 1, line: 4097), RecipeReply(code: 1, output: Data([65]))
        ]
        for reply in invalid {
            let channel = TestChannel(reply: reply)
            let engine = TransformEngine(runner: TransformWorkerClient(timeout: .seconds(1)) { channel })
            await XCTAssertThrowsErrorAsync(try await engine.test(TransformDraft())) { error in
                XCTAssertEqual(error as? TransformFailure, .workerUnavailable)
            }
            XCTAssertEqual(channel.closes, 1)
        }
    }

    func testInterruptionRejectsDeliveryAndFreshRequestCanRecover() async throws {
        let interrupted = TestChannel(reply: .unavailable)
        let success = TestChannel(reply: RecipeReply(code: 0, output: Data("WORKER".utf8)))
        let first = OSAllocatedUnfairLock(initialState: true)
        let runner = TransformWorkerClient(timeout: .seconds(1)) {
            first.withLock { isFirst in
                defer { isFirst = false }
                return isFirst ? interrupted : success
            }
        }
        let engine = TransformEngine(runner: runner)
        let choice = try await savedRecipe()
        let request = PasteRequest(formats: [], plainText: "sample", concealed: false, sourceBundleID: "example.app")
        await XCTAssertThrowsErrorAsync(try await engine.preparePaste(request, transform: choice))
        XCTAssertEqual(interrupted.closes, 1)
        XCTAssertEqual(success.sends, 0)
        interrupted.deliver(RecipeReply(code: 0, output: Data("late".utf8)))
        let delivered = try await engine.preparePaste(request, transform: choice)
        XCTAssertEqual(delivered.plainText, "WORKER")
        XCTAssertEqual(delivered.sourceBundleID, request.sourceBundleID)
        XCTAssertEqual(success.closes, 1)
        XCTAssertEqual(interrupted.closes, 1)
    }

    func testTimeoutClosesOnceAndIgnoresLateCallbacks() async {
        let channel = TestChannel()
        let engine = TransformEngine(runner: TransformWorkerClient(timeout: .milliseconds(20)) { channel })
        await XCTAssertThrowsErrorAsync(try await engine.test(TransformDraft())) { error in
            XCTAssertEqual(error as? TransformFailure, .workerTimeout)
        }
        channel.deliver(RecipeReply(code: 0, output: Data([65])))
        channel.deliver(.unavailable)
        XCTAssertEqual(channel.sends, 1)
        XCTAssertEqual(channel.closes, 1)
    }

    func testCancellationInFlightClosesOnceAndRejectsLateSuccess() async {
        let sent = AsyncStream<Void>.makeStream()
        let signal = sent.continuation
        let channel = TestChannel { _ = signal.yield(()) }
        let engine = TransformEngine(runner: TransformWorkerClient(timeout: .seconds(2)) { channel })
        let task = Task {
            defer { signal.finish() }
            return try await engine.test(TransformDraft())
        }
        var events = sent.stream.makeAsyncIterator()
        _ = await events.next()
        task.cancel()
        await XCTAssertThrowsErrorAsync(try await task.value) { error in
            XCTAssertTrue(error is CancellationError)
        }
        channel.deliver(RecipeReply(code: 0, output: Data([65])))
        XCTAssertEqual(channel.closes, 1)
    }
}
