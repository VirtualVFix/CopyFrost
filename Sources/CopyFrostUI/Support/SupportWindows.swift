// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import Combine
import CopyFrostCore
import SwiftUI
import UniformTypeIdentifiers

/// Escape closes these windows through the same question as the close button and Command-W.
private final class SupportWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
}

/// Owns the Help windows: one per contact form and one for pages without an address.
@MainActor
public final class SupportWindows: NSObject, NSWindowDelegate {
    private var pageWindow: NSWindow?
    private var previousKeys: [ObjectIdentifier: () -> NSWindow?] = [:]
    private let didClose: @MainActor (NSWindow) -> Void

    public init(didClose: @escaping @MainActor (NSWindow) -> Void) {
        self.didClose = didClose
    }

    public var windows: [NSWindow] {
        let pages = [pageWindow].compactMap { $0 }
        return pages
    }

    public func show(_ page: HelpPage) {
        if let url = page.url {
            NSWorkspace.shared.open(url)
            return
        }
        let content = NSHostingController(rootView: ComingSoonView(page: page) { [weak self] in
            self?.pageWindow?.performClose(nil)
        })
        // Closing the open page first would leave no Help window for a moment, and the app would
        // give up its Dock icon and menu before the new page opens.
        if let pageWindow {
            pageWindow.contentViewController = content
            pageWindow.title = page.title
            pageWindow.makeKeyAndOrderFront(nil)
            return
        }
        let window = SupportWindow(contentViewController: content)
        window.styleMask = [.titled, .closable]
        pageWindow = window
        present(window, title: page.title)
    }

    private func present(_ window: NSWindow, title: String) {
        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = self
        let previous = NSApp.keyWindow
        previousKeys[ObjectIdentifier(window)] = { [weak previous] in previous }
        // A form sets its own size. The unpublished pages take the size of their text.
        WindowPlacement.center(window, fittingContent: window === pageWindow)
        CopyFrostAppearance.prepare(window)
        window.makeKeyAndOrderFront(nil)
    }

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        return true
    }

    public func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if pageWindow === window { pageWindow = nil }
        if let previous = previousKeys.removeValue(forKey: ObjectIdentifier(window))?(), previous.isVisible {
            previous.makeKey()
        }
        didClose(window)
    }

}
#endif
