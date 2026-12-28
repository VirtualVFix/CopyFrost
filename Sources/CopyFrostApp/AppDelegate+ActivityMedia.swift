// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CopyFrostCore
import CopyFrostUI

extension AppDelegate {
    func reviewActivityMedia(_ row: HistoryRow, action: ActivityMediaAction) {
        guard let vm = panelVM, let panel, let query = historyQuery, let historyRevision,
              let revision = row.revision, activeSheet == nil, panel.attachedSheet == nil,
              ActivityMediaAction.available(for: row).contains(action) else { return }
        let config = transformConfig
        guard !config.disabledBuiltins.contains(TransformID("builtin." + action.rawValue)),
              action == .frame || pasteCoordinator != nil else { return }

        let ticket = session.generation
        let version = historyRevision.current
        let selection = accessTicket()
        let preview = vm.mediaReviewTicket()
        let current = { @MainActor [weak self] in
            guard let self, selection(), preview(), self.session.permitsDelivery(ticket),
                  self.historyQuery === query, self.historyRevision === historyRevision,
                  historyRevision.current == version, self.panel === panel, self.panelVM === vm,
                  panel.isVisible, !self.presentationBlocked, !self.recording.isMasked(self.settings),
                  !self.previewController.isEditing, !self.previewController.isSaving,
                  !self.savingFile, !self.changingLimit, self.modalDepth == 0,
                  self.exportTask == nil, !self.exportPanel.isPresenting,
                  self.transformConfig == config, action.isSelected(row, in: vm) else { return false }
            return true
        }
        guard current() else { return }

        cancelDelivery()
        activePresentation?.cancel()
        let intent = action == .frame ? nil : pasteCoordinator?.beginIntent()
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
                             styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        activeSheet = window
        let reviewing = { @MainActor [weak self] in current() && self?.activeSheet === window }
        activePresentation = Task { [weak self] in
            guard let self else { return }
            defer {
                if activeSheet === window { activeSheet = nil }
                if !Task.isCancelled { activePresentation = nil }
                recordingDetectorDidClose()
            }
            attemptStartRecordingDetector()
            guard reviewing() else { return }

            // Delivery rows deliberately omit names. Reopen only the authorized preview when a name is needed.
            @MainActor func checkedRow() async throws -> HistoryRow? {
                guard reviewing(), let live = try await query.deliveryRow(for: row.id),
                      reviewing(), live.revision == revision, live.primaryType == row.primaryType,
                      !live.isProtected, live.isAvailable, live.isLive(at: Date()),
                      live.hasFileURL == row.hasFileURL, live.isProxy == row.isProxy else { return nil }
                if action == .fileName || action == .imageMd {
                    guard let preview = try await query.previewRow(for: row.id, revision: revision),
                          reviewing(), ActivityMediaAction.available(for: preview).contains(action) else { return nil }
                    return preview
                }
                return live
            }

            do {
                guard let live = try await checkedRow(), reviewing(),
                      let media = await selectedMedia(row), reviewing() else { throw MediaPreviewError.unavailable }
                let review = try await ActivityMediaReview.open(media, row: row, action: action)
                defer { review.close() }
                guard reviewing(), review.matches(media, row: live) else { throw MediaPreviewError.unavailable }
                let decision = await review.present(in: window, parent: panel, isCurrent: reviewing)
                // A revoked source also closes the sheet with no decision. Keep user cancellation quiet.
                guard reviewing(), review.isCurrent() else { throw MediaPreviewError.unavailable }
                guard let decision else { return }
                guard let checked = try await checkedRow(), checked == live,
                      reviewing(), let fresh = await selectedMedia(row), reviewing(),
                      review.matches(fresh, row: checked) else { throw MediaPreviewError.unavailable }

                activeSheet = nil
                let authorized = { @MainActor [weak self] in
                    current() && self?.activeSheet == nil && review.isCurrent()
                }
                guard authorized() else { throw MediaPreviewError.unavailable }
                switch decision {
                case .frame(let png):
                    guard action == .frame, !png.isEmpty else { return }
                    exportSelectedFrame(row, png: png, preview: preview)
                case .copy(let request):
                    guard action != .frame, let coordinator = pasteCoordinator, let intent,
                          !request.concealed, request.fileReference == nil, request.sourceBundleID == nil,
                          let text = request.plainText, !text.isEmpty,
                          request.formats.count == 1, request.formats.first?.uti == PasteboardUTI.utf8PlainText,
                          request.formats.first?.data == Data(text.utf8) else { return }
                    let status = await coordinator.copyToClipboard(request, intent: intent, isCurrent: authorized)
                    guard authorized() else { throw MediaPreviewError.unavailable }
                    vm.notePasteResult(status)
                    switch status {
                    case .copied:
                        pulse(.copy)
                        panel.hide()
                    case .clipboardChanged:
                        await reportFailure(localized: "The clipboard changed. Review the result again to copy it.")
                    case .writeFailed, .unsupportedFormat:
                        await reportFailure(localized: "Could not copy this result.")
                    default:
                        break
                    }
                }
            } catch is CancellationError {
                return
            } catch {
                if current(), activeSheet === window || activeSheet == nil {
                    await reportFailure(ActivityMediaReview.unavailableMessage,
                                        logged: "This item is unavailable. Check the original and try again.")
                }
            }
        }
    }
}
#endif
