// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && COPYFROST_TELEMETRY
import AVFoundation
import CopyFrostCore
import XCTest
@testable import CopyFrostUI

@MainActor
final class MediaPlaybackUsageTests: XCTestCase {
    private func row(_ type: PrimaryType, redacted: Bool = false, labels: Set<ClassifierLabel> = [],
                     proxy: Bool = false, expired: Bool = false) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil, capturedAt: Date(),
                   expiresAt: expired ? .distantPast : nil, pinned: false, redacted: redacted,
                   byteSize: 1, preview: "", labels: labels, revision: UUID(),
                   fileAvailability: proxy ? .available : nil)
    }

    private func isolatedUsage() throws -> DebugUsage {
        let suite = "CopyFrost-Playback-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return DebugUsage(defaults: defaults)
    }

    func testMediaCounterRequiresExplicitPlayAndPlayingStateOncePerIntent() throws {
        let usage = try isolatedUsage()
        usage.setEnabled(true)
        for category in [PrimaryType.video, .music] {
            let counter = try XCTUnwrap(DebugPlaybackCounter(row: row(category), usage: usage))
            counter.observe(.playing)
            counter.begin(usage)
            counter.observe(.waitingToPlayAtSpecifiedRate)
            counter.observe(.paused)
            XCTAssertEqual(usage.report(days: 1)?.features["media"], category == .video ? 0 : 1)
            counter.observe(.playing)
            counter.observe(.playing)
        }
        let report = try XCTUnwrap(usage.report(days: 1))
        XCTAssertEqual(report.features["media"], 2)
        XCTAssertEqual(report.features.values.reduce(0, +), 2)
        XCTAssertEqual(report.copies.values.reduce(0, +), 0)
    }

    func testMediaCounterRejectsSensitiveUnavailableAndNonPlaybackRows() throws {
        let usage = try isolatedUsage()
        usage.setEnabled(true)
        for excluded in [row(.credential), row(.personalInfo), row(.video, redacted: true),
                         row(.music, labels: [.email]), row(.video, labels: [.apiKey]),
                         row(.video, proxy: true), row(.music, expired: true), row(.image)] {
            XCTAssertTrue(DebugPlaybackCounter(row: excluded, usage: usage) == nil)
        }
    }

    func testMediaCounterRejectsDisabledCancelledAndRevokedAttempts() throws {
        let usage = try isolatedUsage()
        XCTAssertNil(DebugPlaybackCounter(row: row(.music), usage: usage))
        usage.setEnabled(true)
        let counter = try XCTUnwrap(DebugPlaybackCounter(row: row(.music), usage: usage))
        counter.observe(.playing)
        counter.begin(usage)
        counter.cancel()
        counter.observe(.playing)
        counter.begin(usage)
        usage.setLocked(true)
        XCTAssertNil(DebugPlaybackCounter(row: row(.music), usage: usage))
        usage.setLocked(false)
        counter.observe(.playing)
        counter.begin(usage)
        counter.observe(.playing)
        let another = try XCTUnwrap(DebugPlaybackCounter(row: row(.music), usage: usage))
        another.begin(usage)
        usage.setEnabled(false)
        usage.setEnabled(true)
        another.observe(.playing)
        another.begin(usage)
        another.observe(.playing)
        XCTAssertFalse(try XCTUnwrap(usage.report(days: 1)).hasData)
    }
}
#endif
