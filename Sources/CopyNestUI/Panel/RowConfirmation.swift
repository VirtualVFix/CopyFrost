// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import Combine
import CopyNestCore

/// One question about one displayed revision. It never outlives the row it names.
public struct RowConfirmation: Equatable, Sendable {
    public enum Action: Equatable, Sendable { case delete, moveToSecrets, neverCapture }

    let action: Action
    let target: RowActionTarget
    let name: String
    private let app: String?
    // Asking again about the same row is a new question.
    private let token = UUID()

    init(_ action: Action, row: HistoryRow, target: RowActionTarget) {
        self.action = action
        self.target = target
        let concealed = target.recordingMask || row.isProtected
        name = Self.name(for: row, concealed: concealed)
        app = concealed ? nil : row.sourceAppName ?? row.sourceBundleID
    }

    var title: String {
        switch action {
        case .delete: String(localized: "Remove this item?")
        case .moveToSecrets: String(localized: "Move to Secrets?")
        case .neverCapture: app.map { String(localized: "Ignore \($0)?") } ?? String(localized: "Ignore this app?")
        }
    }

    var message: String {
        switch action {
        case .delete:
            name + "\n\n" + String(localized: "This removes the item from History. The original source stays unchanged.")
        case .moveToSecrets:
            name + "\n\n" + String(localized: "The item will be hidden and left out of text search and custom filters. The expiration for Secrets applies.")
        case .neverCapture:
            String(localized: "Future copies from this app will be skipped. Existing items will stay in History.")
        }
    }

    var confirmTitle: String {
        switch action {
        case .delete: String(localized: "Remove")
        case .moveToSecrets: String(localized: "Move to Secrets")
        case .neverCapture: String(localized: "Ignore app")
        }
    }

    /// The reveal is left out: a refresh can hide the text again without changing the item.
    func matches(_ current: RowActionTarget) -> Bool {
        target.id == current.id && target.revision == current.revision &&
            target.recordingMask == current.recordingMask && target.protected == current.protected
    }

    private static func name(for row: HistoryRow, concealed: Bool) -> String {
        if concealed { return String(localized: "Protected item") }
        if row.unreadable { return String(localized: "Can’t read this item") }
        let kind = CaptureAnimationCategoryList.settingsLabel(for: row.primaryType)
        let media = [.image, .file, .video, .music].contains(row.primaryType)
        let text = row.referenceName ?? (media ? row.fileName : row.isProxy || row.requiresRecopy ? nil : row.preview)
        let line = (text ?? "").split(whereSeparator: \.isWhitespace).prefix(40).joined(separator: " ")
        if line.isEmpty { return kind }
        return line.count > 80 ? line.prefix(80) + "…" : line
    }

    /// Cancel is the default button, so Return keeps the item.
    @MainActor func alert(over parent: NSWindow) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = action == .delete ? .warning : .informational
        alert.messageText = title
        alert.informativeText = message
        let cancel = alert.addButton(withTitle: String(localized: "Cancel"))
        cancel.keyEquivalent = "\r"
        alert.addButton(withTitle: confirmTitle).hasDestructiveAction = action == .delete
        // The panel usually opens while another app is active. Without this the sheet gets no keys.
        if parent.styleMask.contains(.nonactivatingPanel) { alert.window.styleMask.insert(.nonactivatingPanel) }
        alert.window.contentView?.addSubview(EscapeKey(cancel))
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

/// Shows the pending question over History. A SwiftUI alert cannot exclude its window from capture.
@MainActor
final class RowConfirmationSheet {
    private var alert: NSAlert?
    private var watch: AnyCancellable?

    func show(_ question: RowConfirmation?, over window: NSWindow?, in model: HistoryPanelViewModel,
              onClose: @escaping @MainActor () -> Void) {
        close()
        guard let question, model.pendingConfirmation == question else { return }
        guard let window, window.isVisible, window.attachedSheet == nil else {
            model.cancelConfirmation()
            return
        }
        let alert = question.alert(over: window)
        self.alert = alert
        // Lock, hide and masking drop the question. SwiftUI may report that only when a hidden panel
        // is shown again, and the sheet would still name the item over the locked panel.
        watch = model.$pendingConfirmation.sink { [weak self] pending in
            if pending != question { self?.close() }
        }
        alert.beginSheetModal(for: window) { [weak self, weak model] response in
            guard let self, self.alert === alert else { return }
            self.alert = nil
            self.watch = nil
            guard let model, model.pendingConfirmation == question else { return }
            if response == .alertSecondButtonReturn { model.confirm(question) } else { model.cancelConfirmation() }
            onClose()
        }
    }

    private func close() {
        watch = nil
        guard let alert else { return }
        self.alert = nil
        alert.window.sheetParent?.endSheet(alert.window, returnCode: .cancel)
        alert.window.orderOut(nil)
    }
}
#endif
