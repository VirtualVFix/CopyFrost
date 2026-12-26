// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import Combine
import CopyFrostCore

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

    @MainActor func alert(over parent: NSWindow) -> NSAlert {
        let alert = NSAlert.question(title, message, choices: [confirmTitle],
                                     removing: action == .delete ? confirmTitle : nil)
        // The menu shows this alert without a QuestionSheet.
        if parent.styleMask.contains(.nonactivatingPanel) { alert.window.styleMask.insert(.nonactivatingPanel) }
        return alert
    }
}

/// Shows the pending question over History.
@MainActor
final class RowConfirmationSheet {
    private let sheet = QuestionSheet()

    func show(_ question: RowConfirmation?, over window: NSWindow?, in model: HistoryPanelViewModel,
              onClose: @escaping @MainActor () -> Void) {
        sheet.close()
        guard let question, model.pendingConfirmation == question else { return }
        guard let window, window.isVisible, window.attachedSheet == nil else {
            model.cancelConfirmation()
            return
        }
        // Lock, hide and masking drop the question. SwiftUI may report that only when a hidden panel
        // is shown again, and the sheet would still name the item over the locked panel.
        let open = model.$pendingConfirmation.map { $0 == question }.eraseToAnyPublisher()
        sheet.show(question.alert(over: window), over: window, while: open) { [weak model] confirmed in
            guard let model, model.pendingConfirmation == question else { return }
            if confirmed { model.confirm(question) } else { model.cancelConfirmation() }
            onClose()
        }
    }
}
#endif
