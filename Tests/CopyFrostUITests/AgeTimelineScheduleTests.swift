// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
import SwiftUI
@testable import CopyFrostCore
@testable import CopyFrostUI

final class AgeTimelineScheduleTests: XCTestCase {
    private let captured = Date(timeIntervalSince1970: 1_000_000)

    private func offsets(from start: Date, count: Int) -> [TimeInterval] {
        let schedule = AgeTimelineSchedule(capturedAt: captured)
        return schedule.entries(from: start, mode: .normal)
            .prefix(count)
            .map { $0.timeIntervalSince(captured) }
    }

    func testFreshClipWakesOnCoarseningBoundaries() {
        XCTAssertEqual(offsets(from: captured, count: 5), [0, 1, 2, 3, 4])
        XCTAssertEqual(offsets(from: captured.addingTimeInterval(58), count: 5), [58, 59, 60, 120, 180])
    }

    func testWakesAtNextWholeHourThenDay() {
        // Start 90 minutes in: next wake is the 120-minute mark, then each hour up to a day.
        let start = captured.addingTimeInterval(90 * 60)
        XCTAssertEqual(offsets(from: start, count: 3), [90 * 60.0, 120 * 60.0, 180 * 60.0])
    }

    func testAgeContinuesInWholeDaysBeyondNinetyNineDays() {
        let start = captured.addingTimeInterval(100 * 86_400)
        XCTAssertEqual(offsets(from: start, count: 2), [8_640_000, 8_726_400])
    }

    func testCountdownCrossesMinuteBoundaryAndStopsAtExpiry() {
        let start = captured.addingTimeInterval(-60)
        let entries = Array(AgeTimelineSchedule(capturedAt: captured, countdown: true)
            .entries(from: start, mode: .normal).prefix(65))
        XCTAssertEqual(entries.first, start)
        XCTAssertEqual(entries.last, captured)
        XCTAssertEqual(entries.count, 62)
        guard entries.count > 1 else { return }
        XCTAssertEqual(ClipTimeLabel.remaining(captured.timeIntervalSince(entries[1])).text, "left 59 sec")
    }
}
#endif
