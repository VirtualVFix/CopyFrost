// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import SwiftUI

public extension NSAlert {
    /// One question or message in the standard Mac alert. Cancel comes first and takes Return and Escape, so
    /// only a chosen button changes anything. The first choice answers `.alertSecondButtonReturn`.
    static func question(_ title: String, _ text: String, cancel: String = String(localized: "Cancel"),
                         choices: [String], removing: String? = nil) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        // Without this the alert draws the icon of the bundle, which does not follow the theme.
        // Left to scale the large artwork itself, it draws jagged edges.
        if let icon = NSApp.applicationIconImage {
            alert.icon = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { frame in
                NSGraphicsContext.current?.imageInterpolation = .high
                icon.draw(in: frame)
                return true
            }
        }
        let keep = alert.addButton(withTitle: cancel)
        keep.keyEquivalent = "\r"
        for choice in choices {
            alert.addButton(withTitle: choice).hasDestructiveAction = choice == removing
        }
        alert.window.contentView?.addSubview(EscapeKey(keep))
        CopyFrostAppearance.prepare(alert.window)
        return alert
    }
}

/// A button has one key. AppKit gives Cancel only Escape, so with Return on the button this view takes Escape.
private final class EscapeKey: NSView {
    private weak var button: NSButton?

    init(_ button: NSButton) {
        self.button = button
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.charactersIgnoringModifiers == "\u{1b}", let button else { return super.performKeyEquivalent(with: event) }
        button.performClick(nil)
        return true
    }
}

/// Shows one question over a window until it is answered, closed, or `open` turns false.
@MainActor
final class QuestionSheet {
    private var alert: NSAlert?
    private weak var parent: NSWindow?
    private var watch: AnyCancellable?

    func show(_ question: NSAlert, over window: NSWindow, while open: AnyPublisher<Bool, Never>? = nil,
              onAnswer: @escaping @MainActor (_ confirmed: Bool) -> Void) {
        close()
        // The panel usually opens while another app is active. Without this the sheet gets no keys.
        if window.styleMask.contains(.nonactivatingPanel) { question.window.styleMask.insert(.nonactivatingPanel) }
        alert = question
        parent = window
        watch = open?.sink { [weak self] open in
            if !open { self?.close() }
        }
        guard alert === question else { return }
        question.beginSheetModal(for: window) { [weak self] response in
            guard let self, self.alert === question else { return }
            self.alert = nil
            self.watch = nil
            onAnswer(response == .alertSecondButtonReturn)
        }
    }

    func close() {
        watch = nil
        guard let alert else { return }
        self.alert = nil
        // A question that waits behind another sheet has no `sheetParent` yet.
        parent?.endSheet(alert.window, returnCode: .cancel)
        alert.window.orderOut(nil)
    }
}

/// Marks the window of the page that asks, and tells when the page leaves it. `onDisappear` misses a replaced
/// root view.
private final class QuestionAnchor: NSView {
    var onLeave: @MainActor () -> Void = {}

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window == nil else { return }
        // SwiftUI may be in the middle of an update, where the binding must not change.
        Task { @MainActor [onLeave] in onLeave() }
    }
}

@MainActor
private final class QuestionPlace {
    weak var view: NSView?
}

private struct QuestionWindow: NSViewRepresentable {
    let place: QuestionPlace
    let onLeave: @MainActor () -> Void

    func makeNSView(context: Context) -> QuestionAnchor { QuestionAnchor() }

    func updateNSView(_ view: QuestionAnchor, context: Context) {
        place.view = view
        view.onLeave = onLeave
    }
}

private struct QuestionPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let open: AnyPublisher<Bool, Never>?
    let ask: () -> NSAlert?
    let onConfirm: () -> Void
    @State private var sheet = QuestionSheet()
    @State private var place = QuestionPlace()

    func body(content: Content) -> some View {
        content
            .background(QuestionWindow(place: place, onLeave: leaving()).allowsHitTesting(false))
            .onChange(of: isPresented) { _, shown in
                guard shown else { sheet.close(); return }
                guard let question = ask(), let window = place.view?.window, window.isVisible else { isPresented = false; return }
                // AppKit queues the sheet when the window still shows another one.
                sheet.show(question, over: window, while: open) { confirmed in
                    isPresented = false
                    if confirmed { onConfirm() }
                }
            }
    }

    /// A lock, masking or another section can take the page away. Its question must not stay readable.
    private func leaving() -> @MainActor () -> Void {
        // Taken now, because the state may be gone with the page.
        let sheet = sheet, place = place, asking = $isPresented
        return {
            guard place.view?.window == nil else { return }
            sheet.close()
            if asking.wrappedValue { asking.wrappedValue = false }
        }
    }
}

extension View {
    /// A SwiftUI alert gives Cancel one key, Return or Escape, and cannot leave its window out of screen capture.
    /// Pass `open` where SwiftUI may not update in time, as in a hidden panel.
    func question(isPresented: Binding<Bool>, while open: AnyPublisher<Bool, Never>? = nil,
                  ask: @escaping () -> NSAlert?, onConfirm: @escaping () -> Void) -> some View {
        modifier(QuestionPresenter(isPresented: isPresented, open: open, ask: ask, onConfirm: onConfirm))
    }

    /// Asks about `item` while it is set. The answer belongs to the item the question was shown for.
    func question<Item>(_ item: Binding<Item?>, ask: @escaping (Item) -> NSAlert,
                        onConfirm: @escaping (Item) -> Void) -> some View {
        let asked = item.wrappedValue
        return question(isPresented: Binding(get: { item.wrappedValue != nil },
                                             set: { if !$0 { item.wrappedValue = nil } }),
                        ask: { asked.map(ask) }, onConfirm: { if let asked { onConfirm(asked) } })
    }
}
#endif
