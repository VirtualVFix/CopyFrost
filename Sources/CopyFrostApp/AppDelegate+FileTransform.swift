// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import CopyFrostCore
import CopyFrostUI

extension AppDelegate {
    func reviewFileTransform(_ row: HistoryRow, transform: TransformID) {
        guard let vm = panelVM, let panel, panel.isVisible, FileTransformSource.isSelected(row, in: vm),
              let revision = row.revision, let query = historyQuery, let historyRevision,
              let coordinator = pasteCoordinator, let engine = transformEngine,
              let choice = transformConfig.transform(withID: transform), vm.availableTransforms.contains(choice),
              !session.isLocked, !recording.isMasked(settings), !previewController.isEditing,
              !savingFile, activeSheet == nil, modalDepth == 0 else { return }

        let preview = vm.mediaReviewTicket()
        cancelDelivery()
        activePresentation?.cancel()
        let intent = coordinator.beginIntent()
        let ticket = session.generation
        let version = historyRevision.current
        let selection = accessTicket()
        let config = transformConfig
        let autoPaste = settings.autoPasteEnabled, pasting = pastes
        let requireAuthentication = settings.requireTouchIDForCredentials
        let authorized = { @MainActor [weak self] in
            guard let self else { return false }
            return self.session.permitsDelivery(ticket) && self.historyRevision === historyRevision &&
                historyRevision.current == version && self.panelVM === vm && self.panel === panel &&
                !vm.isLocked && !vm.isMaskedForRecording && !self.recording.isMasked(self.settings) &&
                self.transformConfig == config && self.settings.autoPasteEnabled == autoPaste &&
                self.settings.requireTouchIDForCredentials == requireAuthentication &&
                !self.previewController.isEditing && row.isLive(at: Date())
        }
        let visible = { @MainActor in
            preview() && authorized() && selection() && panel.isVisible && FileTransformSource.isSelected(row, in: vm)
        }

        activePresentation = Task { [weak self] in
            guard let self, visible(), let media = await self.selectedMedia(row), visible() else { return }
            do {
                let source = try await FileTransformSource.open(media, row: row)
                defer { source.close() }
                guard visible(), let live = try await query.deliveryRow(for: row.id),
                      visible(), source.matches(media, row: live) else { return }
                let decision = await reviewTransform(choice, row: live, input: source.text, options: config.options,
                                                     canPaste: pasting,
                                                     fileIsCurrent: { visible() && source.isUnchanged() })
                guard case .use(let selected, let approved, let options) = decision,
                      visible(), activeSheet == nil, config.transform(withID: selected.id) == selected,
                      vm.availableTransforms.contains(selected),
                      let original = try await query.pasteRequest(for: row.id, revision: revision), visible(),
                      let input = source.transformInput(for: original, row: live) else { return }

                let result = try await engine.preparePaste(input, transform: selected, options: options)
                guard visible(), let output = result.plainText, output.utf8.elementsEqual(approved.utf8),
                      result.fileReference == nil, source.isUnchanged() else { return }
                if result.concealed && requireAuthentication {
                    modalDepth += 1
                    defer { modalDepth -= 1 }
                    let reason = DeliveryWording(autoPasteEnabled: pasting).protectedConversionReason
                    guard await SystemAuthGate().authenticate(reason: reason),
                          visible() else { return }
                }

                guard let checked = try await query.deliveryRow(for: row.id), checked == live, visible(),
                      let fresh = try await query.mediaPreview(for: row.id, revision: revision), visible(),
                      source.matches(fresh, row: checked), activeSheet == nil,
                      vm.availableTransforms.contains(selected) else { return }

                // @Published fires before panelDidHide revokes the initiating preview.
                var dispatching = false
                var hiddenContext: (@Sendable () -> Bool)?
                let hide = vm.$isPanelHidden.dropFirst().sink { [weak self] hidden in
                    dispatching = hidden && self?.hidingForDelivery == true && preview()
                }
                defer { hide.cancel() }
                let deliveryIsCurrent = { @MainActor in
                    guard self.activeSheet == nil, vm.availableTransforms.contains(selected) else { return false }
                    if !dispatching { return visible() }
                    guard authorized(), vm.isPanelHidden, !panel.isVisible else { return false }
                    // Bind the keystroke delay to the uninterrupted hidden state after the coordinator's hide.
                    if hiddenContext == nil { hiddenContext = vm.mediaReviewTicket() }
                    return hiddenContext?() == true
                }
                activePresentation = nil
                let status = await coordinator.paste(result, mode: .fullFormats, autoPasteEnabled: pasting,
                                                     intent: intent, isCurrent: {
                    deliveryIsCurrent() && source.isUnchanged() && deliveryIsCurrent()
                })
                guard deliveryIsCurrent() else { return }
                vm.notePasteResult(status)
                if status.retainsDeliveredCopy { vm.recordReviewedTransform(selected.id) }
                switch status {
                case .posted:
                    pulse(.paste)
                    if settings.promoteAfterPaste, !live.pinned, let store {
                        let permit = session.commitPermission()
                        if try await store.recordSuccessfulPaste(id: row.id, revision: revision, ifCurrent: permit) {
                            await refreshPanelIfNeeded()
                            refreshMenuBarCount()
                            scheduleExpiry()
                        }
                    }
                case .disabled, .copied, .notPermitted:
                    pulse(.copy)
                    panel.hide()
                case .eventCreationFailed, .targetUnavailable:
                    await reportFailure(localized: "Copied to the clipboard. Press ⌘V in the intended app.")
                case .unsupportedFormat, .writeFailed:
                    await reportFailure(localized: "Could not copy this format. Select another item or format.")
                case .clipboardChanged:
                    await reportFailure(localized: "The clipboard changed. Paste was cancelled.")
                case .cancelled, .cancelledAfterWrite:
                    break
                }
            } catch is CancellationError {
                return
            } catch {
                if visible() { await reportFailure(localized: "Could not transform this file. Check its contents, size and availability.") }
            }
        }
    }
}
#endif
