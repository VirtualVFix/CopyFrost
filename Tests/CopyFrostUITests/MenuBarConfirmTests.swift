// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import Combine
import CopyFrostCore
import XCTest
@testable import CopyFrostUI

/// The test process gets no visible status item, so the menu opens from an ordinary window.
private final class WindowPopover: NSPopover {
    var anchor: NSView?

    override func show(relativeTo positioningRect: NSRect, of positioningView: NSView, preferredEdge: NSRectEdge) {
        guard let anchor else { return XCTFail("The popover needs an anchor") }
        super.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: preferredEdge)
    }
}

/// The question over the open menu, on a real popover and alert sheet.
@MainActor
final class MenuBarConfirmTests: XCTestCase {
    @MainActor
    private final class Log {
        var results: [Bool] = []
        var deleted: [UUID] = []
        var commands: [MenuBarController.Action] = []
    }

    private var earlierSheetHosts: Set<ObjectIdentifier> = []
    private var commands: Log?

    private var sheetHosts: [NSWindow] {
        NSApp.windows.filter { $0.attachedSheet != nil && !earlierSheetHosts.contains(ObjectIdentifier($0)) }
    }

    private var popoverClosed: Notification { Notification(name: NSPopover.didCloseNotification) }

    func testConfirmButtonReturnsTrueOnceAndDeletes() async throws {
        try await withOpenMenu { menu, rows in
            let log = Log()
            self.ask(menu, rows[0], into: log)
            let sheet = try await self.openQuestion(log)
            let remove = try XCTUnwrap(self.button(titled: "Remove", in: sheet.contentView))

            remove.performClick(nil)

            guard await reachedTestGate({ !log.results.isEmpty }) else { return }
            XCTAssertEqual(log.results, [true])
            XCTAssertEqual(log.deleted, [rows[0].id])
            _ = await reachedTestGate({ self.sheetHosts.isEmpty })
            await self.staleAgain(menu, rows)
            XCTAssertEqual(log.results, [true], "A later change answered the question again")
            XCTAssertEqual(log.deleted, [rows[0].id])
        }
    }

    func testLockRefusesThePendingQuestion() async throws {
        try await assertRefusal("lock") { menu, rows in
            self.feed(menu, rows, locked: true)
        }
    }

    func testRecordingMaskRefusesThePendingQuestion() async throws {
        try await assertRefusal("mask") { menu, rows in
            self.feed(menu, rows, masked: true)
        }
    }

    func testChangedRevisionRefusesThePendingQuestion() async throws {
        try await assertRefusal("changed revision") { menu, rows in
            let changed = self.row("north note", id: rows[0].id)
            self.feed(menu, [changed, rows[1]])
        }
    }

    func testExpiryRefusesThePendingQuestion() async throws {
        try await withOpenMenu { menu, rows in
            let log = Log()
            self.ask(menu, rows[0], into: log)
            _ = try await self.openQuestion(log)

            // Added after the sheet is up, so a slow setup cannot expire the row before it is asked about.
            let deadline = Date().addingTimeInterval(2)
            let expiring = self.row("north note", id: rows[0].id, revision: rows[0].revision, expiresAt: deadline)
            self.feed(menu, [expiring, rows[1]])
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(log.results, [], "expiry: the feed alone answered while the row was still live")

            guard await reachedTestGate({ !log.results.isEmpty }) else { return }
            XCTAssertGreaterThanOrEqual(Date(), deadline, "expiry: answered before the row expired")
            XCTAssertTrue(menu.isPopoverShown, "expiry: the menu closed, so expiry was not what answered")
            await self.expectRefused("expiry", menu, rows, log)
        }
    }

    func testPopoverCloseRefusesThePendingQuestion() async throws {
        try await withOpenMenu { menu, rows in
            let log = Log()
            self.ask(menu, rows[0], into: log)
            _ = try await self.openQuestion(log)

            menu.popoverDidClose(self.popoverClosed)

            guard await reachedTestGate({ !log.results.isEmpty }) else { return }
            await self.expectRefused("popover close", menu, rows, log)
        }
    }

    func testSecondQuestionIsRefusedAndTheFirstStaysPending() async throws {
        try await withOpenMenu { menu, rows in
            let first = Log()
            self.ask(menu, rows[0], into: first)
            let sheet = try await self.openQuestion(first)

            let sameRow = Log()
            let otherRow = Log()
            self.ask(menu, rows[0], into: sameRow)
            self.ask(menu, rows[1], into: otherRow)

            guard await reachedTestGate({ !sameRow.results.isEmpty && !otherRow.results.isEmpty }) else { return }
            XCTAssertEqual(sameRow.results, [false], "second question, same row")
            XCTAssertEqual(otherRow.results, [false], "second question, other row")
            XCTAssertEqual(first.results, [], "The second question answered the first")
            XCTAssertEqual(self.sheetHosts.count, 1)
            XCTAssertTrue(self.sheetHosts.first?.attachedSheet === sheet, "The first sheet was replaced")

            menu.popoverDidClose(self.popoverClosed)

            guard await reachedTestGate({ !first.results.isEmpty }) else { return }
            await self.expectRefused("first question", menu, rows, first)
            XCTAssertEqual(sameRow.results, [false])
            XCTAssertEqual(otherRow.results, [false])
            XCTAssertEqual(sameRow.deleted + otherRow.deleted, [])
        }
    }

    func testOnlyLockWorksBehindAnOpenDialog() async throws {
        let log = Log()
        commands = log
        defer { commands = nil }
        try await withOpenMenu { menu, rows in
            var clips: [MenuBarController.ClipAction] = []
            menu.onClipAction = { clips.append($0) }
            var notices = 0, masks = 0
            menu.onNoticeAction = { _, _ in notices += 1 }
            menu.onToggleMaskRecords = { masks += 1 }
            menu.updateState(itemCount: rows.count, paused: false, isLocked: false, recentClips: rows,
                             isMaskedForRecording: false, updateAvailable: false, maskRecords: false)
            let popover = try XCTUnwrap(menu.shownContent)
            XCTAssertFalse(popover.model.dialogOpen)
            XCTAssertEqual((menu.shownWindow as? NSPanel)?.worksWhenModal, true, "The mouse stops at the dialog")

            let dialog = NSPanel(contentRect: NSRect(x: 60, y: 60, width: 200, height: 80), styleMask: [.titled],
                                 backing: .buffered, defer: false)
            dialog.isReleasedWhenClosed = false
            let session = NSApp.beginModalSession(for: dialog)
            defer {
                NSApp.endModalSession(session)
                dialog.close()
            }
            NotificationCenter.default.post(name: NSApplication.didUpdateNotification, object: NSApp)

            let behind = try XCTUnwrap(menu.shownContent)
            XCTAssertTrue(behind.model.dialogOpen)
            // The menu drawn before the dialog opened is as dead as the one drawn after it.
            for content in [popover, behind] {
                for action in [MenuBarController.Action.togglePause, .openHistory, .openSettings, .pasteClip(rows[0].id),
                               .copyWithoutPasting(rows[0].id), .cleanUpHistory, .quit] {
                    content.onAction(action)
                    XCTAssertFalse(behind.model.permits(action), "\(action)")
                }
                content.onClipAction(.delete(rows[0].id))
                content.onClipAction(.togglePin(rows[0].id))
                content.onToggleMaskRecords()
                content.onNoticeAction(.dismiss, .screenRecordingNeeded())
            }
            XCTAssertEqual(log.commands, [])
            XCTAssertEqual(clips.count, 0)
            XCTAssertEqual([notices, masks], [0, 0])
            XCTAssertTrue(menu.isPopoverShown)

            XCTAssertTrue(behind.model.permits(.lockNow))
            behind.onAction(.lockNow)
            XCTAssertEqual(log.commands, [.lockNow])
        }
    }

    private func assertRefusal(
        _ name: String, after change: @escaping @MainActor (MenuBarController, [HistoryRow]) -> Void
    ) async throws {
        try await withOpenMenu { menu, rows in
            let log = Log()
            self.ask(menu, rows[0], into: log)
            _ = try await self.openQuestion(log)

            change(menu, rows)

            guard await reachedTestGate({ !log.results.isEmpty }) else { return }
            XCTAssertTrue(menu.isPopoverShown, "\(name): the menu closed, so \(name) was not what answered")
            await self.expectRefused(name, menu, rows, log)
        }
    }

    private func expectRefused(_ name: String, _ menu: MenuBarController, _ rows: [HistoryRow], _ log: Log) async {
        XCTAssertEqual(log.results, [false], name)
        XCTAssertEqual(log.deleted, [], name)
        _ = await reachedTestGate({ self.sheetHosts.isEmpty })
        XCTAssertTrue(sheetHosts.isEmpty, "\(name): a sheet stayed attached")
        await staleAgain(menu, rows)
        XCTAssertEqual(log.results, [false], "\(name): a later change answered again")
        XCTAssertEqual(log.deleted, [], name)
    }

    /// A second resume of the controller's continuation traps, so this fails loudly if one is possible.
    private func staleAgain(_ menu: MenuBarController, _ rows: [HistoryRow]) async {
        feed(menu, rows, locked: true)
        menu.popoverDidClose(popoverClosed)
        for _ in 0..<20 { await Task.yield() }
    }

    /// Mirrors the delete caller in AppDelegate: nothing happens unless the answer is yes.
    private func ask(_ menu: MenuBarController, _ row: HistoryRow, into log: Log) {
        guard let revision = row.revision else { return XCTFail("The synthetic row needs a revision") }
        let id = row.id
        Task { @MainActor in
            let answer = await menu.confirm(.delete, id: id, revision: revision)
            log.results.append(answer)
            guard answer else { return }
            log.deleted.append(id)
        }
    }

    private func openQuestion(_ log: Log) async throws -> NSWindow {
        _ = await reachedTestGate({ !self.sheetHosts.isEmpty || !log.results.isEmpty })
        XCTAssertEqual(log.results, [], "confirm answered without leaving a question open")
        return try XCTUnwrap(sheetHosts.first?.attachedSheet, "No confirmation sheet opened")
    }

    private func button(titled title: String, in view: NSView?) -> NSButton? {
        guard let view else { return nil }
        if let button = view as? NSButton, button.title == title { return button }
        for child in view.subviews {
            if let found = button(titled: title, in: child) { return found }
        }
        return nil
    }

    private func row(
        _ preview: String, id: UUID = UUID(), revision: UUID? = UUID(), expiresAt: Date? = nil
    ) -> HistoryRow {
        HistoryRow(id: id, primaryType: .text, sourceBundleID: "example.synthetic.notes",
                   sourceAppName: "Synthetic Notes", capturedAt: Date(), expiresAt: expiresAt, pinned: false,
                   redacted: false, byteSize: 0, preview: preview, labels: [], hasPlainText: true,
                   revision: revision)
    }

    private func feed(_ menu: MenuBarController, _ rows: [HistoryRow], locked: Bool = false, masked: Bool = false) {
        menu.updateState(itemCount: rows.count, paused: false, isLocked: locked, recentClips: rows,
                         isMaskedForRecording: masked, updateAvailable: false)
    }

    private func withOpenMenu(
        _ popover: NSPopover? = nil,
        _ body: @MainActor (MenuBarController, [HistoryRow]) async throws -> Void
    ) async throws {
        _ = NSApplication.shared
        earlierSheetHosts = Set(NSApp.windows.filter { $0.attachedSheet != nil }.map(ObjectIdentifier.init))
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let window = NSWindow(contentRect: NSRect(x: 300, y: 500, width: 200, height: 60),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.orderFrontRegardless()
        let popover = popover as? WindowPopover ?? WindowPopover()
        popover.anchor = window.contentView
        let menu = MenuBarController(
            statusItem: item, pulse: { _, _ in AnyCancellable {} }, uptime: { 0 }, reduceMotion: { true },
            frames: Empty<Void, Never>().eraseToAnyPublisher(), popover: popover,
            onAction: { [commands] action in
                guard let commands else { return XCTFail("A question must not send a menu command") }
                commands.commands.append(action)
            }
        )
        let rows = [row("north note"), row("south note")]
        do {
            feed(menu, rows)
            menu.openPopover(focusing: nil)
            guard await settles({ menu.isPopoverShown }) else {
                XCTFail("The popover did not open")
                return await shutDown(menu, item)
            }
            // Let the opening animation finish before a sheet is attached to its window.
            try await Task.sleep(for: .milliseconds(300))
            try await body(menu, rows)
        } catch {
            await shutDown(menu, item)
            throw error
        }
        await shutDown(menu, item)
    }

    /// Only a shown popover failed here: it kept its height when a text of the same views took a second line.
    func testTheOpenMenuGrowsWhenATextStartsToWrap() async throws {
        let popover = WindowPopover()
        try await withOpenMenu(popover) { menu, rows in
            // One media source is a short line under the switch. All of them, switched off, take two.
            @MainActor func show(all: Bool) async throws -> (shown: CGFloat, needed: CGFloat) {
                menu.updateState(itemCount: rows.count, paused: false, isLocked: false, recentClips: rows,
                                 isMaskedForRecording: false, captureClipboardImages: true, captureVideo: all,
                                 watchFolderVideos: all, screenshotAutoCaptureEnabled: all,
                                 watchedFolderCount: all ? 1 : 0, watchedVideoFolderCount: all ? 1 : 0,
                                 updateAvailable: false, captureMediaEnabled: !all, captureAudio: all)
                let view = try XCTUnwrap(popover.contentViewController?.view)
                try await Task.sleep(for: .milliseconds(500))
                return (view.frame.height, view.fittingSize.height)
            }
            let short = try await show(all: false)
            XCTAssertEqual(short.shown, short.needed, accuracy: 1)
            let long = try await show(all: true)
            XCTAssertGreaterThan(long.needed, short.needed + 5, "The summary did not wrap")
            XCTAssertEqual(long.shown, long.needed, accuracy: 1)
        }
    }

    private func shutDown(_ menu: MenuBarController, _ item: NSStatusItem) async {
        // A failed case can leave its question open; closing is the controller's own "no".
        if !sheetHosts.isEmpty { menu.popoverDidClose(popoverClosed) }
        _ = await settles({ self.sheetHosts.isEmpty })
        if menu.isPopoverShown {
            item.button?.performClick(nil)
            let closed = await settles({ !menu.isPopoverShown })
            if !closed { print("MenuBarConfirmTests: the popover did not close") }
        }
        NSStatusBar.system.removeStatusItem(item)
    }

    /// Unlike `reachedTestGate`, running out of time is not a failure here.
    private func settles(_ condition: @MainActor () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition() {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return true
    }
}
#endif
