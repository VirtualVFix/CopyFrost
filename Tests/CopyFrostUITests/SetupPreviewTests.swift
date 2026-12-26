// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

final class SetupPreviewTests: XCTestCase {
    private func sample(_ mode: RecordingMode, mask: Bool = false, lock: Bool = false,
                        afterLock: Bool = false, recording: Bool = true) -> SetupPrivacySample {
        var settings = AppSettings.default
        settings.recordingMode = mode
        settings.maskRecords = mask
        settings.lockOnScreenLock = lock
        return SetupPrivacySample(settings, afterLock: afterLock, recording: recording)
    }

    func testThePrivacySampleMasksExactlyWhenTheChosenSettingsWould() {
        XCTAssertFalse(sample(.exclude).masked)
        XCTAssertTrue(sample(.excludeAndMask).masked)
        XCTAssertFalse(sample(.excludeAndMask, recording: false).masked)
        XCTAssertFalse(sample(.excludeAndMask, afterLock: true).masked, "A recording is not part of the lock test")
        XCTAssertTrue(sample(.manualMask, mask: true, recording: false).masked)
        XCTAssertTrue(sample(.manualMask, mask: true, afterLock: true).masked)
        XCTAssertFalse(sample(.manualMask).masked)
    }

    func testTheCaptionNamesTheStateOfThePrivacySample() {
        XCTAssertEqual(sample(.exclude).title, "Privacy preview")
        XCTAssertEqual(sample(.excludeAndMask).title, "Masked preview")
        XCTAssertEqual(sample(.excludeAndMask, afterLock: true).title, "After Mac unlock")
        XCTAssertTrue(sample(.exclude).message.warning)
        XCTAssertFalse(sample(.exclude, recording: false).message.warning)
    }

    func testOnlyTheLockChoiceLocksTheSample() {
        XCTAssertTrue(sample(.exclude, lock: true, afterLock: true).locked)
        XCTAssertFalse(sample(.exclude, lock: true).locked)
        XCTAssertFalse(sample(.exclude, afterLock: true).locked)
    }

    func testTheCaptureSampleFollowsTheMediaAndProxyChoices() {
        var value = GuideFixture.snapshot
        XCTAssertTrue(SetupSampleWindow.records(value).allSatisfy(\.included))
        XCTAssertEqual(SetupSampleWindow.captureFooter(value.settings), "Proxies from 10 MB")
        value.settings.captureVideo = false
        value.settings.proxyPolicy.largeFilesEnabled = false
        let records = SetupSampleWindow.records(value)
        XCTAssertEqual(records.filter { !$0.included }.map(\.id), ["Harbor cut.mp4"])
        XCTAssertEqual(records.first { $0.type == .video }?.detail, "Video · Full copy · 126 MB")
        XCTAssertEqual(SetupSampleWindow.captureFooter(value.settings), "Full file copies")
        value.settings.captureMediaEnabled = false
        XCTAssertEqual(SetupSampleWindow.records(value).filter(\.included).map(\.id), ["Review notes", "Protected item"])
    }

    @MainActor
    func testTheLargeViewKeepsItsShapeAndFitsTheScreen() {
        let canvas = SetupSampleWindow.size
        XCTAssertEqual(SetupEnlargedPreview<EmptyView>.size(in: CGSize(width: 1728, height: 1080)), canvas)
        let screen = CGSize(width: 1024, height: 640)
        let small = SetupEnlargedPreview<EmptyView>.size(in: screen)
        XCTAssertLessThan(small.height, screen.height - 100)
        XCTAssertEqual(small.width / small.height, canvas.width / canvas.height, accuracy: 0.001)
    }

    func testEveryActivityTileHasItsOwnColorAndAnExistingSymbol() {
        let activities = PaperNestCatalog.make(available: []).activities.map(\.choice)
        XCTAssertEqual(Set(activities.map { SetupTileIcon.color($0.id) }).count, activities.count)
        let symbols = (activities + PaperNestCatalog.filters + SetupLayout.allCases.map(\.choice)).map(\.symbol)
        for symbol in Set(symbols) {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
    }
}
#endif
