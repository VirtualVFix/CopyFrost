// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import CopyNestCore
import CopyNestUI

@MainActor
enum FixtureReviews {
    private static var validatedSaveRequests = 0

    private static func selected(_ id: UUID, revision: UUID, in model: HistoryPanelViewModel) -> Bool {
        !model.isPanelHidden && !model.isLocked && !model.isMaskedForRecording &&
            model.hasCurrentResults && model.selectedID == id &&
            model.rows.contains { $0.id == id && $0.revision == revision && $0.isLive(at: Date()) && $0.isAvailable }
    }

    // Show the real preview against the synthetic source. No destination, clipboard or delivery is involved.
    static func observeRequest(_ row: HistoryRow, action: ActivityMediaAction? = nil, in panel: PanelWindow,
                               model: HistoryPanelViewModel, preview: PreviewController, history: FixtureHistory) {
        guard history.ids.contains(row.id), let revision = row.revision else { return }
        let ticket = model.mediaReviewTicket()
        let current = { @MainActor in
            ticket() && panel.isVisible && !preview.isEditing && !preview.isSaving &&
                model.loadState == .loaded && !model.isAuthenticating && selected(row.id, revision: revision, in: model) &&
                model.rows.contains(row) && (action?.isSelected(row, in: model) ?? true)
        }
        guard current(), panel.attachedSheet == nil else { return }
        Task { @MainActor in
            guard current(), let live = try? await history.query.deliveryRow(for: row.id),
                  current(), live.revision == revision, live.primaryType == row.primaryType,
                  live.isAvailable, live.isProtected == row.isProtected, live.isLive(at: Date()),
                  panel.attachedSheet == nil else { return }
            guard let action else {
                validatedSaveRequests += 1
                panel.setAccessibilityIdentifier("fixture.save.requested.\(validatedSaveRequests)")
                return
            }
            guard let media = await history.media(for: row), current(),
                  let review = try? await ActivityMediaReview.open(media, row: row, action: action) else { return }
            defer { review.close() }
            guard current() else { return }
            let checked: HistoryRow
            if action == .fileName || action == .imageMd {
                guard let named = try? await history.query.previewRow(for: row.id, revision: revision) else { return }
                checked = named
            } else {
                checked = live
            }
            guard current(), panel.attachedSheet == nil, review.matches(media, row: checked) else { return }
            panel.setAccessibilityIdentifier("fixture.media." + action.rawValue)
            let sheet = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
                                styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
            // Discard any result. Only the production app can deliver or save it.
            _ = await review.present(in: sheet, parent: panel) {
                current() && (panel.attachedSheet == nil || panel.attachedSheet === sheet)
            }
        }
    }

    static func reviewLink(_ url: URL, in panel: PanelWindow, model: HistoryPanelViewModel, history: FixtureHistory) {
        guard panel.attachedSheet == nil, url.absoluteString == FixtureHistory.reviewAddress,
              let row = model.rows.first(where: { $0.id == model.selectedID }), !row.isProtected,
              let revision = row.revision, selected(row.id, revision: revision, in: model),
              history.ids.contains(row.id) else { return }
        let alert = NSAlert()
        alert.messageText = "Open link?"
        let destination = NSTextField(labelWithString: url.absoluteString)
        destination.setAccessibilityIdentifier("preview.link.destination")
        destination.sizeToFit()
        alert.accessoryView = destination
        let cancel = alert.addButton(withTitle: "Cancel")
        let open = alert.addButton(withTitle: "Open link")
        ScreenCaptureExclusion.apply(to: alert.window)
        cancel.setAccessibilityIdentifier("fixture.link.cancel")
        open.setAccessibilityIdentifier("fixture.link.open")
        alert.beginSheetModal(for: panel) { [weak panel] response in
            // Even a confirmed fixture link never leaves this process.
            if response == .alertSecondButtonReturn { panel?.setAccessibilityIdentifier("fixture.link.confirmed") }
        }
    }

    static func correctSecret(_ id: UUID, revision: UUID, in panel: PanelWindow,
                              model: HistoryPanelViewModel, history: FixtureHistory) async {
        guard history.options.revealCycle, history.ids.prefix(3).contains(id),
              selected(id, revision: revision, in: model), model.isRevealed(id),
              let plan = try? await history.store.planSecretCorrection(
                id: id, revision: revision, revealedText: model.revealedContent[id]
              ), plan.origin == .manual, plan.original == .text, !plan.destinations.isEmpty,
              selected(id, revision: revision, in: model), model.isRevealed(id), panel.attachedSheet == nil else { return }

        let alert = NSAlert()
        alert.messageText = "Move out of Secrets?"
        alert.informativeText = "This item will be visible in previews and search. Pin and expiration are preserved."
        let choices = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 250, height: 28))
        choices.setAccessibilityLabel("Move to category")
        for type in plan.destinations {
            let label = CategoryFilter.allCases.first { $0.primaryType == type }?.label ?? type.rawValue.capitalized
            choices.addItem(withTitle: label + (plan.original == type ? " · Original" : ""))
        }
        alert.accessoryView = choices
        let cancel = alert.addButton(withTitle: "Cancel")
        let move = alert.addButton(withTitle: "Move…")
        ScreenCaptureExclusion.apply(to: alert.window)
        cancel.setAccessibilityIdentifier("fixture.correction.cancel")
        move.setAccessibilityIdentifier("fixture.correction.move")
        guard await alert.beginSheetModal(for: panel) == .alertSecondButtonReturn,
              plan.destinations.indices.contains(choices.indexOfSelectedItem),
              selected(id, revision: revision, in: model), model.isRevealed(id) else { return }
        let destination = plan.destinations[choices.indexOfSelectedItem]
        // This explicit fixture decision applies only to the in-memory countdown seed.
        let moved = try? await history.store.correctSecret(
            confirming: plan, destination: destination, authenticate: {
                history.options.revealCycle && model.isRevealed(id) && selected(id, revision: revision, in: model)
            }, ifCurrent: { !Task.isCancelled }
        )
        guard moved == true else { return }
        await model.reload()
    }

    static func transformFile(_ row: HistoryRow, transform: TransformID, in panel: PanelWindow,
                              model: HistoryPanelViewModel, history: FixtureHistory,
                              ticket: @Sendable () -> Bool) async {
        func current() -> Bool {
            ticket() && panel.isVisible && panel.attachedSheet == nil && FileTransformSource.isSelected(row, in: model)
        }
        guard history.options.scene == .editableFile, history.ids.last == row.id, current(),
              let media = await history.media(for: row), current(),
              let source = try? await FileTransformSource.open(media, row: row) else { return }
        defer { source.close() }
        guard current(), let live = try? await history.query.deliveryRow(for: row.id),
              current(), source.matches(media, row: live),
              let choice = model.availableTransforms.first(where: { $0.id == transform }) else { return }
        let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        let review = TransformReviewContainer(
            original: source.text, initial: choice, options: .init(),
            transforms: model.availableTransforms, canPaste: false, allowsReplacement: false,
            onUse: { _, _, _ in NSApp.terminate(nil) }, onReplace: { _, _ in NSApp.terminate(nil) },
            onCancel: { [weak sheet] in
                if let sheet { sheet.sheetParent?.endSheet(sheet) }
            },
            onResize: { [weak sheet] size in
                if let sheet { TransformReviewContainer.resize(sheet, to: size) }
            }
        )
        TransformReviewContainer.install(review, in: sheet, initial: choice)
        _ = await panel.beginSheet(sheet)
    }
}
#endif
