// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import os

extension TransformFailure {
    /// Keep diagnostic detail on the host. Protocol codes, payloads and trust
    /// requirements are unchanged, and no sample text is included in the advice.
    public var presentationMessage: String {
        guard self == .workerUnavailable else { return errorDescription ?? reason }
        let app = Bundle.main
        let isApp = app.bundleIdentifier == TransformPeer.applicationID && app.bundleURL.pathExtension == "app"
        let service = app.bundleURL.appendingPathComponent(
            "Contents/XPCServices/CopyFrostTransformService.xpc/Contents/MacOS/CopyFrostTransformService"
        )
        return Self.serviceGuidance(isApp: isApp, embedded: FileManager.default.isExecutableFile(atPath: service.path),
                                    trustedHost: TransformPeer.requirement != nil)
    }

    static func serviceGuidance(isApp: Bool, embedded: Bool, trustedHost: Bool) -> String {
        guard isApp else {
            return String(localized: "The isolated transform service is unavailable in this build. Open the full, signed CopyFrost.app to use custom transforms.")
        }
        guard embedded else {
            return String(localized: "This copy of CopyFrost is missing its transform helper. Reinstall the complete signed CopyFrost.app.")
        }
        guard trustedHost else {
            return String(localized: "This build can’t verify the transform helper. Use a sandboxed CopyFrost.app signed with an Apple Developer team.")
        }
        return String(localized: "The transform helper didn’t respond. Try again. If it keeps failing, reopen CopyFrost and check that the app and helper are signed by the same team.")
    }
}

protocol RecipeExecuting: Sendable {
    func execute(_ request: RecipeRequest) async throws -> RecipeReply
}

protocol RecipeChannel: Sendable {
    func send(_ request: RecipeRequest, completion: @escaping @Sendable (RecipeReply) -> Void)
    func close()
}

struct TransformWorkerClient: RecipeExecuting {
    private let timeout: DispatchTimeInterval
    private let channel: @Sendable () throws -> any RecipeChannel

    init() {
        timeout = .seconds(2) // Includes cold service launch and peer validation.
        channel = { try XPCRecipeChannel() }
    }

    init(timeout: DispatchTimeInterval, channel: @escaping @Sendable () throws -> any RecipeChannel) {
        self.timeout = timeout
        self.channel = channel
    }

    func execute(_ request: RecipeRequest) async throws -> RecipeReply {
        try Task.checkCancellation()
        let call = RecipeCall(channel: try channel(), timeout: timeout)
        let reply = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                call.start(request, continuation: continuation)
            }
        } onCancel: {
            call.finish(.failure(CancellationError()))
        }
        try Task.checkCancellation()
        return reply
    }
}

/// Cancellation may arrive before the continuation is installed. Every terminal path closes once.
private final class RecipeCall: Sendable {
    private typealias Reply = CheckedContinuation<RecipeReply, Error>
    private enum State: Sendable {
        case idle, waiting(Reply), closed
    }

    private let state = OSAllocatedUnfairLock(initialState: State.idle)
    private let channel: any RecipeChannel
    private let deadline: DispatchTime

    init(channel: any RecipeChannel, timeout: DispatchTimeInterval) {
        self.channel = channel
        deadline = .now() + timeout
    }

    func start(_ request: RecipeRequest, continuation: CheckedContinuation<RecipeReply, Error>) {
        let started = state.withLock { state in
            guard case .idle = state else { return false }
            state = .waiting(continuation)
            return true
        }
        guard started else { continuation.resume(throwing: CancellationError()); return }
        guard !Task.isCancelled else { finish(.failure(CancellationError())); return }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: deadline) { [self] in
            finish(.failure(TransformFailure.workerTimeout))
        }
        channel.send(request) { [weak self] response in
            guard let self else { return }
            if DispatchTime.now() >= deadline { finish(.failure(TransformFailure.workerTimeout)) }
            else { finish(.success(response)) }
        }
    }

    func finish(_ result: Result<RecipeReply, Error>) {
        let previous = state.withLock { state in
            let previous = state
            state = .closed
            return previous
        }
        switch previous {
        case .closed: return
        case .idle: channel.close()
        case .waiting(let continuation):
            channel.close()
            continuation.resume(with: result)
        }
    }
}

/// One private connection per invocation. A failed or interrupted message is never retried.
private final class XPCRecipeChannel: RecipeChannel {
    private let requirement: String
    // NSXPCConnection is shared only for the one send and concurrent invalidation.
    private let state = OSAllocatedUnfairLock(uncheckedState: ChannelState())

    private struct ChannelState {
        var connection: NSXPCConnection?
        var pending: RecipeRequest?
        var closed = false
    }

    init() throws {
        guard let requirement = TransformPeer.requirement else { throw TransformFailure.workerUnavailable }
        self.requirement = requirement
    }

    func send(_ request: RecipeRequest, completion: @escaping @Sendable (RecipeReply) -> Void) {
        let connection = NSXPCConnection(serviceName: TransformPeer.serviceID)
        connection.setCodeSigningRequirement(requirement)
        connection.remoteObjectInterface = NSXPCInterface(with: TransformWorkerProtocol.self)
        connection.invalidationHandler = { completion(.unavailable) }
        connection.interruptionHandler = { completion(.unavailable) }
        connection.resume()
        let open = state.withLockUnchecked { state in
            guard !state.closed else { return false }
            state.connection = connection
            state.pending = request
            return true
        }
        guard open else { connection.invalidate(); return }
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in completion(.unavailable) }
        guard let service = proxy as? TransformWorkerProtocol else { completion(.unavailable); return }
        // Authenticate a content-free reply before sending even the source or sample.
        service.ready { [weak self] version in
            guard version == 1 else { completion(.unavailable); return }
            self?.submit(completion: completion)
        }
    }

    private func submit(completion: @escaping @Sendable (RecipeReply) -> Void) {
        let pending = state.withLockUnchecked { state in
            defer { state.pending = nil }
            return (state.connection, state.pending)
        }
        guard let connection = pending.0, let request = pending.1 else { return }
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in completion(.unavailable) }
        guard let service = proxy as? TransformWorkerProtocol else { completion(.unavailable); return }
        service.evaluate(request.mode, source: request.source, input: request.input) { code, line, data in
            completion(RecipeReply(code: code, line: line, output: data))
        }
    }

    func close() {
        state.withLockUnchecked { state in
            state.closed = true
            state.pending = nil
            let connection = state.connection
            state.connection = nil
            return connection
        }?.invalidate()
    }
}
