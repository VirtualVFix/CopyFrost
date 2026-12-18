// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if DEBUG && canImport(JavaScriptCore)
import JavaScriptCore
// Re-exports JSContextGroupSetExecutionTimeLimit (the watchdog), which the public
// JavaScriptCore SDK headers omit. See Sources/CJSCPrivate/include/CJSCPrivate.h.
import CJSCPrivate
#endif

/// Runs one transform over one plain-text string, off the main actor. Built-ins are pure Swift
/// and never construct a JSContext; a user script runs in a hard-sandboxed fresh context whose
/// execution-time-limit watchdog aborts a runaway. The engine NEVER transforms a concealed
/// payload (the central security invariant, see transformedPaste); it persists nothing and logs
/// no content.
public actor TransformEngine {
    public enum EngineError: Error { case notAString, aborted, unavailable, scriptThrew(String) }

    /// Wall-clock budget for a user script before the watchdog aborts it. ~200 ms is generous
    /// for a string reshape and short enough that a runaway is interrupted promptly.
    public static let scriptTimeLimit: TimeInterval = 0.2

    public init() {}

    /// Legacy callers keep their original request on failure. Live delivery uses the throwing API.
    public func transformedPaste(_ request: PasteRequest, transform: Transform) async -> PasteRequest {
        (try? await preparePaste(request, transform: transform)) ?? request
    }

    public func preparePaste(_ request: PasteRequest, transform: Transform) async throws -> PasteRequest {
        guard !request.concealed, let plain = request.plainText else { throw EngineError.unavailable }
        try Task.checkCancellation()
        let output = try await apply(transform, to: plain)
        try Task.checkCancellation()
        guard !output.isEmpty else { throw EngineError.aborted }
        return PasteRequest(
            formats: [PasteRequest.Format(uti: PasteboardUTI.utf8PlainText, data: Data(output.utf8))],
            plainText: output,
            concealed: false,
            sourceBundleID: request.sourceBundleID
        )
    }

    /// Apply one transform to one string. Built-in -> the pure function (no JSContext). User
    /// script -> the sandboxed context below. Throws EngineError on a JS abort/throw/non-string.
    public func apply(_ transform: Transform, to input: String) async throws -> String {
        switch transform {
        case .builtin(let builtin):
            return try builtin.apply(input)
        case .userScript(let script):
            return try runSandboxed(source: script.source, input: input)
        }
    }

    // MARK: - The JS sandbox

    /// Run `source` (which must define `function transform(input) { ... }`) over `input` in a
    /// FRESH JSContext with NO host objects added. The defense against require/fetch/process/fs/
    /// network is that a bare JavaScriptCore context HAS none of those globals and we add none;
    /// only `input` (a string) goes in and only a string comes out. The watchdog
    /// (JSContextGroupSetExecutionTimeLimit) aborts a runaway after scriptTimeLimit.
    private func runSandboxed(source: String, input: String) throws -> String {
        #if DEBUG && canImport(JavaScriptCore)
        // Build the context from a fresh group via the C-API so the time-limit watchdog applies;
        // the plain JSContext() initializer gives no group handle to arm.
        let group = JSContextGroupCreate()
        defer { JSContextGroupRelease(group) }
        guard let globalRef = JSGlobalContextCreateInGroup(group, nil) else { throw EngineError.aborted }
        defer { JSGlobalContextRelease(globalRef) }

        // The watchdog: return true from the callback to terminate a script that has run past the
        // limit. No host state is captured; the callback is a stateless "yes, abort".
        JSContextGroupSetExecutionTimeLimit(group, Self.scriptTimeLimit, { _, _ in true }, nil)

        guard let context = JSContext(jsGlobalContextRef: globalRef) else { throw EngineError.aborted }
        // Surface a JS exception as a Swift throw rather than a silent nil; capture only the
        // message (a string), never any host object.
        var thrown: String?
        context.exceptionHandler = { _, exception in thrown = exception?.toString() }

        context.evaluateScript(source)
        if let thrown { throw EngineError.scriptThrew(thrown) }

        guard let fn = context.objectForKeyedSubscript("transform"),
              !fn.isUndefined else { throw EngineError.scriptThrew("no transform(input) function") }
        let result = fn.call(withArguments: [input])
        // A watchdog abort surfaces as an exception too; check the handler first.
        if let thrown { throw EngineError.scriptThrew(thrown) }
        guard let result, result.isString, let string = result.toString() else {
            throw EngineError.notAString
        }
        return string
        #else
        throw EngineError.unavailable
        #endif
    }
}
