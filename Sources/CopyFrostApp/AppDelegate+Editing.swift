// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import SwiftUI
import CopyFrostCore
import CopyFrostUI

extension AppDelegate {
    func correctSecret(_ id: UUID, revision: UUID, menu: Bool = false) {
        guard let store, let query = historyQuery, !session.isLocked,
              !menu || !popoverIsLocked, !previewController.isEditing else { return }
        if recording.isMasked(settings), panelVM?.isRevealed(id) != true { return }
        let selected = accessTicket(menu: menu)
        let visibleText = panelVM?.isRevealed(id) == true ? panelVM?.revealedContent[id] : nil
        activePresentation?.cancel()
        activePresentation = Task { [weak self] in
            guard let self, selected() else { return }
            do {
                guard let plan = try await store.planSecretCorrection(id: id, revision: revision, revealedText: visibleText),
                      !plan.destinations.isEmpty, selected(),
                      menu ? (menuFeed[id] == revision && menuSelection == id && menuBar?.isPopoverShown == true) : panelVM?.selectedID == id else { return }
                // The modal confirmation takes ownership of the exact authorized identity.
                let current = accessTicket()
                modalDepth += 1
                defer { modalDepth -= 1 }
                let why = switch plan.origin {
                case .manual: String(localized: "You marked this item as a Secret.")
                case .automatic: String(localized: "CopyFrost detected sensitive content. Move it only if this was a mistake.")
                case .legacy: String(localized: "This older record has no verified original category.")
                }
                let effect = String(localized: "Its contents will be visible in previews and search. Pin and expiration are preserved. Authentication is required.")
                let alert = NSAlert.question(String(localized: "Move out of Secrets?"),
                                             [String(localized: "Protected item"), why, effect].joined(separator: "\n\n"),
                                             choices: [String(localized: "Move…")])
                let originalMark = " · " + String(localized: "category.original", defaultValue: "Original",
                                                  comment: "Marks the category a record had before it became a Secret")
                let choices = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 250, height: 28))
                for type in plan.destinations {
                    let label = CategoryFilter.allCases.first { $0.primaryType == type }?.label ?? type.rawValue.capitalized
                    choices.addItem(withTitle: label + (plan.original == type ? originalMark : ""))
                }
                choices.setAccessibilityLabel(String(localized: "Move to category"))
                alert.accessoryView = choices
                // A new revision is another record. The dialog answers Cancel for it.
                let watch = panelVM?.$rows.sink { [contentDialog] rows in
                    if rows.contains(where: { $0.id == id && $0.revision != revision }) { contentDialog.cancel() }
                }
                defer { watch?.cancel() }
                guard await contentDialog.run(alert) == .alertSecondButtonReturn, current(),
                      plan.destinations.indices.contains(choices.indexOfSelectedItem) else { return }
                let destination = plan.destinations[choices.indexOfSelectedItem]
                let changed = try await store.correctSecret(confirming: plan, destination: destination, authenticate: {
                    await SystemAuthGate().authenticate(reason: String(localized: "move this item out of Secrets"))
                }, ifCurrent: current)
                guard changed else { return }
                panelVM?.clearMenuReveal()
                if panelVM?.activeFilter == .credential {
                    panelVM?.activeFilter = CategoryFilter.allCases.first { $0.primaryType == destination } ?? .all
                }
                await refreshEdited(id, query: query)
            } catch is CancellationError {
                return
            } catch {
                if selected() { await reportFailure(localized: "The item could not be moved. Review its current status and try again.") }
            }
        }
    }

    private func refreshEdited(_ id: UUID, query: HistoryQuery) async {
        // Only a lock keeps the item out. A pause also ends the commit permission, but the edit is saved.
        await searchIndex?.update(id, from: query, ifCurrent: { [session] in !session.isLocked })
        await refreshPanelIfNeeded()
        refreshMenuBarCount()
        reconcileProxies()
        scheduleExpiry()
    }

    func deliveryAuthorization(in vm: HistoryPanelViewModel, history: HistoryRevision) -> @MainActor () -> Bool {
        let ticket = session.generation
        let check = DeliveryCheck(approved: deliveryContext(history))
        return { [weak self, weak vm] in
            guard let self, let vm else { return false }
            let blocks: [DeliveryCheck.Block: Bool] = [
                .sessionEnded: !session.permitsDelivery(ticket),
                .historyReplaced: historyRevision !== history,
                .panelReplaced: panelVM !== vm,
                .panelLocked: vm.isLocked,
                .panelMasked: vm.isMaskedForRecording,
                .recordingMasked: recording.isMasked(settings),
                .editing: previewController.isEditing
            ]
            return check.allows(deliveryContext(history), blocks: Set(blocks.filter(\.value).keys))
        }
    }

    private func deliveryContext(_ history: HistoryRevision) -> DeliveryCheck.Context {
        .init(history: history.current, transforms: transformConfig, autoPaste: settings.autoPasteEnabled,
              requiresAuthentication: settings.requireTouchIDForCredentials)
    }

    func saveText(_ row: HistoryRow, text: String, replacingTransform: Bool = false,
                  ifCurrent permission: (@Sendable () -> Bool)? = nil) async -> Bool {
        guard let store, let query = historyQuery, let revision = row.revision, row.hasPlainText,
              !row.isProxy, row.isAvailable, !text.isEmpty, text.utf8.count <= settings.maxInlineTextBytes,
              !session.isLocked, panelVM?.isLocked != true else { return false }
        let current: @Sendable () -> Bool
        if replacingTransform {
            guard let permission, permission(), !row.isProtected, !recording.isMasked(settings),
                  panelVM?.isMaskedForRecording == false else { return false }
            // The history observer advances during our own write. The store compares the
            // original revision and checks this selection again before committing.
            current = { permission() && row.isLive(at: Date()) }
        } else {
            if row.isProtected || recording.isMasked(settings) {
                guard panelVM?.isRevealed(row.id) == true else { return false }
            }
            guard previewController.isEditing, panelVM?.selectedID == row.id, panel?.isVisible == true else { return false }
            current = accessTicket()
        }
        do {
            guard let live = try await query.deliveryRow(for: row.id), live.revision == revision,
                  live.isProtected == row.isProtected, live.isAvailable, live.isLive(at: Date()), current() else { return false }
            let saved = try await store.replaceText(id: row.id, revision: revision, text: text,
                                                    secretRetention: settings.categoryTTLs[.credential] ?? .minutes(10),
                                                    ifCurrent: current)
            guard saved else {
                if current() { await reportFailure(localized: "The content changed, duplicates another item or is not valid for this type.") }
                return false
            }
            #if DEBUG && COPYFROST_TELEMETRY
            if !replacingTransform {
                DebugUsage.shared.count(.edit, category: row.primaryType, protected: row.isProtected)
            }
            #endif
            panelVM?.refreshAfterSave(row.id, replacing: revision)
            await refreshEdited(row.id, query: query)
            return true
        } catch is CancellationError {
            return false
        } catch {
            if current() { await reportFailure(localized: "The change could not be saved. Check the original and try again.") }
            return false
        }
    }

    func reviewTerminal() {
        guard !session.isLocked, !recording.isMasked(settings), !previewController.isEditing else { return }
        pasteCoordinator?.rememberActiveApp()
        openPanel(mode: .full)
        Task { [weak self] in
            guard let self, let vm = panelVM, !vm.isLocked else { return }
            vm.searchText = ""
            vm.activeFilter = .all
            await vm.reload()
            guard panel?.isVisible == true, !vm.isLocked else { return }
            guard let row = vm.rows.first(where: {
                $0.sourceBundleID == "com.apple.Terminal" && $0.hasPlainText && !$0.isProtected && $0.isAvailable
            }) else {
                await reportFailure(localized: "No eligible Terminal text is available. You can still run a test in Transforms.")
                return
            }
            vm.select(row.id)
            vm.pasteWithTransform(rowID: row.id, transform: BuiltinTransform.terminalLayout.id)
        }
    }

    func reviewTransform(_ choice: Transform, row: HistoryRow, input: String, options: TransformOptions, canPaste: Bool,
                         textIsCurrent: (@MainActor () -> Bool)? = nil,
                         fileIsCurrent: (@MainActor () -> Bool)? = nil) async -> ReviewChoice {
        guard let current = fileIsCurrent ?? textIsCurrent, current(),
              activeSheet == nil, !session.isLocked, !Task.isCancelled,
              let revision = row.revision, row.isAvailable, !row.isProtected, let query = historyQuery else { return .cancel }
        // Reserve a content surface synchronously. Closing the popover while the row is
        // being checked must not stop detection between validation and presentation.
        let review = TransformReviewWindow()
        transformReview = review
        activeSheet = review.window
        defer {
            if transformReview === review {
                transformReview = nil
                activeSheet = nil
            }
            recordingDetectorDidClose()
        }
        attemptStartRecordingDetector()
        guard transformReview === review, current(), !recording.isMasked(settings) else { return .cancel }
        guard let historyRevision else { return .cancel }
        let version = historyRevision.current
        guard let live = try? await query.deliveryRow(for: row.id),
              live.revision == revision, live.isAvailable, !live.isProtected, live.isLive(at: Date()),
              current(), historyRevision.current == version, transformReview === review else { return .cancel }
        attemptStartRecordingDetector()
        let valid = { @MainActor [weak self, weak review] in
            guard let self, let review, self.transformReview === review, current(), !self.session.isLocked,
                  live.isLive(at: Date()), historyRevision.current == version else { return false }
            return !self.recording.isMasked(self.settings)
        }
        let available = transformConfig.textReviewChoices(for: live, verifiedFile: fileIsCurrent != nil)
        guard valid(), available.contains(choice) else { return .cancel }
        let observation = Task { [weak self, weak review] in
            // Never wait on a database read before hiding a revoked or expired preview.
            while !Task.isCancelled {
                guard let self, let review, self.transformReview === review else { return }
                let now = Date()
                guard valid() else { review.finish(.cancel); return }
                let remaining = live.pinned ? 1 : live.expiresAt?.timeIntervalSince(now) ?? 1
                do { try await Task.sleep(for: .seconds(max(0.001, min(0.10, remaining)))) }
                catch { return }
            }
        }
        let result = await review.present(transform: choice, original: input, options: options,
                                          available: available, canPaste: canPaste,
                                          allowsReplacement: fileIsCurrent == nil,
                                          parent: panel?.isVisible == true ? panel : nil, isCurrent: valid,
                                          onOpenSettings: { [weak self] route in self?.openSettings(to: route) })
        observation.cancel()
        guard valid(), row.isLive(at: Date()) else { return .cancel }
        switch result {
        case .use(let selected, _, _), .replace(let selected, _):
            return available.contains(selected) ? result : .cancel
        case .cancel:
            return .cancel
        }
    }
}

enum ReviewChoice: Sendable {
    case use(Transform, String, TransformOptions)
    case replace(Transform, String)
    case cancel
}

@MainActor
final class TransformReviewWindow {
    let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 580, height: 455),
                         styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
    private var completion: CheckedContinuation<ReviewChoice, Never>?

    func present(transform: Transform, original: String, options: TransformOptions,
                 available: [Transform], canPaste: Bool, allowsReplacement: Bool, parent: NSWindow?,
                 isCurrent: @MainActor () -> Bool,
                 onOpenSettings: @escaping @MainActor (SettingsRoute) -> Void) async -> ReviewChoice {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                completion = continuation
                guard !Task.isCancelled, isCurrent() else { finish(.cancel); return }
                window.isReleasedWhenClosed = false
                let review = TransformReviewContainer(
                    original: original, initial: transform, options: options, transforms: available, canPaste: canPaste,
                    allowsReplacement: allowsReplacement,
                    onUse: { [weak self] selected, text, opts in self?.finish(.use(selected, text, opts)) },
                    onReplace: { [weak self] selected, text in
                        self?.finish(allowsReplacement ? .replace(selected, text) : .cancel)
                    },
                    onCancel: { [weak self] in self?.finish(.cancel) },
                    onResize: { [weak self] size in
                        if let self { TransformReviewContainer.resize(window, to: size) }
                    },
                    onOpenSettings: { [weak self] route in
                        // Leaving for Settings ends the review. Nothing is pasted or saved.
                        self?.finish(.cancel)
                        onOpenSettings(route)
                    }
                )
                TransformReviewContainer.install(review, in: window, initial: transform)
                guard isCurrent() else { finish(.cancel); return }
                if let parent { parent.beginSheet(window) { [weak self] _ in
                    Task { @MainActor in self?.finish(.cancel) }
                } } else {
                    window.center()
                    window.makeKeyAndOrderFront(nil)
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finish(.cancel) }
        }
    }

    func finish(_ decision: ReviewChoice) {
        guard let pending = completion else { return }
        completion = nil
        if let parent = window.sheetParent { parent.endSheet(window) }
        window.orderOut(nil)
        window.contentViewController = nil
        pending.resume(returning: decision)
    }
}
#endif
