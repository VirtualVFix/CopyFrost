// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if !COPYNEST_TRANSFORM_SERVICE || SWIFT_PACKAGE
#error("Build this entry point only in the isolated CopyNestTransformService target.")
#endif

import Darwin
import Foundation
import os

/// Independent of the interpreter's cooperative checks. A stalled or over-budget service
/// cannot be reused. The next explicit request obtains a fresh service from launchd.
private enum ProcessBudget {
    private static let monitor = DispatchQueue(label: "ai.copynest.recipe.watchdog", qos: .userInteractive)

    private static func enforce(_ deadline: DispatchTime) {
        var usage = rusage()
        // Darwin reports ru_maxrss in bytes. This includes the worker and its loaded frameworks.
        guard getrusage(RUSAGE_SELF, &usage) == 0,
              RecipeProcessLimits.permits(now: .now(), deadline: deadline, residentBytes: usage.ru_maxrss)
        else { _exit(70) }
    }

    static func run(_ operation: () -> RecipeReply) -> RecipeReply {
        let deadline = DispatchTime.now() + RecipeProcessLimits.deadline
        let active = OSAllocatedUnfairLock(initialState: true)
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: monitor)
        timer.schedule(deadline: .now(), repeating: .milliseconds(5), leeway: .milliseconds(1))
        timer.setEventHandler {
            active.withLock { if $0 { enforce(deadline) } }
        }
        timer.activate()
        defer {
            active.withLock {
                enforce(deadline)
                $0 = false
            }
            timer.cancel()
        }
        enforce(deadline)
        return operation()
    }
}

private final class RecipeEndpoint: NSObject, TransformWorkerProtocol, Sendable {
    private enum State: Sendable {
        case idle, ready, running(Task<Void, Never>), closed
    }

    // Reject overlapping work instead of queueing sensitive inputs or multiplying memory budgets.
    private static let slot = DispatchSemaphore(value: 1)
    private let state = OSAllocatedUnfairLock(initialState: State.idle)

    func ready(withReply reply: @escaping @Sendable (Int) -> Void) {
        let accepted = state.withLock { state in
            guard case .idle = state else { return false }
            state = .ready
            return true
        }
        reply(accepted ? 1 : 0)
    }

    func evaluate(_ mode: Int, source: Data, input: Data,
                  withReply reply: @escaping @Sendable (Int, Int, Data) -> Void) {
        let accepted = state.withLock { state in
            guard case .ready = state, Self.slot.wait(timeout: .now()) == .success else { return false }
            state = .running(Task.detached(priority: .userInitiated) {
                let response = ProcessBudget.run {
                    RecipeWorker.evaluate(mode: mode, source: source, input: input)
                }
                Self.slot.signal()
                guard !Task.isCancelled else { return }
                reply(response.code, response.line, response.output)
            })
            return true
        }
        if !accepted { reply(RecipeReply.unavailable.code, 0, Data()) }
    }

    func disconnect() {
        let previous = state.withLock { state in
            let previous = state
            state = .closed
            return previous
        }
        if case .running(let task) = previous { task.cancel() }
    }
}

private final class ServiceDelegate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard let requirement = TransformPeer.requirement else { return false }
        let endpoint = RecipeEndpoint()
        connection.setCodeSigningRequirement(requirement)
        connection.exportedInterface = NSXPCInterface(with: TransformWorkerProtocol.self)
        connection.exportedObject = endpoint
        connection.interruptionHandler = { endpoint.disconnect() }
        connection.invalidationHandler = { endpoint.disconnect() }
        connection.resume()
        return true
    }
}

@main
enum CopyNestTransformService {
    static func main() {
        let listener = NSXPCListener.service()
        let delegate = ServiceDelegate()
        listener.delegate = delegate
        withExtendedLifetime(delegate) { listener.resume() }
    }
}
