// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// Follows one tracked menu. AppKit blocks inside `popUp`, so everything here runs from common mode timers.
@MainActor
private final class MenuWatch: NSObject {
    private(set) var titles: [String] = []
    /// The menu was still open long after the event and had to be closed by the test.
    private(set) var outlived = false
    private weak var menu: NSMenu?
    private var timers: [Timer] = []
    private let event: @MainActor () -> Void

    init(event: @escaping @MainActor () -> Void) {
        self.event = event
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(began), name: NSMenu.didBeginTrackingNotification, object: nil)
        center.addObserver(self, selector: #selector(ended), name: NSMenu.didEndTrackingNotification, object: nil)
    }

    @objc private func began(_ note: Notification) {
        menu = note.object as? NSMenu
        titles = menu?.items.flatMap { [$0.title] + ($0.submenu?.items.map(\.title) ?? []) } ?? []
        after(0.5, event)
        after(4) { [weak self] in
            self?.outlived = true
            self?.menu?.cancelTracking()
        }
    }

    @objc private func ended(_ note: Notification) {
        timers.forEach { $0.invalidate() }
        timers = []
    }

    private func after(_ seconds: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        let timer = Timer(timeInterval: seconds, repeats: false) { _ in MainActor.assumeIsolated { action() } }
        RunLoop.main.add(timer, forMode: .common)
        timers.append(timer)
    }
}

/// A menu is its own window and keeps its names on screen, whatever happens to the rows behind it.
@MainActor
final class OpenMenuPrivacyTests: XCTestCase {
    private func history() async throws -> (HistoryPanelViewModel, PanelWindow) {
        _ = NSApplication.shared
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: .default)
        model.requestOpen()
        await model.reload()
        let panel = PanelWindow(rootView: HistoryPanelView(viewModel: model))
        panel.onHide = { [weak model] in model?.panelDidHide() }
        panel.setContentSize(NSSize(width: 720, height: 560))
        panel.makeKeyAndOrderFront(nil)
        return (model, panel)
    }

    /// Opens the More menu of a row the way the keyboard does and returns once it has closed.
    private func openRowMenu(in panel: PanelWindow, while event: @escaping @MainActor () -> Void) async -> MenuWatch {
        let row = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: "com.example.synthetic",
                             sourceAppName: "Synthetic app", capturedAt: Date(), expiresAt: nil, pinned: false,
                             redacted: false, byteSize: 10, preview: "Synthetic", labels: [], hasPlainText: true,
                             revision: UUID())
        let watch = MenuWatch(event: event)
        await withCheckedContinuation { closed in
            OpenMenus.present {
                RowMenuPresenter.popUp(
                    sections: RowMenuModel.sections(for: row, isLocked: false,
                                                    transforms: TransformConfig.empty.availableTransforms()),
                    at: nil, in: panel, onAction: { _ in }
                )
                closed.resume()
            }
        }
        return watch
    }

    func testMaskingLockingOrHidingClosesAnOpenMenu() async throws {
        for name in ["mask", "lock", "hide"] {
            let (model, panel) = try await history()
            defer { panel.close() }
            let watch = await openRowMenu(in: panel) {
                switch name {
                case "mask": model.isMaskedForRecording = true
                case "lock": model.setLocked(true)
                default: panel.hide()
                }
            }
            XCTAssertTrue(watch.titles.contains { $0.contains("Synthetic app") }, "\(name): \(watch.titles)")
            XCTAssertFalse(watch.outlived, "\(name): the menu must not keep names on screen")
        }
    }

    func testTheMenuBarStaysOpenUnlessItListsNames() {
        _ = NSApplication.shared
        let before = NSApp.mainMenu
        defer { NSApp.mainMenu = before }
        let bar = RecordedMenu(), row = RecordedMenu()
        NSApp.mainMenu = bar
        let menus = OpenMenus()
        menus.add(bar, from: nil)
        menus.add(row, from: nil)
        menus.close()
        XCTAssertEqual([bar.closed, row.closed], [0, 1])
        menus.menuBarShowsNames = true
        menus.close()
        XCTAssertEqual([bar.closed, row.closed], [1, 2])
    }

    func testHidingHistoryLeavesTheMenusOfOtherWindowsOpen() {
        _ = NSApplication.shared
        let panel = NSWindow(), popover = NSWindow(), settings = NSWindow()
        for window in [panel, popover, settings] { window.isReleasedWhenClosed = false }
        panel.addChildWindow(popover, ordered: .above)
        let menus = OpenMenus()
        let own = RecordedMenu(), nested = RecordedMenu(), other = RecordedMenu(), unknown = RecordedMenu()
        for (menu, window) in [(own, panel), (nested, popover), (other, settings), (unknown, nil)] {
            menus.add(menu, from: window)
        }
        menus.close(from: panel)
        XCTAssertEqual([own, nested, other, unknown].map(\.closed), [1, 1, 0, 1])
        menus.close()
        XCTAssertEqual(other.closed, 1, "Masking and locking close every menu")
        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: other)
        menus.close()
        XCTAssertEqual(other.closed, 1, "A closed menu is forgotten")
        popover.close()
        panel.close()
    }

    func testARecordingIsNoticedWhileAMenuIsOpen() async throws {
        let (model, panel) = try await history()
        defer { panel.close() }
        var recording = false
        var polls = 0
        let detector = ScreenRecordingDetector(preflight: { true }, request: { true }, windowListProvider: {
            polls += 1
            return recording ? [[kCGWindowSharingState as String: 1, kCGWindowOwnerName as String: "OBS Studio"]] : []
        })
        let mask = detector.$isRecording.removeDuplicates().sink { model.isMaskedForRecording = $0 }
        defer { mask.cancel(); detector.stop() }
        XCTAssertTrue(detector.start(interval: 0.2))
        polls = 0
        let watch = await openRowMenu(in: panel) { recording = true }
        XCTAssertFalse(watch.titles.isEmpty)
        XCTAssertGreaterThan(polls, 0, "The detector must keep looking while a menu is open")
        XCTAssertFalse(watch.outlived, "A detected recording must close the menu")
        XCTAssertTrue(model.isMaskedForRecording)
    }

    /// The screen lock arrives as a distributed notification.
    func testAScreenLockIsHeardWhileAMenuIsOpen() async throws {
        let (model, panel) = try await history()
        defer { panel.close() }
        let name = Notification.Name("ai.copyfrost.tests.lock." + UUID().uuidString)
        let listener = LockListener { model.setLocked(true) }
        let center = DistributedNotificationCenter.default()
        center.addObserver(listener, selector: #selector(LockListener.locked), name: name, object: nil)
        defer { center.removeObserver(listener) }
        let watch = await openRowMenu(in: panel) {
            center.postNotificationName(name, object: nil, userInfo: nil, deliverImmediately: true)
        }
        XCTAssertFalse(watch.titles.isEmpty)
        XCTAssertTrue(model.isLocked, "The lock must arrive while the menu is open")
        XCTAssertFalse(watch.outlived, "A lock must close the menu")
    }
}

private final class RecordedMenu: NSMenu {
    private(set) var closed = 0
    override func cancelTrackingWithoutAnimation() { closed += 1 }
}

@MainActor
private final class LockListener: NSObject {
    private let action: () -> Void
    init(action: @escaping () -> Void) { self.action = action }
    @objc func locked() { action() }
}
#endif
