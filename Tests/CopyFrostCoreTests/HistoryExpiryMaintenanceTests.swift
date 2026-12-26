// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

@MainActor
final class HistoryExpiryMaintenanceTests: XCTestCase {
    private enum Unavailable: Error { case store }

    func testFailedLookupAndPurgeBothRetryWithoutNewInput() async {
        var lookups = 0
        var purges = 0
        var delays: [TimeInterval] = []
        var failures: [HistoryExpiryMaintenance.Failure] = []
        await HistoryExpiryMaintenance.run(
            purgeNow: false,
            nextExpiry: {
                lookups += 1
                if lookups == 1 { throw Unavailable.store }
                return nil
            },
            purge: {
                purges += 1
                if purges == 1 { throw Unavailable.store }
            },
            onFailure: { failures.append($0) },
            sleep: { delays.append($0) }
        )
        XCTAssertEqual(purges, 2)
        XCTAssertEqual(lookups, 2)
        XCTAssertEqual(failures, [.lookup, .purge])
        XCTAssertEqual(delays, [30, 30])
    }

    func testCancelledWaitCannotPurge() async {
        var purges = 0
        await HistoryExpiryMaintenance.run(
            purgeNow: false,
            nextExpiry: { .distantFuture },
            purge: { purges += 1 },
            onFailure: { _ in XCTFail("Cancellation is not a storage error") },
            sleep: { delay in
                XCTAssertEqual(delay, 86_400)
                throw CancellationError()
            }
        )
        XCTAssertEqual(purges, 0)
    }
}
