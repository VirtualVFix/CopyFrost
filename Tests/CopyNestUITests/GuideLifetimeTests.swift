// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later


#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class GuideLifetimeTests: XCTestCase {
    private func appSource(_ name: String) throws -> String {
        let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CopyNestApp/" + name + ".swift")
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

    /// The status menu and the menu bar have no History model behind them, so the app closes them itself.
    func testTheAppClosesOpenMenusWhenItBlocksPresentation() throws {
        let app = try appSource("AppDelegate")
        let blocked = try part(of: app, from: "@Published var presentationBlocked", to: "@Published var historyFull")
        XCTAssertTrue(blocked.contains("if presentationBlocked && !oldValue {\n                OpenMenus.shared.close()"))
        XCTAssertTrue(try part(of: app, from: "func applicationDidFinishLaunching(", to: "retryStartup()")
            .contains("_ = OpenMenus.shared"))
        let menus = try appSource("CopyNestMenus")
        XCTAssertTrue(try part(of: menus, from: "func menuWillOpen(", to: "func menuDidClose(")
            .contains(#"if menu.title == "Transform Text" { OpenMenus.shared.menuBarShowsNames = true }"#))
        XCTAssertTrue(try part(of: menus, from: "func menuDidClose(", to: "private var selected")
            .contains(#"if menu.title == "Transform Text" { OpenMenus.shared.menuBarShowsNames = false }"#))
    }

    func testFilterSuggestionsStartWithARelevantUnpinnedExampleAndKeepAllChoices() {
        let catalog = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms())
        var current = catalog.snapshot(.default)
        let draft = TourDraft(snapshot: current, catalog: catalog, slide: .filters)
        XCTAssertEqual(draft.choice?.id, "todo")
        XCTAssertEqual(Set(draft.choices.map(\.id)), Set(catalog.filters.map(\.id)))
        current.filters.ids.append("todo")
        XCTAssertEqual(TourDraft(snapshot: current, catalog: catalog, slide: .filters).choice?.id, "prompt")
    }

    func testStalePinCannotRecreateADeletedCustomFilter() {
        let catalog = GuideFixture.catalog
        let live = GuideFixture.snapshot
        var stale = live
        TourChange.pinFilter("deleted-custom-filter").apply(to: &stale)
        XCTAssertFalse(catalog.permits(stale, over: live))
        var allowed = live
        TourChange.pinFilter("link").apply(to: &allowed)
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
        let app = try appSource("CopyNestApp")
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
