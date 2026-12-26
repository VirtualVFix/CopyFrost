// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

@MainActor
func reachedTestGate(
    _ condition: @MainActor () -> Bool, file: StaticString = #filePath, line: UInt = #line
) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(5)
    while !condition() {
        guard ContinuousClock.now < deadline, !Task.isCancelled else {
            XCTFail("The expected operation did not reach its suspension point", file: file, line: line)
            return false
        }
        await Task.yield()
    }
    return true
}
