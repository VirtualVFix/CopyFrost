// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit

/// An open menu is its own window, so it keeps app, filter and transform names on screen after the rows
/// behind it are masked. Every open menu is remembered here, whoever opened it, and closed when names must go.
@MainActor
public final class OpenMenus: NSObject {
    public static let shared = OpenMenus()

    private struct Entry {
        weak var menu: NSMenu?
        weak var window: NSWindow?
    }

    private var open: [Entry] = []
    /// The menu bar shows only commands, except while a submenu with the user's own names is open.
    public var menuBarShowsNames = false

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(began), name: NSMenu.didBeginTrackingNotification, object: nil)
        center.addObserver(self, selector: #selector(ended), name: NSMenu.didEndTrackingNotification, object: nil)
    }

    /// Opens a menu on the next run loop turn. From a main queue block or a main actor task the menu would hold up
    /// that queue until it closes, and with it whatever asks for the menu to close.
    static func present(_ open: @escaping @MainActor @Sendable () -> Void) {
        RunLoop.main.perform { MainActor.assumeIsolated { open() } }
    }

    @objc private func began(_ note: Notification) {
        guard let menu = note.object as? NSMenu else { return }
        add(menu, from: NSApp.currentEvent?.window ?? NSApp.keyWindow)
    }

    @objc private func ended(_ note: Notification) {
        let menu = note.object as? NSMenu
        open.removeAll { $0.menu == nil || $0.menu === menu }
    }

    func add(_ menu: NSMenu, from window: NSWindow?) {
        open.append(Entry(menu: menu, window: window))
    }

    /// Masking and locking close every menu.
    public func close() { close(open) }

    /// Hiding a window leaves the menus of other windows open: clicking a menu in Settings is what hides History.
    func close(from panel: NSWindow) {
        close(open.filter { $0.window == nil || PanelWindow.keyWindowBelongsToPanel($0.window, panel: panel) })
    }

    private func close(_ entries: [Entry]) {
        for menu in entries.compactMap(\.menu) where menu !== NSApp.mainMenu || menuBarShowsNames {
            menu.cancelTrackingWithoutAnimation()
        }
    }
}
#endif
