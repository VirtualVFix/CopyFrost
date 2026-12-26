// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class CFRevisionTests: XCTestCase {
    private func source(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("Sources/" + name + ".swift"), encoding: .utf8)
    }

    // The Swift package cannot instantiate the app delegate. Pin both integration sites, then
    // exercise the same setup session, projection and menu status interfaces in the tests below.
    func testAppForwardsSubsequentSymbolChoicesAndExplicitResetToSetup() throws {
        let owner = try source("CopyFrostApp/AppDelegate")
        let reset = try source("CopyFrostApp/AppDelegate+Preferences")
        XCTAssertTrue(owner.contains("settings.menuIconPreset != previous.menuIconPreset"))
        XCTAssertTrue(owner.contains("SetupView.updateMenuIconPreset"))
        XCTAssertTrue(owner.contains("retained: &setupVisit.draft"))
        XCTAssertTrue(reset.contains("apply(settings: defaults, resetting: true)"))
        XCTAssertTrue(owner.contains("animationsEnabled: settings.captureAnimationEnabled"))
    }

    func testLaterSettingsChoiceReturningToInitialFoxSurvivesResumeAndReset() throws {
        let catalog = GuideFixture.catalog
        var live = catalog.snapshot(.default)
        live.settings.setupState = .pending
        var draft = SetupDraft(snapshot: live, catalog: catalog, firstRun: true)
        draft.visit(.layout)
        draft.value.settings.menuIconPreset = .clipboard
        draft.value.settings.allowMultipleFilterMatches = false
        var saved = draft.skipped()
        live.settings.setupState = .skipped
        XCTAssertEqual(saved?.resumed(over: live).value.settings.menuIconPreset, .clipboard)
        for choice in [MenuIconPreset.paws, .fox] {
            live.settings.menuIconPreset = choice
            SetupView.updateMenuIconPreset(choice, retained: &saved, window: nil)
            let resumed = try XCTUnwrap(saved).resumed(over: live)
            XCTAssertFalse(resumed.value.settings.allowMultipleFilterMatches)
            XCTAssertEqual(resumed.value.settings.menuIconPreset, choice)
            let applied = resumed.finished(over: live, catalog: catalog)
            XCTAssertEqual(applied.appliedSettings.menuIconPreset, choice)
        }

        // Reset All must supersede a pending choice even when the persisted preset is already Fox.
        saved = draft.skipped()
        SetupView.updateMenuIconPreset(.fox, retained: &saved, window: nil)
        XCTAssertEqual(saved?.resumed(over: live).value.settings.menuIconPreset, .fox)
    }

    func testOpenGuideAndReviewUseTheSameProjectionAsCommit() throws {
        let catalog = GuideFixture.catalog
        var live = catalog.snapshot(.default)
        var saved: SetupDraft?
        let window = SetupView.makeWindow(catalog: catalog, snapshot: { live },
                                          onFinish: { _ in XCTFail("No commit requested"); return false },
                                          onSkip: { _ in XCTFail("This is an existing installation") })
        defer { window.close() }
        let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
        session.draft.visit(.layout)
        session.draft.value.settings.menuIconPreset = .clipboard
        session.draft.visit(.review)
        XCTAssertEqual(session.reviewSnapshot.settings.menuIconPreset, .clipboard)
        live.settings.menuIconPreset = .paws
        XCTAssertEqual(session.reviewSnapshot.settings.menuIconPreset, .paws)
        SetupView.updateMenuIconPreset(.paws, retained: &saved, window: window)
        XCTAssertEqual(session.draft.value.settings.menuIconPreset, .paws)
        session.draft.visit(.layout)
        session.draft.value.settings.menuIconPreset = .fox
        live.settings.showUpdateNotesOnLaunch.toggle()
        session.draft.visit(.review)
        let proposed = session.draft.finished(over: live, catalog: catalog)
        XCTAssertEqual(session.reviewSnapshot, proposed)
        XCTAssertEqual(proposed.appliedSettings.menuIconPreset, .fox)
        XCTAssertEqual(proposed.settings.showUpdateNotesOnLaunch, live.settings.showUpdateNotesOnLaunch)
        XCTAssertNil(saved)
    }

    func testLiveIconAppearanceAndAnimationSettingsRefreshAnOpenLayoutWithoutReplacingDraftEdits() throws {
        let catalog = GuideFixture.catalog
        var live = catalog.snapshot(.default)
        live.settings.iconAppearance = .light
        live.settings.captureAnimationEnabled = true
        let window = SetupView.makeWindow(catalog: catalog, snapshot: { live },
                                          onFinish: { _ in XCTFail("No save requested"); return false },
                                          onSkip: { _ in XCTFail("Existing setup") })
        defer { window.close() }
        let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
        session.draft.visit(.layout)
        session.draft.value.layout = .strip
        session.draft.value.settings.menuIconPreset = .paws
        session.draft.value.settings.appAppearance = .dark
        for enabled in [false, true] {
            live.settings.captureAnimationEnabled = enabled
            live.settings.iconAppearance = enabled ? .light : .dark
            live.settings.captureAnimationCategories = enabled ? [.image] : [.text]
            SetupView.refreshFromSettings(in: window)
            let current = session.draft.value
            XCTAssertEqual(current.settings.iconAppearance, live.settings.iconAppearance)
            XCTAssertEqual(current.settings.captureAnimationEnabled, enabled)
            XCTAssertEqual(current.settings.captureAnimationCategories, live.settings.captureAnimationCategories)
            XCTAssertEqual(session.displayedSnapshot, current)
            XCTAssertEqual(current.settings.appAppearance, .dark)
            XCTAssertEqual(current.settings.menuIconPreset, .paws)
            XCTAssertEqual(current.layout, .strip)
            XCTAssertEqual(live.settings.menuIconPreset, .fox)
            XCTAssertEqual(session.draft.step, .layout)
            XCTAssertEqual(session.appearance, live.settings.appAppearance, "Only Finish applies the drafted appearance")
        }
        live.settings.appAppearance = .light
        SetupView.refreshFromSettings(in: window)
        XCTAssertEqual(session.appearance, .light)
        XCTAssertEqual(session.draft.value.settings.appAppearance, .dark)
    }

    func testSystemPreviewsHaveASystemSourceAndRetainedWindowsRefresh() throws {
        let delegate = try source("CopyFrostApp/AppDelegate")
        let lifecycle = try source("CopyFrostApp/AppDelegate+Setup")
        let illustration = try source("CopyFrostUI/Setup/SetupIllustration")
        let update = try source("CopyFrostUI/Setup/UpdateTourView")
        XCTAssertTrue(delegate.contains("SetupView.refreshFromSettings(in: setupWindow)"))
        XCTAssertTrue(delegate.contains("WhatsNewView.refreshAppearance(in: whatsNewWindow)"))
        XCTAssertFalse(lifecycle.contains("NSApp.appearance = "))
        XCTAssertFalse(delegate.contains("NSApp.appearance = "))
        XCTAssertTrue(delegate.contains("CopyFrostAppearance.shared.apply(settings)"))
        XCTAssertTrue(try source("CopyFrostUI/Brand/CopyFrostAppearance").contains("NSApp.effectiveAppearance"))
        XCTAssertTrue(illustration.contains("systemScheme"))
        XCTAssertTrue(try source("CopyFrostUI/Setup/SetupPreview").contains("CopyFrostAppearance.shared.systemScheme"))
        XCTAssertTrue(update.contains("var shown = draft.preview"))
        XCTAssertTrue(update.contains("CopyFrostAppearance.shared.systemScheme"))
        XCTAssertTrue(try source("CopyFrostUI/Setup/SampleHistory").contains("CopyFrostAppearance.shared.systemScheme"))
    }

    func testSystemPreviewsFollowTheDesktopInEitherFixedWindowAndRespectIconOverrides() throws {
        let policy = CopyFrostAppearance()
        let panel = PanelWindow(rootView: Color.clear)
        defer { panel.close() }
        let protection = panel.sharingType
        let processAppearance = NSApplication.shared.appearance?.name
        policy.attach(panel)
        let choices: [(AppearanceChoice, NSAppearance.Name, NSAppearance.Name, ColorScheme, String)] = [
            (.light, .aqua, .darkAqua, .dark, "IceFoldDark"),
            (.dark, .darkAqua, .aqua, .light, "IceFoldLight")
        ]
        for (fixed, forced, systemName, scheme, art) in choices {
            let desktop = try XCTUnwrap(NSAppearance(named: systemName))
            policy.configure(fixed, desktop: desktop)
            XCTAssertEqual(panel.appearance?.name, forced)
            XCTAssertEqual(policy.systemScheme, scheme)
            let preview = CopyFrostAppearance.resolve(.system, system: try XCTUnwrap(policy.systemScheme))
            XCTAssertEqual(preview, scheme)
            XCTAssertEqual(CopyFrostMark().assetName(in: preview), art)
            XCTAssertNotEqual(CopyFrostMark(appearance: fixed).assetName(in: preview), art)
            policy.configure(fixed, desktop: try XCTUnwrap(NSAppearance(named: forced)))
            XCTAssertNotEqual(policy.systemScheme, scheme)
            XCTAssertEqual(panel.appearance?.name, forced)
            policy.configure(.system, desktop: desktop)
            XCTAssertNil(panel.appearance)
            XCTAssertEqual(panel.sharingType, protection)
            XCTAssertEqual(NSApplication.shared.appearance?.name, processAppearance)
        }
    }

    func testRetainedTourRefreshesBothAppearancesWithoutLosingAnUnappliedChoice() throws {
        var live = GuideFixture.snapshot
        live.settings.appAppearance = .light
        live.settings.iconAppearance = .light
        let tour = WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { live },
                                onApply: { _ in XCTFail("No changes requested"); return false },
                                onSetup: { XCTFail("No navigation requested") })
        let window = WhatsNewView.makeWindow(currentVersion: nil, notes: .init(versions: [:]),
                                             suppressAutoPopup: .constant(true), tour: tour)
        defer { window.close() }
        let host = try XCTUnwrap(window.contentView as? NSHostingView<WhatsNewView>)
        let session = try XCTUnwrap(host.rootView.tourSession)
        session.perform(.go(.layout))
        session.draft.choose(SetupLayout.strip.rawValue)
        live.settings.iconAppearance = .dark
        WhatsNewView.refreshAppearance(in: window)
        XCTAssertEqual(session.draft.preview.layout, .strip)
        XCTAssertEqual(session.draft.preview.settings.iconAppearance, .dark)
        XCTAssertEqual(session.draft.slide, .layout)
        session.perform(.go(.appearance))
        live.settings.appAppearance = .dark
        WhatsNewView.refreshAppearance(in: window)
        XCTAssertEqual(session.draft.selected, ["dark"])
        session.draft.choose("system")
        for choice in [AppearanceChoice.light, .dark] {
            live.settings.iconAppearance = choice
            live.settings.appAppearance = choice
            WhatsNewView.refreshAppearance(in: window)
            XCTAssertFalse(session.draft.applied)
            XCTAssertEqual(session.draft.preview.settings.iconAppearance, choice)
            XCTAssertEqual(session.draft.preview.settings.appAppearance, .system)
            XCTAssertEqual(session.draft.selected, ["system"])
            XCTAssertEqual(session.draft.change, .appearance(.system))
        }
    }

    func testSkipHintRespectsTheOwnersExistingCaptureDecision() throws {
        let source = try source("CopyFrostUI/Setup/SetupView")
        XCTAssertTrue(source.contains("Keep your current settings and resume setup later."))
        XCTAssertFalse(source.contains("Use Basic with saving off"))
    }

    func testRenewalExplainsWhenAPasteCommandIsSent() throws {
        let settings = try source("CopyFrostUI/Settings/SettingsView")
        XCTAssertTrue(settings.contains("After CopyFrost sends the Paste command"))
        XCTAssertFalse(settings.contains("After a successful paste"))
    }

    func testMenuProtectionIsDistinctFromALockedHistorySession() throws {
        let app = try source("CopyFrostApp/AppDelegate")
        XCTAssertTrue(app.contains("isLocked: popoverIsLocked"))
        XCTAssertTrue(app.contains("historyLocked: session.isLocked"))
        XCTAssertTrue(PopoverLockPolicy.isLocked(vmIsLocked: false, mustAuthenticateOnOpen: false,
                                                 requireTouchIDOnOpen: true))
    }

    func testReviewAndEnlargedIllustrationsUseTheSameSnapshotAsTheSummary() throws {
        let view = try source("CopyFrostUI/Setup/SetupView")
        XCTAssertTrue(view.contains("SetupPreviewFrame(title: previewTitle, inset: previewInset, enlarge: { enlarged = true }) { sample }"))
        XCTAssertTrue(view.contains("SetupEnlargedPreview(close: { enlarged = false }) { sample }"))
        XCTAssertTrue(view.contains("SampleHistory(snapshot: session.displayedSnapshot"))
        XCTAssertTrue(view.contains("SetupSampleWindow(snapshot: session.displayedSnapshot"))
        XCTAssertTrue(view.contains("let value = session.displayedSnapshot"))
    }

    func testReviewReconcilesLiveCaptureAndRecordingSettingsInBothExamples() throws {
        let catalog = GuideFixture.catalog
        var live = catalog.snapshot(.default)
        let window = SetupView.makeWindow(catalog: catalog, snapshot: { live },
                                          onFinish: { _ in XCTFail("No save requested"); return false },
                                          onSkip: { _ in XCTFail("Existing setup") })
        defer { window.close() }
        let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
        session.draft.visit(.layout)
        session.draft.value.settings.menuIconPreset = .paws
        session.draft.visit(.review)
        let images = live.settings.captureClipboardImages
        live.settings.captureClipboardImages = !images
        live.settings.recordingMode = .manualMask
        live.settings.maskRecords = true
        SetupView.refreshFromSettings(in: window)
        let display = session.displayedSnapshot
        XCTAssertEqual(display.settings.captureClipboardImages, !images)
        XCTAssertEqual(display.settings.recordingMode, .manualMask)
        XCTAssertTrue(display.settings.maskRecords)
        XCTAssertEqual(display.settings.menuIconPreset, .paws)
        XCTAssertEqual(display, session.draft.finished(over: live, catalog: catalog))
        XCTAssertEqual(live.settings.menuIconPreset, .fox)
    }

    func testBothLockPresentationsExcludeRecordsButOnlyExplicitLockReportsPausedCapture() {
        let locked = MenuBarPopoverModel(isLocked: true)
        XCTAssertEqual(locked.status, "Locked")
        XCTAssertEqual(locked.lockExplanation, "Nothing is saved while locked.")
        XCTAssertEqual(MenuBarPopoverContent.lockControlSpec(for: locked).title, "Unlock")

        let policy = MenuBarPopoverModel(isLocked: true, itemCount: 9, menuOnlyLock: true)
        XCTAssertEqual(policy.status, "Menu previews locked")
        XCTAssertFalse(policy.lockExplanation.contains("paused"))
        XCTAssertFalse(policy.lockExplanation.contains("Nothing is saved"))
        XCTAssertEqual(MenuBarPopoverContent.recentBlockState(for: policy), .locked)
        XCTAssertEqual(MenuBarPopoverContent.lockControlSpec(for: policy).action, .openHistory)
        XCTAssertEqual(MenuBarPopoverContent.lockControlSpec(for: policy).title, "Open History")
        XCTAssertTrue(policy.visibleRows.isEmpty)
        XCTAssertNil(policy.mediaSwitchAction(enabled: false))
        XCTAssertFalse(MenuBarPopoverModel(isLocked: false, menuOnlyLock: true).menuOnlyLock)
    }

    func testMenuOnlyLockDoesNotClaimCaptureIsPaused() throws {
        let controller = try source("CopyFrostUI/MenuBar/MenuBarController")
        let content = try source("CopyFrostUI/MenuBar/MenuBarPopoverContent")
        XCTAssertFalse(controller.contains("ProcessInfo.processInfo.systemUptime"))
        XCTAssertTrue(controller.contains("menuOnlyLock: menuOnlyLock"))
        XCTAssertTrue(content.contains("Menu previews locked"))
        XCTAssertTrue(content.contains("History is locked"))
        XCTAssertTrue(content.contains("model.lockExplanation"))
    }

    func testUncompiledPackageResourceBundleLoadsAllFourImages() throws {
        let catalog = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyFrostApp/Resources/Assets.xcassets")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let prior = CopyFrostArtwork.bundle
        defer {
            CopyFrostArtwork.bundle = prior
            try? FileManager.default.removeItem(at: folder)
        }
        try FileManager.default.copyItem(at: catalog, to: folder.appendingPathComponent("Assets.xcassets"))
        CopyFrostArtwork.bundle = try XCTUnwrap(Bundle(url: folder))
        for name in ["IceFoldDark", "IceFoldLight", "PaperFoxDark", "PaperFoxLight"] {
            let image = try XCTUnwrap(CopyFrostArtwork.image(named: name), name)
            XCTAssertGreaterThan(image.size.width, 1_000)
        }
        XCTAssertNil(CopyFrostArtwork.image(named: "PaperNestDark"))
    }

    func testUnbundledBuildForwardsItsOwnArtworkBundleToAllViews() throws {
        let entry = try source("CopyFrostApp/CopyFrostApp")
        let brand = try source("CopyFrostUI/Brand/CopyFrostBrand")
        XCTAssertTrue(entry.contains("CopyFrostArtwork.bundle = .module"))
        XCTAssertFalse(brand.contains("bundle: .main)"))
        XCTAssertTrue(brand.contains("PaperFoxDark"))
    }
}
#endif
