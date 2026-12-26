// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class TransformEngineSandboxTests: XCTestCase {
    private func script(_ source: String) -> Transform {
        .userScript(UserScript(name: "test", source: source, enabled: true))
    }

    func testReleaseCannotEvaluateScripts() async {
        let engine = TransformEngine()
        await XCTAssertThrowsErrorAsync(
            try await engine.apply(script("function transform(i){ return i }"), to: "fixture")
        ) { error in
            guard case .unavailable = error as? TransformEngine.EngineError else {
                return XCTFail("User scripts must be unavailable in Release")
            }
        }
    }

    func testLegacyProgramsNeverExecuteEvenInDebug() async {
        let engine = TransformEngine()
        for body in ["return i.toUpperCase()", "while(true){}", "return fetch(i)", "return require(i)",
                     "return process", "return 1", "throw new Error(i)"] {
            await XCTAssertThrowsErrorAsync(
                try await engine.apply(script("function transform(i){ \(body) }"), to: "fixture")
            ) { error in
                guard case .unavailable = error as? TransformEngine.EngineError else {
                    return XCTFail("Legacy scripts must be rejected before evaluation")
                }
            }
        }
    }
}

/// async-throwing counterparts of `XCTAssertThrowsError`: XCTest's built-in is sync-only, so
/// these await the autoclosure and fail if it does NOT throw. The `errorHandler` runs on the
/// caught error for the cases that assert a specific EngineError.
func XCTAssertThrowsErrorAsync<T>(
    _ expression: @autoclosure () async throws -> T,
    _ message: String = "",
    file: StaticString = #filePath,
    line: UInt = #line,
    _ errorHandler: (Error) -> Void = { _ in }
) async {
    do {
        _ = try await expression()
        XCTFail(message.isEmpty ? "expected an error to be thrown" : message, file: file, line: line)
    } catch {
        errorHandler(error)
    }
}
