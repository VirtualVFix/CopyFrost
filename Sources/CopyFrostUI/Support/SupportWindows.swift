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
    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
    private struct Open {
        let window: NSWindow
        let model: SupportFormModel
        let resizing: AnyCancellable
    }

    private var forms: [SupportForm: Open] = [:]
    private var savePanels: [SupportForm: NSSavePanel] = [:]
    /// Returns nil while the activity log must stay hidden.
    public var loadLog: @MainActor () async -> SupportLog? = { nil }
    #endif
    private var pageWindow: NSWindow?
    private var previousKeys: [ObjectIdentifier: () -> NSWindow?] = [:]
    private let didClose: @MainActor (NSWindow) -> Void

    public init(didClose: @escaping @MainActor (NSWindow) -> Void) {
        self.didClose = didClose
    }

    public var windows: [NSWindow] {
        let pages = [pageWindow].compactMap { $0 }
        #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
        return forms.values.map(\.window) + pages
        #else
        return pages
        #endif
    }

    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
    /// The preview shows the app's activity, which is hidden while locked.
    public func removeLogs() {
        for open in forms.values { open.model.removeLogs() }
    }
    #endif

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

    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
    public func show(_ form: SupportForm) {
        if let open = forms[form] {
            open.window.makeKeyAndOrderFront(nil)
            return
        }
        let model = SupportFormModel(form: form, destination: form.destination(), environment: .current,
                                     actions: actions(for: form))
        let hosting = NSHostingController(rootView: SupportFormView(model: model, close: { [weak self] in
            self?.forms[form]?.window.performClose(nil)
        }, fit: { [weak self] height in
            if let window = self?.forms[form]?.window {
                self?.resize(window, width: SupportFormView.width(form), height: height)
            }
        }))
        hosting.sizingOptions = []
        let window = SupportWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .resizable]
        #if DEBUG
        addDebugMark(to: window)
        #endif
        fit(window, form: form, phase: .edit)
        let resizing = model.$phase.dropFirst().receive(on: RunLoop.main).sink { [weak self, weak window] phase in
            if let window { self?.fit(window, form: form, phase: phase) }
        }
        forms[form] = Open(window: window, model: model, resizing: resizing)
        present(window, title: form.title)
    }

    private func fit(_ window: NSWindow, form: SupportForm, phase: SupportFormModel.Phase) {
        let width = SupportFormView.width(form)
        let height = SupportFormView.height(form, phase: phase)
        let short = SupportFormView.height(form, phase: .discard)
        let fixed = phase != .edit && phase != .review
        let smallest = phase == .edit ? min(height, 340) : short
        window.contentMinSize = NSSize(width: width, height: smallest)
        window.contentMaxSize = NSSize(width: width, height: fixed ? height : .greatestFiniteMagnitude)
        // The review reports the height of its own text.
        if phase != .review { resize(window, width: width, height: height) }
    }

    /// Keeps the title bar in place while the content changes height, as far as the screen allows.
    private func resize(_ window: NSWindow, width: CGFloat, height: CGFloat) {
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame
        let titleBar = window.frameRect(forContentRect: .zero).height
        let available = visible.map { $0.height - titleBar } ?? 640
        var frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: width, height: min(height, available)))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        if let visible { frame.origin.y = max(frame.origin.y, visible.minY) }
        window.setFrame(frame, display: true)
    }

    #if DEBUG
    /// In the title bar, so the heading keeps its width.
    private func addDebugMark(to window: NSWindow) {
        let mark = NSHostingView(rootView: DebugPreviewBadge().padding(.trailing, 10))
        mark.frame.size = mark.fittingSize
        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = mark
        accessory.layoutAttribute = .trailing
        window.addTitlebarAccessoryViewController(accessory)
    }
    #endif
    #endif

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
        #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
        if let open = forms.values.first(where: { $0.window === sender }) { return open.model.requestClose() }
        #endif
        return true
    }

    public func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if pageWindow === window { pageWindow = nil }
        #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
        // A closed form is forgotten, so the next report starts empty.
        for (form, open) in forms where open.window === window {
            open.model.discard()
            forms[form] = nil
        }
        #endif
        if let previous = previousKeys.removeValue(forKey: ObjectIdentifier(window))?(), previous.isVisible {
            previous.makeKey()
        }
        didClose(window)
    }

    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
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
    #endif
}
#endif
