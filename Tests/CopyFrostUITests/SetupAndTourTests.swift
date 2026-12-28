// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class SetupAndTourTests: XCTestCase {
    // Keep the original English inventory check alongside the draft behavior tests.
    func testSetupOffersSevenDecisionsWithSeparateSkipAndCommitActions() throws {
        let ui = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyFrostUI")
        let updates = try String(contentsOf: ui.appendingPathComponent("Updates/WhatsNewView.swift"),
                                 encoding: .utf8)
        XCTAssertTrue(updates.contains("updates.automatic"))

        let setup = ui.appendingPathComponent("Setup")
        let files = FileManager.default.fileExists(atPath: setup.path)
            ? try FileManager.default.contentsOfDirectory(at: setup, includingPropertiesForKeys: nil)
            : []
        let source = try files.filter { $0.pathExtension == "swift" }
            .map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
        let headings = [
            "What do you use CopyFrost for?", "Choose your History filters",
            "Pin your favorite transforms", "How should History look?",
            AppSettings.offersAutoPaste ? "Clipboard capture and paste" : "Clipboard capture",
            "Privacy and locking", "Review your setup"
        ]
        let actions = ["How it works", "Skip setup", "Finish setup", "Apply changes"]
        XCTAssertEqual(headings.filter { !source.contains($0) }, [], "Missing setup step headings")
        XCTAssertEqual(actions.filter { !source.contains($0) }, [], "Missing setup actions")
        XCTAssertEqual(SetupStep.allCases.map(\.heading), headings)
        XCTAssertEqual(SetupStep.layout.rawValue, 3)
    }

    func testReopenedSetupCancelsSymbolEditsWithoutApplyingOrSavingADraft() throws {
        var current = GuideFixture.snapshot
        current.settings.menuIconPreset = .paws
        var cancelled = false
        let window = SetupView.makeWindow(
            catalog: GuideFixture.catalog, snapshot: { current },
            onFinish: { _ in XCTFail("Cancel must not submit changes"); return false },
            onSkip: { _ in XCTFail("Cancel must not save a new draft") },
            onCancel: { cancelled = $0 == nil }
        )
        XCTAssertEqual(window.title, "Set Up CopyFrost")
        let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
        session.draft.visit(.layout)
        XCTAssertEqual(session.draft.value.settings.menuIconPreset, .paws)
        session.draft.value.settings.menuIconPreset = .clipboard
        session.draft.visit(.review)
        window.close()
        XCTAssertTrue(cancelled)
        XCTAssertEqual(current.settings.menuIconPreset, .paws)
    }

    func testCurrentReleaseShowsVersionAndIndependentUpdatePreference() throws {
        let controls = try currentReleaseControls()
        XCTAssertTrue(controls.identifiers.contains("updates.version"))
        XCTAssertTrue(controls.identifiers.contains("updates.automatic"))
    }

    func testCurrentReleaseOffersFiveSlideButtonsAndSeparateSetupAndApplyActions() throws {
        let buttons = try currentReleaseControls().buttons
        let slides = Set((1...5).map { "updates.slide.\($0)" })
        XCTAssertEqual(buttons.filter { $0.hasPrefix("updates.slide.") }, slides)
        XCTAssertTrue(buttons.contains("updates.setup"), "Set Up CopyFrost must be available from the tour")
        XCTAssertEqual(TourSlide.appearance.title, "CopyFrost in Light and Dark")
        XCTAssertTrue(buttons.contains("updates.apply"), "Applying a choice needs its own button")
        XCTAssertTrue(buttons.contains("updates.next"), "Next must advance without applying")
        XCTAssertTrue(buttons.contains("updates.back"), "The previous slide needs a button of its own")
    }

    // An offscreen NSHostingView does not reliably publish its accessibility tree.
    // Read the same controls and actions that the hosted view binds to its buttons.
    private func currentReleaseControls() throws -> (identifiers: Set<String>, buttons: Set<String>) {
        let notes = ReleaseNotes(versions: ["1.0": .init(features: ["Sample feature"], fixes: [])])
        let tour = WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { GuideFixture.snapshot },
                                onApply: { _ in XCTFail("Opening must not apply"); return false },
                                onSetup: { XCTFail("Opening must not start setup") })
        let window = WhatsNewView.makeWindow(
            currentVersion: "1.0", notes: notes,
            suppressAutoPopup: Binding(get: { false }, set: { _ in
                XCTFail("Opening the tour must preserve the update preference")
            }), tour: tour
        )
        defer { window.close() }
        let host = try XCTUnwrap(window.contentView as? NSHostingView<WhatsNewView>)
        host.layoutSubtreeIfNeeded()
        let view = host.rootView
        let session = try XCTUnwrap(view.tourSession)
        XCTAssertEqual(view.version, "1.0")
        XCTAssertEqual(view.entry.features, ["Sample feature"])
        XCTAssertFalse(view.suppressAutoPopup)
        XCTAssertFalse(window.isVisible)
        XCTAssertEqual(host.bounds.size, GuideWindow.fitted(GuideWindow.news))
        let commands = session.pager + session.footer + [session.applyAction]
        return ([try XCTUnwrap(view.versionIdentifier), view.preferenceIdentifier],
                Set(commands.map(\.identifier)))
    }
}
#endif
