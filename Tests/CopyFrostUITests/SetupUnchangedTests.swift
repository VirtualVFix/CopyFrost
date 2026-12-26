// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// Finishing a guide nobody changed must leave every stored choice alone.
@MainActor
final class SetupUnchangedTests: XCTestCase {
    private let catalog = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms())

    private var stored: AppSettings {
        var settings = AppSettings.default
        settings.deniedBundleIDs = ["example.synthetic.vault"]
        settings.maxItems = 1_234
        settings.maxImageBytes = 7_000_000
        settings.maxInlineTextBytes = 90_000
        settings.proxyPolicy.thresholdBytes = 33_000_000
        settings.watchedFolders = [WatchedFolder(displayName: "Images", bookmarkData: Data([1, 2]))]
        settings.watchedVideoFolders = [WatchedFolder(displayName: "Videos", bookmarkData: Data([3, 4]))]
        settings.screenshotAutoCaptureEnabled = true
        settings.watchFolderVideos = true
        settings.captureMediaEnabled = false
        settings.captureClipboardImages = true
        settings.captureVideo = false
        settings.captureAudio = true
        settings.categoryTTLs[.credential] = .minutes(37)
        settings.idleLockSeconds = 420
        settings.wrapFilters = true
        settings.activitySelections.filters = "code"
        settings.activitySelections.customFilters = ["link"]
        return settings
    }

    /// Settings can hold a click choice that hides Space peek. An unchanged guide keeps both values.
    private func variants() -> [(String, AppSettings)] {
        var all = [("stored", stored)]
        for (name, edit) in [
            ("masked by hand", { $0.recordingMode = .manualMask; $0.maskRecords = true }),
            ("unmasked by hand", { $0.recordingMode = .manualMask; $0.maskRecords = false }),
            ("combined", { $0.recordingMode = .excludeAndMask }),
            ("click and peek", { $0.previewPaneEnabled = false; $0.peekOnClick = true; $0.pasteOnSelect = true }),
            ("strip selects only", { $0.quickStripMode = true; $0.stripPasteOnClick = false }),
            ("strip peeks", { $0.quickStripMode = true; $0.stripAutomaticPeek = true })
        ] as [(String, (inout AppSettings) -> Void)] {
            var next = stored
            edit(&next)
            all.append((name, next))
        }
        return all
    }

    func testVisitingEveryStepWithoutAChangeStoresTheSameSettings() throws {
        for (name, base) in variants() {
            for state in [CopyFrostSetupState.finished, .skipped, .pending] {
                var settings = base
                settings.setupState = state
                let current = catalog.snapshot(settings)
                var draft = SetupDraft(snapshot: current, catalog: catalog, firstRun: state == .pending)
                for step in SetupStep.allCases { draft.visit(step) }
                let label = name + " " + state.rawValue
                XCTAssertEqual(draft.finished(over: current, catalog: catalog).appliedSettings.changeMessages(since: settings),
                               [], label)
                XCTAssertEqual(draft.finished(over: current, catalog: catalog).appliedSettings, settings, label)
                guard let saved = draft.skipped() else { continue }
                let bytes = try JSONEncoder().encode(saved)
                let resumed = try JSONDecoder().decode(SetupDraft.self, from: bytes).resumed(over: current)
                XCTAssertEqual(resumed.finished(over: current, catalog: catalog).appliedSettings, settings, label + " resumed")
            }
        }
    }

    func testAMaskChangedDuringSetupIsNotTurnedBack() {
        for hidden in [true, false] {
            var settings = stored
            settings.recordingMode = .manualMask
            settings.maskRecords = !hidden
            let draft = SetupDraft(snapshot: catalog.snapshot(settings), catalog: catalog, firstRun: false)
            settings.maskRecords = hidden
            let current = catalog.snapshot(settings)
            XCTAssertEqual(draft.finished(over: current, catalog: catalog).settings.maskRecords, hidden)
        }
    }

    /// Setup has no way to reach the session, so it cannot lift a pause or a lock.
    func testTheSnapshotCarriesNoPauseOrLock() throws {
        let data = try JSONEncoder().encode(catalog.snapshot(stored))
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(fields.keys), ["settings", "activities", "filters", "transforms", "textFormat"])
        let settings = try XCTUnwrap(fields["settings"] as? [String: Any])
        XCTAssertTrue(settings.keys.filter { $0.lowercased().contains("pause") || $0 == "locked" }.isEmpty)
    }
}
#endif
