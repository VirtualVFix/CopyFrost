// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import Combine
import CopyNestCore
import SwiftUI
import UniformTypeIdentifiers

/// Escape closes these windows through the same question as the close button and Command-W.
private final class SupportWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
}

/// Owns the Help windows: one per contact form and one for pages without an address.
@MainActor
public final class SupportWindows: NSObject, NSWindowDelegate {
    private struct Open {
        let window: NSWindow
        let model: SupportFormModel
        let resizing: AnyCancellable
    }

    private var forms: [SupportForm: Open] = [:]
    private var pageWindow: NSWindow?
    private var savePanels: [SupportForm: NSSavePanel] = [:]
    private var previousKeys: [ObjectIdentifier: () -> NSWindow?] = [:]
    private let loadLog: @MainActor () async -> SupportLog?
    private let didClose: @MainActor (NSWindow) -> Void

    /// `loadLog` returns nil while the activity log must stay hidden.
    public init(loadLog: @escaping @MainActor () async -> SupportLog?,
                didClose: @escaping @MainActor (NSWindow) -> Void) {
        self.loadLog = loadLog
        self.didClose = didClose
    }

    public var windows: [NSWindow] { forms.values.map(\.window) + [pageWindow].compactMap { $0 } }

    /// The preview shows the same activity as Settings > Logs, which is hidden while locked.
    public func removeLogs() {
        for open in forms.values { open.model.removeLogs() }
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

    public func show(_ form: SupportForm) {
        if let open = forms[form] {
            open.window.makeKeyAndOrderFront(nil)
            return
        }
        let model = SupportFormModel(form: form, destination: form.destination(), environment: .current,
                                     actions: actions(for: form))
        let hosting = NSHostingController(rootView: SupportFormView(model: model) { [weak self] in
            self?.forms[form]?.window.performClose(nil)
        })
        hosting.sizingOptions = []
        let window = SupportWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .resizable]
        fit(window, form: form, phase: .edit)
        let resizing = model.$phase.dropFirst().receive(on: RunLoop.main).sink { [weak self, weak window] phase in
            if let window { self?.fit(window, form: form, phase: phase) }
        }
        forms[form] = Open(window: window, model: model, resizing: resizing)
        present(window, title: form.title)
    }

    /// Keeps the title bar in place while the short questions replace the form.
    private func fit(_ window: NSWindow, form: SupportForm, phase: SupportFormModel.Phase) {
        let width = SupportFormView.width(form)
        let available = (window.screen ?? NSScreen.main).map { $0.visibleFrame.height - 60 } ?? 640
        let height = min(SupportFormView.height(form, phase: phase), available)
        let short = phase != .edit && phase != .review
        window.contentMinSize = NSSize(width: width, height: short ? height : min(height, 340))
        window.contentMaxSize = NSSize(width: width, height: short ? height : .greatestFiniteMagnitude)
        var frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: width, height: height))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame, display: true)
    }

    private func present(_ window: NSWindow, title: String) {
        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = self
        let previous = NSApp.keyWindow
        previousKeys[ObjectIdentifier(window)] = { [weak previous] in previous }
        window.center()
        CopyFrostAppearance.prepare(window)
        window.makeKeyAndOrderFront(nil)
    }

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let open = forms.values.first(where: { $0.window === sender }) else { return true }
        return open.model.requestClose()
    }

    public func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if pageWindow === window { pageWindow = nil }
        // A closed form is forgotten, so the next report starts empty.
        for (form, open) in forms where open.window === window {
            open.model.discard()
            forms[form] = nil
        }
        if let previous = previousKeys.removeValue(forKey: ObjectIdentifier(window))?(), previous.isVisible {
            previous.makeKey()
        }
        didClose(window)
    }

    // MARK: - Hand over

    private func actions(for form: SupportForm) -> SupportActions {
        SupportActions(
            openMail: { address, report in
                guard let service = NSSharingService(named: .composeEmail) else { return false }
                service.recipients = [address]
                service.subject = report.subject
                guard service.canPerform(withItems: [report.text]) else { return false }
                service.perform(withItems: [report.text])
                return true
            },
            copy: { Self.copy($0, to: .general) },
            openPage: { NSWorkspace.shared.open($0) },
            chooseFile: { [weak self] name in
                guard let self, let window = self.forms[form]?.window else { return nil }
                let panel = NSSavePanel()
                panel.nameFieldStringValue = name
                panel.allowedContentTypes = [.plainText]
                CopyFrostAppearance.prepare(panel)
                self.savePanels[form] = panel
                defer { self.savePanels[form] = nil }
                return await panel.beginSheetModal(for: window) == .OK ? panel.url : nil
            },
            cancelChoosingFile: { [weak self] in self?.savePanels[form]?.cancel(nil) },
            write: { text, url in (try? Data(text.utf8).write(to: url, options: .atomic)) != nil },
            loadLog: loadLog
        )
    }

    /// The text can hold an email address. It is marked as transient so no clipboard history keeps it,
    /// and it stays off the other devices of this Apple account.
    static func copy(
        _ text: String, to pasteboard: NSPasteboard,
        prepare: (NSPasteboard, NSPasteboard.ContentsOptions) -> Int = { $0.prepareForNewContents(with: $1) }
    ) -> Bool {
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setString("", forType: .init(PasteboardMarker.transient.rawValue))
        if let app = Bundle.main.bundleIdentifier {
            item.setString(app, forType: .init(PasteboardMarker.source.rawValue))
        }
        let count = prepare(pasteboard, .currentHostOnly)
        return pasteboard.changeCount == count && pasteboard.writeObjects([item])
    }
}
#endif
