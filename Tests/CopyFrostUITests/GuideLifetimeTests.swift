// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later


#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class GuideLifetimeTests: XCTestCase {
    private func appSource(_ name: String) throws -> String {
        let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CopyFrostApp/" + name + ".swift")
        return try String(contentsOf: path, encoding: .utf8)
    }

    func testPendingReopenKeepsTheCurrentActivitiesInsteadOfRestagingBasic() {
        var current = GuideFixture.snapshot
        current.settings.setupState = .pending
        current.settings.activitySelections.filters = "code"
        current.select(["code"], catalog: GuideFixture.catalog)
        let draft = SetupDraft(snapshot: current, catalog: GuideFixture.catalog, firstRun: true)
        XCTAssertEqual(draft.value.activities, ["code"])
        let applied = draft.finished(over: current, catalog: GuideFixture.catalog)
        XCTAssertEqual(applied.activities, ["code"])
        XCTAssertEqual(applied.filters, current.filters)
        XCTAssertTrue(draft.firstRun)
    }

    func testDiscardingClosedTourPrecedesRegularActivationAndLockDisposesLibraries() throws {
        let source = try appSource("AppDelegate")
        let begin = try XCTUnwrap(source.range(of: "func showWhatsNew()")).upperBound
        let end = try XCTUnwrap(source[begin...].range(of: "private func makeWhatsNewWindow()")).lowerBound
        let body = source[begin..<end]
        let policy = try XCTUnwrap(body.range(of: "setActivationPolicy(.regular)"))
        let dispose = try XCTUnwrap(body.range(of: "discardUpdateTour()"))
        XCTAssertLessThan(dispose.upperBound, policy.lowerBound)
        XCTAssertTrue(source.contains("tour: guidesRestricted ? nil : makeUpdateTour()"))
        XCTAssertTrue(source.contains("WhatsNewTour.cancelPending(in: closing)"))
        XCTAssertTrue(source.contains("closing.contentView = nil"))
    }

    /// The source between two markers, so a call only counts in the function that has to make it.
    private func part(of source: String, from start: String, to end: String) throws -> Substring {
        let begin = try XCTUnwrap(source.range(of: start), start).upperBound
        return source[begin..<(try XCTUnwrap(source[begin...].range(of: end), end)).lowerBound]
    }

    func testALockClosesSetupWhileAMaskOnlyHidesNames() throws {
        let app = try appSource("AppDelegate")
        let lock = try part(of: app, from: "func lockNow(", to: "switch reason {")
        XCTAssertTrue(lock.contains("        discardProtectedGuides()\n"))
        XCTAssertTrue(lock.contains("        presentationBlocked = true\n"))

        let blocked = try part(of: app, from: "@Published var presentationBlocked", to: "@Published var historyFull")
        XCTAssertTrue(blocked.contains("if setupLocked {\n                    discardProtectedGuides()\n                } else {"))
        XCTAssertTrue(blocked.contains("SetupView.refreshStatus(in: setupWindow)"))

        let discard = try part(of: app, from: "private func discardProtectedGuides()", to: "private func discardUpdateTour()")
        for step in ["closing?.orderOut(nil)", "closing?.contentView = nil", "setupWindow = nil", "discardUpdateTour()"] {
            XCTAssertTrue(discard.contains(step), step)
        }

        XCTAssertTrue(app.contains(
            "SetupAccess(locked: session.isLocked, blocked: presentationBlocked, masked: recording.isMasked(settings))"
        ))
        XCTAssertTrue(app.contains("var setupLocked: Bool { setupAccess == .closed }"))
        XCTAssertTrue(app.contains("var guidesRestricted: Bool { setupAccess != .open }"))
        XCTAssertTrue(try appSource("AppDelegate+Setup").contains("namesHidden: guidesRestricted"))
        XCTAssertEqual(SetupAccess(locked: true, blocked: true, masked: true), .closed)
        XCTAssertEqual(SetupAccess(locked: false, blocked: true, masked: true), .namesHidden)
    }

    /// CaptureTransitionsTests proves what these calls do. The module keeps the session's own versions to itself.
    func testTheAppChangesCaptureOnlyThroughItsTransitions() throws {
        let app = try appSource("AppDelegate")
        XCTAssertTrue(try part(of: app, from: "func lockNow(", to: "switch reason {").contains("captureTransitions.lock()"))
        XCTAssertTrue(try part(of: app, from: "func togglePause()", to: "\n    }\n").contains("captureTransitions.togglePause()"))
        XCTAssertTrue(try part(of: app, from: "onUnlock: {", to: "onIdleLock:").contains("captureTransitions.unlock()"))
        XCTAssertTrue(try part(of: try appSource("AppDelegate+Setup"), from: "func endSetupWait(", to: "\n    }\n")
            .contains("captureTransitions.completeSetup(saving: save)"))
    }

    /// LoginItemOfferTests proves the rules. These are the places where the app has to ask them.
    func testTheAppTouchesTheLoginItemOnlyThroughTheOffer() throws {
        let app = try appSource("AppDelegate")
        let setup = try appSource("AppDelegate+Setup")
        let launch = try part(of: app, from: "private func bootstrap()", to: "let requiresKey")
        let fresh = try XCTUnwrap(launch.range(of: "if firstLaunch { settings = .fresh }"))
        let resolve = try XCTUnwrap(launch.range(of: "loginItemOffer.resolve("))
        let save = try XCTUnwrap(launch.range(of: "settingsStore.save(settings)"))
        XCTAssertLessThan(fresh.upperBound, resolve.lowerBound)
        XCTAssertLessThan(resolve.upperBound, save.lowerBound)

        let write = try part(of: app, from: "func apply(settings: AppSettings", to: "scheduleCaptureTransition(")
        XCTAssertTrue(write.contains("!loginItemOffer.isOpen {\n            loginItems.reconcile("))

        let shown = "loginItemOffer.shows(choice: settings.launchAtLogin, system: loginItems.isEnabled)"
        XCTAssertTrue(try part(of: app, from: "private func bootstrap()", to: "openSetup()")
            .contains("settings.launchAtLogin = " + shown))
        XCTAssertTrue(try part(of: app, from: "loginItemEnabled: {", to: "folderStatuses:").contains("return " + shown))

        let ending = try part(of: setup, from: "func endSetupWait(", to: "\n    }\n")
        let saved = try XCTUnwrap(ending.range(of: "captureTransitions.completeSetup(saving: save)"))
        let offered = try XCTUnwrap(ending.range(of: "applyLoginItemOffer(ending)"))
        XCTAssertLessThan(saved.upperBound, offered.lowerBound)
        let apply = try part(of: setup, from: "func applyLoginItemOffer(_ ending: LoginItemOffer.SetupEnding) {\n",
                             to: "\n    }\n")
        XCTAssertTrue(apply.hasPrefix("        guard loginItemOffer.isOpen else { return }\n"))

        for source in [app, setup] {
            XCTAssertEqual(source.components(separatedBy: "loginItems.reconcile(").count - 1, 1)
        }
    }

    private func sources() throws -> [(name: String, text: String)] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        return try files.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
            .map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }

    /// PasteAccessQuestionTests proves when it asks. Nothing else may put the request on screen.
    func testTheAppAsksForKeyPressesOnlyThroughTheQuestion() throws {
        let allowed: Set = ["AccessibilityPermission.swift", "PasteAccessQuestion.swift", "PermissionsViewModel.swift"]
        let files = try sources()
        XCTAssertTrue(allowed.isSubset(of: Set(files.map(\.name))))
        for file in files {
            XCTAssertFalse(file.text.contains("AXIsProcessTrusted"), file.name)
            if !allowed.contains(file.name) {
                XCTAssertFalse(file.text.contains("AccessibilityPermission.request"), file.name)
                XCTAssertFalse(file.text.contains("CGRequestPostEventAccess"), file.name)
            }
        }
    }

    /// The question itself decides when to ask, so the app may only pass it saved changes.
    func testOnlyASavedSettingsChangeCanAskForKeyPresses() throws {
        let app = try files(of: "CopyFrostApp")
        XCTAssertEqual(app.components(separatedBy: "pasteAccess.").count - 1, 1)
        XCTAssertTrue(app.contains("pasteAccess.settingsChanged(from: previous, to: settings)"))
    }

    private func files(of module: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/" + module)
        return try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
            .map { try String(contentsOf: $0, encoding: .utf8) }.joined()
    }

    /// The status menu and the menu bar have no History model behind them, so the app closes them itself.
    func testTheAppClosesOpenMenusWhenItBlocksPresentation() throws {
        let app = try appSource("AppDelegate")
        let blocked = try part(of: app, from: "@Published var presentationBlocked", to: "@Published var historyFull")
        XCTAssertTrue(blocked.contains("if presentationBlocked && !oldValue {\n                OpenMenus.shared.close()"))
        XCTAssertTrue(try part(of: app, from: "func applicationDidFinishLaunching(", to: "retryStartup()")
            .contains("_ = OpenMenus.shared"))
        let menus = try appSource("CopyFrostMenus")
        XCTAssertTrue(menus.contains("transforms.identifier = Self.transformMenu"))
        XCTAssertTrue(try part(of: menus, from: "func menuWillOpen(", to: "func menuDidClose(")
            .contains("if menu.identifier == Self.transformMenu { OpenMenus.shared.menuBarShowsNames = true }"))
        XCTAssertTrue(try part(of: menus, from: "func menuDidClose(", to: "private var selected")
            .contains("if menu.identifier == Self.transformMenu { OpenMenus.shared.menuBarShowsNames = false }"))
    }

    func testTheFilterSlideOffersTheActivitySetsOfTheRealCatalog() {
        let catalog = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms())
        let draft = TourDraft(snapshot: catalog.snapshot(.default), catalog: catalog, slide: .filters)
        XCTAssertEqual(draft.choice?.id, catalog.basic.id)
        XCTAssertEqual(draft.choices.map(\.id), [catalog.basic.id] + catalog.activities.map(\.id))
        XCTAssertEqual(draft.choices.count, 10)
        XCTAssertEqual(draft.preview.filters.ids.count, 12)
    }

    func testStalePinCannotRecreateADeletedCustomFilter() {
        let catalog = GuideFixture.catalog
        let live = GuideFixture.snapshot
        var stale = live
        TourChange.filters(SetupPins(ids: ["deleted-custom-filter"])).apply(to: &stale)
        XCTAssertFalse(catalog.permits(stale, over: live))
        var allowed = live
        TourChange.filters(SetupPins(ids: ["link"])).apply(to: &allowed)
        XCTAssertTrue(catalog.permits(allowed, over: live))
        var disabled = live
        disabled.transforms.ids = ["no-longer-enabled"]
        XCTAssertFalse(catalog.permits(disabled, over: live))
    }

    func testAddingALivePinPreservesExistingDisabledPinsWithoutRevivingDeletedEntries() {
        let catalog = GuideFixture.catalog
        var live = GuideFixture.snapshot
        live.transforms = .init(ids: ["paused", GuideFixture.trim], custom: ["paused", GuideFixture.trim],
                                usesCustom: true)
        var draft = SetupDraft(snapshot: live, catalog: catalog, firstRun: false)
        draft.togglePin(GuideFixture.pretty, in: .transforms, catalog: catalog)
        let proposed = draft.finished(over: live, catalog: catalog)
        XCTAssertTrue(catalog.permits(proposed, over: live))
        XCTAssertEqual(proposed.appliedSettings.activitySelections.customTransforms,
                       ["paused", GuideFixture.trim, GuideFixture.pretty])
        draft.togglePin("deleted", in: .transforms, catalog: catalog)
        XCTAssertFalse(catalog.permits(draft.finished(over: live, catalog: catalog), over: live))
    }

    func testTransformUpdatesRevokePendingCommitsAndLeaveEditorAlone() throws {
        let source = try appSource("AppDelegate+Preferences")
        let from = try XCTUnwrap(source.range(of: "func updateTransforms(")).upperBound
        let to = try XCTUnwrap(source[from...].range(of: "func restoreLayout()")).lowerBound
        let update = source[from..<to]
        let queue = try XCTUnwrap(update.range(of: "guideCapacity.deferIfWriting(value)"))
        let invalidate = try XCTUnwrap(update.range(of: "guideValidity.invalidate()"))
        XCTAssertLessThan(queue.upperBound, invalidate.lowerBound)
        let app = try appSource("CopyFrostApp")
        XCTAssertTrue(app.contains("delegate.guideCapacity.editingValue(delegate.transformConfig)"))
        XCTAssertTrue(update.contains("endContentPresentation(preservingEditor: true)"))
        XCTAssertFalse(update.contains("previewController.dismiss()"))
        let setup = try appSource("AppDelegate+Setup")
        XCTAssertTrue(setup.contains("let current = guideValidity.ticket()"))
        let begin = try XCTUnwrap(setup.range(of: "guideCapacity.begin()"))
        let write = try XCTUnwrap(setup.range(of: "store.enforceCapacity(confirming: plan, ifCurrent: allowed)"))
        XCTAssertLessThan(begin.upperBound, write.lowerBound)
        XCTAssertTrue(setup.contains("if let pending = guideCapacity.end() { updateTransforms(pending) }"))
        XCTAssertTrue(setup.contains("activityCatalog.permits"))
    }
}
#endif
