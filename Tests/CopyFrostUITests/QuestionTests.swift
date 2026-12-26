// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// Every question in the app: the standard alert, Cancel first and by default, a red removing button.
@MainActor
final class QuestionTests: XCTestCase {
    @MainActor
    private final class Model: ObservableObject {
        @Published var asking = false
        @Published var editing = false
        @Published var showing = true
        var confirms = 0
    }

    private struct Host: View {
        @ObservedObject var model: Model

        var body: some View {
            Color.clear.frame(width: 320, height: 220)
                .sheet(isPresented: $model.editing) { Color.clear.frame(width: 200, height: 100) }
                .question(isPresented: $model.asking, ask: {
                    NSAlert.question("Remove this filter?", "Synthetic text", choices: ["Remove"], removing: "Remove")
                }, onConfirm: { model.confirms += 1 })
        }
    }

    /// The asking view can go while the other sheet, which belongs to a view that stays, is up.
    private struct RemovableHost: View {
        @ObservedObject var model: Model

        var body: some View {
            ZStack {
                if model.showing {
                    Color.clear
                        .question(isPresented: $model.asking, ask: {
                            NSAlert.question("Remove this filter?", "Synthetic text", choices: ["Remove"],
                                             removing: "Remove")
                        }, onConfirm: { model.confirms += 1 })
                }
            }
            .frame(width: 320, height: 220)
            .sheet(isPresented: $model.editing) { Color.clear.frame(width: 200, height: 100) }
        }
    }

    @MainActor
    private final class SettingsLock: ObservableObject {
        @Published var blocked = false
        @Published var settings = AppSettings.default
        var configure: @MainActor (SettingsView) -> SettingsView = { $0 }
    }

    private struct LockableSettings: View {
        @ObservedObject var lock: SettingsLock
        let defaults: UserDefaults

        var body: some View {
            lock.configure(SettingsView(settings: $lock.settings, recordingAccessGranted: { false },
                                        contentBlocked: lock.blocked))
                .defaultAppStorage(defaults)
        }
    }

    private struct DiscardHost: View {
        @ObservedObject var controller: PreviewController
        let onConfirm: () -> Void

        var body: some View {
            Color.clear.frame(width: 320, height: 220)
                .question(isPresented: $controller.confirmDiscard,
                          while: controller.$confirmDiscard.eraseToAnyPublisher(), ask: {
                    NSAlert.question("Discard unsaved changes?", "Synthetic text", cancel: "Keep editing",
                                     choices: ["Discard changes"], removing: "Discard changes")
                }, onConfirm: onConfirm)
        }
    }

    private var priorPolicy = NSApplication.ActivationPolicy.accessory
    private let keys = ["Return", "Escape"]

    override func setUp() async throws {
        priorPolicy = NSApplication.shared.activationPolicy()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        ScreenCaptureExclusion.configure(for: AppSettings.default.recordingMode)
        XCTAssertFalse(ScreenCapturePolicy.allowsCaptureOfProtectedWindows, "the debug opt-in would hide a failure")
    }

    override func tearDown() async throws {
        NSApp.setActivationPolicy(priorPolicy)
    }

    // MARK: - Builder

    func testTheBuilderPutsCancelFirstAsTheDefaultAndMarksOnlyTheRemovingButton() {
        let cases: [(alert: NSAlert, titles: [String], removing: String?)] = [
            (NSAlert.question("Restore default shortcuts?", "Synthetic text", choices: ["Restore"]),
             ["Cancel", "Restore"], nil),
            (NSAlert.question("Discard unsaved changes?", "Synthetic text", cancel: "Keep editing",
                              choices: ["Discard changes"], removing: "Discard changes"),
             ["Keep editing", "Discard changes"], "Discard changes"),
            (NSAlert.question("Replace the file?", "Synthetic text", choices: ["Keep Both", "Replace"],
                              removing: "Replace"),
             ["Cancel", "Keep Both", "Replace"], "Replace"),
            (NSAlert.question("Nothing to decide", "Synthetic text", cancel: "OK", choices: []), ["OK"], nil)
        ]
        for (alert, titles, removing) in cases {
            let name = titles.joined(separator: " / ")
            XCTAssertEqual(alert.buttons.map(\.title), titles)
            XCTAssertEqual(alert.informativeText, "Synthetic text", name)
            XCTAssertEqual(alert.buttons.map { $0.keyEquivalent == "\r" }, titles.indices.map { $0 == 0 },
                           "\(name): only the first button is the default")
            XCTAssertEqual(alert.buttons.map(\.hasDestructiveAction), titles.map { $0 == removing },
                           "\(name): only the removing button is red")
            XCTAssertEqual(alert.window.sharingType, NSWindow.SharingType.none, "\(name): left out of recordings")
        }
    }

    // MARK: - QuestionSheet

    func testReturnAndEscapeCancelAndTheSecondButtonConfirms() async throws {
        for cancel in ["Cancel", "Keep editing"] {
            for key in keys {
                let window = shownWindow(Color.clear.frame(width: 320, height: 220))
                defer { end(window) }
                let presenter = QuestionSheet()
                var answers: [Bool] = []
                presenter.show(question(cancel: cancel), over: window) { answers.append($0) }
                let sheet = try await attachedSheet(of: window)
                try press(key, on: cancel, in: sheet)
                _ = await eventually { !answers.isEmpty && window.attachedSheet == nil }
                try await Task.sleep(for: .milliseconds(200))
                XCTAssertEqual(answers, [false], "\(key) on \(cancel) must answer false once")
                XCTAssertNil(window.attachedSheet, "\(key) on \(cancel) must close the sheet")
                withExtendedLifetime(presenter) {}
            }
        }

        let window = shownWindow(Color.clear.frame(width: 320, height: 220))
        defer { end(window) }
        let presenter = QuestionSheet()
        let alert = question()
        var answers: [Bool] = []
        presenter.show(alert, over: window) { answers.append($0) }
        _ = try await attachedSheet(of: window)
        alert.buttons[1].performClick(nil)
        _ = await eventually { !answers.isEmpty && window.attachedSheet == nil }
        XCTAssertEqual(answers, [true])
        XCTAssertNil(window.attachedSheet)
        withExtendedLifetime(presenter) {}
    }

    func testTheSheetClosesWithoutAnAnswerWhenItsSubjectGoesOrOnClose() async throws {
        for ending in ["publisher", "close()"] {
            let window = shownWindow(Color.clear.frame(width: 320, height: 220))
            defer { end(window) }
            let presenter = QuestionSheet()
            let open = CurrentValueSubject<Bool, Never>(true)
            var answers: [Bool] = []
            presenter.show(question(), over: window, while: open.eraseToAnyPublisher()) { answers.append($0) }
            _ = try await attachedSheet(of: window)
            open.send(true)
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertNotNil(window.attachedSheet, "\(ending): still open while its subject is")

            if ending == "publisher" { open.send(false) } else { presenter.close() }

            let closed = await eventually { window.attachedSheet == nil }
            XCTAssertTrue(closed, "\(ending) did not close the sheet")
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertEqual(answers, [], "\(ending) must not answer")
            withExtendedLifetime(presenter) {}
        }
    }

    func testTheSheetClosesWhenTheEditorNoLongerAsksToDiscard() async throws {
        let window = shownWindow(Color.clear.frame(width: 320, height: 220))
        defer { end(window) }
        let controller = PreviewController()
        controller.confirmDiscard = true
        let presenter = QuestionSheet()
        var answers: [Bool] = []
        presenter.show(question(cancel: "Keep editing"), over: window,
                       while: controller.$confirmDiscard.eraseToAnyPublisher()) { answers.append($0) }
        _ = try await attachedSheet(of: window)

        controller.dismiss()

        let closed = await eventually { window.attachedSheet == nil }
        XCTAssertTrue(closed, "the sheet stayed after the draft was dropped")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(answers, [])
        withExtendedLifetime(presenter) {}
    }

    // MARK: - View modifier

    func testTheModifierCancelsOnReturnAndEscapeAndConfirmsOnTheSecondButton() async throws {
        let model = Model()
        let window = shownWindow(Host(model: model))
        defer { end(window) }
        try await Task.sleep(for: .milliseconds(400))
        for key in keys {
            model.asking = true
            let sheet = try await attachedSheet(of: window)
            try press(key, in: sheet)
            let ended = await eventually { !model.asking && window.attachedSheet == nil }
            XCTAssertTrue(ended, "\(key) must close the sheet and reset the binding")
            XCTAssertEqual(model.confirms, 0, "\(key) must not confirm")
            guard ended else { return }
            // Asked again in the same update, SwiftUI would see no change.
            try await Task.sleep(for: .milliseconds(200))
        }
        model.asking = true
        let sheet = try await attachedSheet(of: window)
        try XCTUnwrap(button("Remove", in: sheet)).performClick(nil)
        let ended = await eventually { !model.asking && window.attachedSheet == nil }
        XCTAssertTrue(ended, "Remove must close the sheet and reset the binding")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(model.confirms, 1)
    }

    func testResettingTheBindingClosesTheQuestionWithoutConfirming() async throws {
        let model = Model()
        let window = shownWindow(Host(model: model))
        defer { end(window) }
        try await Task.sleep(for: .milliseconds(400))
        model.asking = true
        _ = try await attachedSheet(of: window)

        model.asking = false

        let closed = await eventually { window.attachedSheet == nil }
        XCTAssertTrue(closed, "the sheet outlived its binding")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(model.confirms, 0)
    }

    func testAQuestionAskedUnderAnotherSheetAppearsAfterIt() async throws {
        // Settings removes a filter while its editor sheet closes, in one turn or a little later.
        for sameTurn in [false, true] {
            let model = Model()
            let window = shownWindow(Host(model: model))
            defer { end(window) }
            try await Task.sleep(for: .milliseconds(400))
            model.editing = true
            let editor = try await attachedSheet(of: window)

            model.asking = true
            if !sameTurn { try await Task.sleep(for: .milliseconds(300)) }
            model.editing = false

            let asked = await eventually {
                window.attachedSheet !== editor && self.button("Remove", in: window.attachedSheet) != nil
            }
            XCTAssertTrue(asked, "no question after the editor closed (same turn: \(sameTurn))")
            XCTAssertTrue(model.asking, "the question was dropped (same turn: \(sameTurn))")
            XCTAssertEqual(model.confirms, 0)
        }
    }

    func testRemovingTheAskingViewClosesItsQuestionWithoutConfirming() async throws {
        for removal in ["condition", "root view"] {
            let model = Model()
            let window = shownWindow(RemovableHost(model: model))
            defer { end(window) }
            try await Task.sleep(for: .milliseconds(400))
            model.asking = true
            _ = try await attachedSheet(of: window)

            if removal == "condition" {
                model.showing = false
            } else {
                window.contentViewController = NSHostingController(rootView: Color.clear.frame(width: 320, height: 220))
            }

            _ = await eventually { window.attachedSheet == nil && !model.asking }
            XCTAssertNil(window.attachedSheet, "\(removal): the question stayed open")
            XCTAssertFalse(model.asking, "\(removal): the binding stayed true")
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertEqual(model.confirms, 0, "\(removal) must not confirm")
        }
    }

    func testAViewShownAgainForgetsItsQuestionAndCanAskAgain() async throws {
        let model = Model()
        let window = shownWindow(RemovableHost(model: model))
        defer { end(window) }
        try await Task.sleep(for: .milliseconds(400))
        model.asking = true
        _ = try await attachedSheet(of: window)
        model.showing = false
        let closed = await eventually { window.attachedSheet == nil && !model.asking }
        XCTAssertTrue(closed, "the question outlived its view")
        guard closed else { return }

        model.showing = true
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertNil(window.attachedSheet, "the old question came back")
        XCTAssertFalse(model.asking)

        model.asking = true
        let sheet = try await attachedSheet(of: window)
        try XCTUnwrap(button("Remove", in: sheet)).performClick(nil)
        let ended = await eventually { !model.asking && window.attachedSheet == nil }
        XCTAssertTrue(ended, "Remove must close the sheet and reset the binding")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(model.confirms, 1)
    }

    func testAQuestionTakenBackWhileItWaitsBehindASheetNeverAppears() async throws {
        for takenBack in ["binding", "view removed"] {
            let model = Model()
            let window = shownWindow(RemovableHost(model: model))
            defer { end(window) }
            try await Task.sleep(for: .milliseconds(400))
            model.editing = true
            let editor = try await attachedSheet(of: window)
            model.asking = true
            try await Task.sleep(for: .milliseconds(300))

            if takenBack == "binding" { model.asking = false } else { model.showing = false }

            let reset = await eventually { !model.asking }
            XCTAssertTrue(reset, "\(takenBack): the binding stayed true")
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertIdentical(window.attachedSheet, editor, "\(takenBack): the other sheet must stay")

            model.editing = false

            let left = await eventually { window.attachedSheet !== editor }
            XCTAssertTrue(left, "\(takenBack): the other sheet did not close")
            try await Task.sleep(for: .milliseconds(500))
            XCTAssertNil(window.attachedSheet, "\(takenBack): the question appeared after the other sheet")
            XCTAssertFalse(model.asking, takenBack)
            XCTAssertEqual(model.confirms, 0, takenBack)
        }
    }

    #if COPYFROST_LOGS
    func testLockingSettingsClosesTheClearLogQuestionAndKeepsTheLog() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let log = LogStore(dbQueue: store.dbQueue, policy: .debug)
        await log.append(LogEntry(timestamp: Date(), level: .info, category: "test",
                                  source: .app, message: "Synthetic activity"))
        let logs = LogsViewModel(store: log, policy: .debug)
        let lock = SettingsLock()
        lock.configure = { $0.logs { logs } }
        let (window, close) = try shownSettings(.logs, lock: lock)
        defer { close() }
        let loaded = await eventually { logs.entries.count == 1 && !logs.isLoading }
        XCTAssertTrue(loaded, "Logs did not load")
        // The button stays disabled until the view has drawn the loaded entries.
        try await Task.sleep(for: .milliseconds(400))
        let pressed = await eventually { self.pressControl("logs.clear", in: window) }
        XCTAssertTrue(pressed, "Clear All was not found")
        let sheet = try await attachedSheet(of: window)
        XCTAssertTrue(shows("Clear the activity log?", in: sheet))

        lock.blocked = true

        let closed = await eventually { window.attachedSheet == nil }
        XCTAssertTrue(closed, "the question stayed over hidden Logs")
        try await Task.sleep(for: .milliseconds(200))
        await logs.loadTask?.value
        let kept = await log.recent(limit: 10, source: nil, minLevel: nil)
        XCTAssertEqual(kept.count, 1, "the log was cleared")
    }
    #endif

    func testLockingSettingsClosesTheRemoveFilterQuestionAndKeepsTheFilter() async throws {
        let filter = ActivityFilterRule(id: "user-1", name: "Synthetic filter",
                                        conditions: [.init(.text, "synthetic")])
        let lock = SettingsLock()
        lock.settings.customHistoryFilters = [filter]
        let (window, close) = try shownSettings(.filters, lock: lock)
        defer { close() }

        // The list is lazy and has a fixed height, so only a search brings its last row into view.
        var found: NSTextField?
        _ = await eventually {
            let fields: [NSTextField] = descendants(of: window.contentView)
            found = fields.first { $0.isEditable && $0.accessibilityIdentifier() != "settings.search" }
            return found != nil
        }
        let search = try XCTUnwrap(found, "The filter search was not found")
        XCTAssertTrue(window.makeFirstResponder(search))
        let typing = try XCTUnwrap(search.currentEditor() as? NSTextView)
        typing.insertText(filter.name, replacementRange: typing.selectedRange())

        let opened = await eventually { self.pressControl("activity.filters.edit.user-1", in: window) }
        XCTAssertTrue(opened, "the edit button was not found")
        let editor = try await attachedSheet(of: window)
        let removed = await eventually { self.pressControl("filter.editor.remove", in: editor) }
        XCTAssertTrue(removed, "Remove filter was not found")
        let asked = await eventually {
            window.attachedSheet !== editor && self.shows("Remove this filter?", in: window.attachedSheet)
        }
        XCTAssertTrue(asked, "no question after the editor closed")
        guard asked else { return }
        try await Task.sleep(for: .milliseconds(200))

        lock.blocked = true

        let closed = await eventually { window.attachedSheet == nil }
        XCTAssertTrue(closed, "the question stayed over hidden Filters")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(lock.settings.customHistoryFilters, [filter], "the filter was removed")
    }

    func testAHiddenPanelTakesItsDiscardQuestionWithIt() async throws {
        for order in ["dismiss first", "order out first"] {
            let controller = PreviewController()
            var confirms = 0
            var sent = 0
            let counting = controller.$confirmDiscard.sink { _ in sent += 1 }
            defer { counting.cancel() }
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 220),
                                styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.contentViewController = NSHostingController(
                rootView: DiscardHost(controller: controller, onConfirm: { confirms += 1 }))
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.makeKeyAndOrderFront(nil)
            defer { end(panel) }
            try await Task.sleep(for: .milliseconds(400))
            controller.confirmDiscard = true
            let sheet = try await attachedSheet(of: panel)

            if order == "dismiss first" {
                controller.dismiss()
                panel.orderOut(nil)
            } else {
                panel.orderOut(nil)
                controller.dismiss()
            }

            let closed = await eventually { panel.attachedSheet == nil && !sheet.isVisible }
            XCTAssertTrue(closed, "\(order): the sheet stayed")
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertEqual(confirms, 0, order)
            XCTAssertFalse(controller.confirmDiscard, order)
            // Initial, asked and dropped, with room for a repeated reset but not for a loop.
            XCTAssertLessThanOrEqual(sent, 5, "\(order): the binding keeps changing")
        }
    }

    // MARK: - No other kind of question

    func testEveryQuestionIsTheStandardAlert() throws {
        // One-button messages too: only the builder sets the themed icon and leaves the window out of recordings.
        let forbidden = #"\bNSAlert\(\)|\.confirmationDialog\(|\.alert\((?!\s*over:)"#
        for line in ["let a = NSAlert()", ".confirmationDialog(title, isPresented: $b) {}",
                     ".alert(title, isPresented: $b) {}"] {
            XCTAssertEqual(SwiftSources.matches(forbidden, in: line).count, 1, "the scan misses \(line)")
        }
        XCTAssertEqual(SwiftSources.matches(forbidden, in: "question.alert(over: window)").count, 0)

        let sources = try SwiftSources.files(in: "Sources")
            .merging(SwiftSources.files(in: "UITestHost")) { first, _ in first }
        XCTAssertGreaterThan(sources.count, 50)
        var offences: [String] = []
        for (path, source) in sources where path != "Sources/CopyFrostUI/Components/Question.swift" {
            for match in SwiftSources.matches(forbidden, in: source) {
                let line = (source as NSString).substring(to: match.location).filter(\.isNewline).count + 1
                offences.append("\(path):\(line)")
            }
        }
        XCTAssertTrue(offences.isEmpty, "Ask with NSAlert.question:\n" + offences.sorted().joined(separator: "\n"))
    }

    // MARK: - Helpers

    private func question(cancel: String = "Cancel") -> NSAlert {
        NSAlert.question("Remove this item?", "Synthetic text", cancel: cancel, choices: ["Remove"], removing: "Remove")
    }

    /// The real Settings on one section. Call `close` when done with the window.
    private func shownSettings(_ section: SettingsSection, lock: SettingsLock) throws
        -> (window: NSWindow, close: @MainActor () -> Void) {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(section.rawValue, forKey: SettingsSection.selectionDefaultsKey)
        // SwiftUI builds its accessibility tree only once a client asks for it.
        let enhanced = NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")
        NSApp.accessibilitySetValue(true, forAttribute: enhanced)
        let window = shownWindow(LockableSettings(lock: lock, defaults: defaults))
        window.setContentSize(NSSize(width: 908, height: 616))
        return (window, {
            self.end(window)
            NSApp.accessibilitySetValue(false, forAttribute: enhanced)
            defaults.removePersistentDomain(forName: suite)
        })
    }

    private func shows(_ text: String, in window: NSWindow?) -> Bool {
        let texts: [NSTextField] = descendants(of: window?.contentView)
        return texts.contains { $0.stringValue == text }
    }

    private func shownWindow<V: View>(_ view: V) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled]
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        return window
    }

    /// A failed case can leave a sheet open, and a second one queued behind it.
    private func end(_ window: NSWindow) {
        for _ in 0..<3 {
            guard let sheet = window.attachedSheet else { break }
            window.endSheet(sheet)
            sheet.orderOut(nil)
        }
        window.close()
    }

    private func attachedSheet(of window: NSWindow, file: StaticString = #filePath,
                               line: UInt = #line) async throws -> NSWindow {
        _ = await eventually { window.attachedSheet != nil }
        let sheet = try XCTUnwrap(window.attachedSheet, "The question did not open", file: file, line: line)
        // The sheet takes keys once it has slid in.
        try await Task.sleep(for: .milliseconds(200))
        return sheet
    }

    /// SwiftUI draws its own buttons, so they are pressed through accessibility, as `FixtureSteps` does.
    private func pressControl(_ identifier: String, in window: NSWindow) -> Bool {
        var queue: [AnyObject] = [window]
        var next = 0
        while next < queue.count && next < 4_000 {
            let element = unsafeBitCast(queue[next], to: AccessibleElement.self)
            next += 1
            if element.accessibilityIdentifier?() == identifier, element.accessibilityPerformPress?() == true {
                return true
            }
            queue += (element.accessibilityChildren?() ?? nil)?.map { $0 as AnyObject } ?? []
        }
        return false
    }

    private func button(_ title: String, in window: NSWindow?) -> NSButton? {
        let buttons: [NSButton] = descendants(of: window?.contentView)
        return buttons.first { $0.title == title }
    }

    /// Return is not sent as an event: the XCTest process never becomes active, so AppKit clears Cancel's key while
    /// the sheet is open and keeps only its default cell, which is what Return clicks.
    private func press(_ key: String, on cancel: String = "Cancel", in sheet: NSWindow) throws {
        if key == "Return" {
            let first = try XCTUnwrap(button(cancel, in: sheet))
            XCTAssertIdentical(sheet.defaultButtonCell, first.cell, "Return must press \(cancel)")
            sheet.defaultButtonCell?.performClick(nil)
        } else {
            let escape = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: sheet.windowNumber, context: nil, characters: "\u{1b}",
                charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
            _ = sheet.performKeyEquivalent(with: escape)
        }
    }
}

@objc private protocol AccessibleElement {
    @objc optional func accessibilityChildren() -> [Any]?
    @objc optional func accessibilityIdentifier() -> String?
    @objc optional func accessibilityPerformPress() -> Bool
}

@MainActor
func descendants<T: NSView>(of view: NSView?) -> [T] {
    guard let view else { return [] }
    return ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { descendants(of: $0) as [T] }
}

/// Unlike `reachedTestGate`, running out of time only returns false, so the caller can name what is missing.
@MainActor
func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(3)
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return true
}

/// The package tests read the app and the test host as text, without comments and string contents.
enum SwiftSources {
    static func files(in folder: String) throws -> [String: String] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let paths = try FileManager.default.subpathsOfDirectory(atPath: root.appendingPathComponent(folder).path)
        return try Dictionary(uniqueKeysWithValues: paths.filter { $0.hasSuffix(".swift") }.map {
            let path = folder + "/" + $0
            return (path, code(try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)))
        })
    }

    /// Line numbers stay.
    static func code(_ source: String) -> String {
        let skipped = #"""
        "{3}[\s\S]*?"{3}|#+"[^\n]*?"#+|"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*[\s\S]*?\*/
        """#
        let text = NSMutableString(string: source)
        for match in matches(skipped, in: source).reversed() {
            text.replaceCharacters(in: match, with: " " + text.substring(with: match).filter(\.isNewline))
        }
        return text as String
    }

    static func matches(_ pattern: String, in text: String) -> [NSRange] {
        // The patterns are literals in these tests.
        let regex = try! NSRegularExpression(pattern: pattern)
        return regex.matches(in: text, range: NSRange(location: 0, length: text.utf16.count)).map(\.range)
    }
}
#endif
