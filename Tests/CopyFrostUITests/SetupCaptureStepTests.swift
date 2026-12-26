// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class SetupCaptureStepTests: XCTestCase {
    func testEveryEarlierStepIsDoneAndOnlyTheOpenStepIsCurrent() {
        for current in SetupStep.allCases {
            let marks = SetupStep.allCases.map { SetupStepMark($0, current: current) }
            XCTAssertEqual(marks.filter { $0 == .done }.count, current.rawValue)
            XCTAssertEqual(marks[current.rawValue], .current)
            XCTAssertEqual(marks.filter { $0 == .next }.count, 6 - current.rawValue)
        }
        let green = NSColor(SetupStepMark.doneFill).usingColorSpace(.sRGB)
        XCTAssertEqual(green?.redComponent ?? 0, 0x27 / 255, accuracy: 0.002)
        XCTAssertEqual(green?.greenComponent ?? 0, 0x97 / 255, accuracy: 0.002)
        XCTAssertEqual(green?.blueComponent ?? 0, 0x50 / 255, accuracy: 0.002)
    }

    func testProgressSpeaksTheLongStepNames() {
        XCTAssertEqual(SetupStep.allCases.map(\.longTitle), [
            "Activities", "History filters", "Transforms", "Layout", "Capture & paste", "Privacy & locking", "Review"
        ])
        XCTAssertEqual(SetupStepMark.done.label(for: .filters), "Back to History filters")
        XCTAssertEqual(SetupStepMark.current.label(for: .capture), "Current step, Capture & paste")
        XCTAssertEqual(SetupStepMark.next.label(for: .privacy), "Go to Privacy & locking")
        XCTAssertEqual([SetupStepMark.done, .current, .next].map(\.value), ["Finished", "", ""])
    }

    func testHistorySizesKeepTheStoredValue() {
        XCTAssertEqual(SetupPreferences.sizes(including: 25), [15, 25, 30, 50, 100, 256, 512])
        XCTAssertEqual(SetupPreferences.sizes(including: 423), [15, 25, 30, 50, 100, 256, 423, 512])
    }

    func testImagesVideosAndAudioAreSeparateChoices() {
        let start = GuideFixture.snapshot
        let keys: [WritableKeyPath<AppSettings, Bool>] = [\.captureClipboardImages, \.captureVideo, \.captureAudio]
        for key in keys {
            var draft = SetupDraft(snapshot: start, catalog: GuideFixture.catalog, firstRun: false)
            draft.value.settings[keyPath: key].toggle()
            var expected = start
            expected.settings[keyPath: key].toggle()
            XCTAssertEqual(draft.finished(over: start, catalog: GuideFixture.catalog), expected)
        }
    }

    func testMediaSwitchesFollowTheMenuSwitchBehindThem() {
        var start = GuideFixture.snapshot
        start.settings.captureMediaEnabled = false
        start.settings.captureClipboardImages = true
        start.settings.captureVideo = true
        start.settings.captureAudio = false
        XCTAssertEqual(start.mediaChoices, [false, false, false], "Capture media is off, so nothing is kept")
        var draft = SetupDraft(snapshot: start, catalog: GuideFixture.catalog, firstRun: false)
        XCTAssertEqual(draft.finished(over: start, catalog: GuideFixture.catalog), start)

        draft.value.keepMedia(\.captureClipboardImages, true)
        XCTAssertEqual(draft.value.mediaChoices, [true, false, false])
        var expected = start
        expected.settings.captureMediaEnabled = true
        expected.settings.captureVideo = false
        XCTAssertEqual(draft.finished(over: start, catalog: GuideFixture.catalog), expected)

        draft.value.keepMedia(\.captureClipboardImages, false)
        XCTAssertEqual(draft.finished(over: start, catalog: GuideFixture.catalog), start,
                       "Switching it off again leaves the menu switch and the stored choices alone")
    }

    func testMediaChoicesSurviveAClosedFirstRun() throws {
        var start = GuideFixture.snapshot
        start.settings.captureMediaEnabled = false
        var draft = SetupDraft(snapshot: start, catalog: GuideFixture.catalog, firstRun: true)
        draft.value.keepMedia(\.captureAudio, true)
        let resumed = try XCTUnwrap(draft.closed()).resumed(over: start)
        XCTAssertEqual(resumed.value.mediaChoices, [false, false, true])
        XCTAssertTrue(resumed.finished(over: start, catalog: GuideFixture.catalog).settings.captureMediaEnabled)
    }

    func testAMenuSwitchTurnedOnWhileTheGuideIsOpenWins() {
        var start = GuideFixture.snapshot
        start.settings.captureMediaEnabled = false
        var draft = SetupDraft(snapshot: start, catalog: GuideFixture.catalog, firstRun: false)
        draft.value.keepMedia(\.captureAudio, true)
        var current = start
        current.settings.captureMediaEnabled = true
        XCTAssertEqual(draft.finished(over: current, catalog: GuideFixture.catalog), current)
    }

    func testCaptureNotesFollowTheChoiceAndTheAccessibilityPermission() {
        var policy = ProxyPolicy()
        policy.largeFilesEnabled = true
        policy.thresholdBytes = 10 * ProxyPolicy.bytesPerMB
        XCTAssertEqual(SetupPreferences.proxyNote(policy), "For files of 10 MB or more, keep a link to the original.")
        policy.largeFilesEnabled = false
        XCTAssertEqual(SetupPreferences.proxyNote(policy), "Keep a full copy of eligible files, even large ones.")
        XCTAssertEqual(SetupPreferences.deliveryNote(pastes: true, canPaste: true),
                       "Return to the previous app and paste automatically. Requires Accessibility access.")
        XCTAssertEqual(SetupPreferences.deliveryNote(pastes: true, canPaste: false),
                       "Until you allow Accessibility, CopyFrost copies the item for you to paste with ⌘V.")
        for access in [true, false] {
            XCTAssertEqual(SetupPreferences.deliveryNote(pastes: false, canPaste: access),
                           "Copy only. Switch to the destination app and press ⌘V.")
        }
    }

    func testStatusFollowsTheAppWhileTheGuideIsOpen() throws {
        var status = SetupStatus(awaitingSetup: true)
        let window = SetupView.makeWindow(catalog: GuideFixture.catalog, snapshot: { GuideFixture.snapshot },
                                          status: { status }, onFinish: { _ in false }, onSkip: { _ in })
        defer { window.close() }
        let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
        XCTAssertTrue(session.status.awaitingSetup)
        status.paused = true
        XCTAssertFalse(session.status.paused)
        SetupView.refreshStatus(in: window)
        XCTAssertTrue(session.status.paused)
    }
}
#endif
