// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CopyFrostCore
import CopyFrostUI

@MainActor
private final class HistoryExportAttempt {
    let id: UUID
    let revision: UUID
    let menuTicket: (@Sendable () -> Bool)?
    let previewTicket: (@Sendable () -> Bool)?
    let content: HistoryExportContent
    var menuAuthorization: MenuExportAuthorization?
    var destination: HistoryExportDestinationPolicy = .allowed
    var locateRequested = false

    init(id: UUID, revision: UUID, menuTicket: (@Sendable () -> Bool)? = nil,
         previewTicket: (@Sendable () -> Bool)? = nil,
         content: HistoryExportContent = .record) {
        self.id = id
        self.revision = revision
        self.menuTicket = menuTicket
        self.previewTicket = previewTicket
        self.content = content
    }
}

extension AppDelegate {
    func presentHistoryExport(_ row: HistoryRow) {
        guard let revision = row.revision, row.isLive(at: Date()), !row.unreadable, !row.requiresRecopy,
              row.isAvailable || row.isProxy else { return }
        startHistoryExport(HistoryExportAttempt(id: row.id, revision: revision))
    }

    /// Called after extraction and confirmation while the initiating selection ticket is still valid.
    func exportSelectedFrame(_ row: HistoryRow, png: Data, preview: @escaping @Sendable () -> Bool) {
        guard preview(), let revision = row.revision else { return }
        let content = HistoryExportContent.videoFrame(id: row.id, revision: revision, png: png)
        guard content.permits(row) else { return }
        startHistoryExport(HistoryExportAttempt(id: row.id, revision: revision, previewTicket: preview, content: content))
    }

    /// The popover may dismiss immediately after this synchronous command returns.
    func exportFromMenu(_ id: UUID, revision: UUID) {
        let visible = accessTicket(menu: true)
        guard visible(), !popoverIsLocked, menuBar?.isPopoverShown == true,
              menuSelection == id, menuFeed[id] == revision, menuBar?.visibleClipIDs.contains(id) == true
        else { return }
        startHistoryExport(HistoryExportAttempt(id: id, revision: revision, menuTicket: visible))
    }

    func cancelHistoryExport() {
        pendingMenuExport = nil
        exportValidity.invalidate()
        exportTask?.cancel()
        exportTask = nil
        exportPanel.cancel()
        recordingDetectorDidClose()
    }

    private var exportPolicyAllowsAccess: Bool {
        !Task.isCancelled && !session.isLocked && !presentationBlocked && !recording.isMasked(settings) &&
            panelVM?.isMaskedForRecording != true && panelVM?.isLocked != true && panelVM?.isAuthenticating != true &&
            !previewController.isEditing && !previewController.isSaving && !savingFile && activeSheet == nil
    }

    func invalidateMenuOnDismissal() {
        guard let approval = pendingMenuExport else {
            menuValidity.invalidate()
            return
        }
        pendingMenuExport = nil
        let transferred = approval.dismiss(
            selection: menuSelection, revision: menuSelection.flatMap { menuFeed[$0] },
            policyAllows: menuBar?.isPopoverShown == false && !popoverIsLocked && exportPolicyAllowsAccess
        ) {
            menuValidity.invalidate()
            return menuValidity.ticket()
        }
        guard transferred else {
            menuValidity.invalidate()
            cancelHistoryExport()
            return
        }
        attemptStartRecordingDetector()
    }

    private func exportSelectionIsCurrent(_ attempt: HistoryExportAttempt) -> Bool {
        guard exportPolicyAllowsAccess else { return false }
        let id = attempt.id
        if let visible = attempt.menuTicket {
            guard !popoverIsLocked, let menuBar else { return false }
            if menuBar.isPopoverShown {
                return visible() && menuSelection == id && menuFeed[id] == attempt.revision &&
                    menuBar.visibleClipIDs.contains(id)
            }
            return attempt.menuAuthorization?.permitsDismissedExport == true && menuSelection == nil && menuFeed.isEmpty
        }
        guard panel?.isVisible == true, let vm = panelVM, !vm.isPanelHidden,
              vm.hasCurrentResults, vm.selectedID == id, vm.loadState == .loaded,
              let selected = vm.rows.first(where: { $0.id == id && $0.revision == attempt.revision })
        else { return false }
        if case .videoFrame = attempt.content {
            guard attempt.previewTicket?() == true, ActivityMediaAction.frame.isSelected(selected, in: vm) else { return false }
        }
        return selected.isLive(at: Date()) && !selected.unreadable && !selected.requiresRecopy &&
            (selected.isAvailable || selected.isProxy) && attempt.content.permits(selected)
    }

    @discardableResult
    private func startHistoryExport(_ attempt: HistoryExportAttempt) -> Bool {
        guard modalDepth == 0, !exportPanel.isPresenting, let query = historyQuery, let historyRevision,
              exportSelectionIsCurrent(attempt) else { return false }
        cancelHistoryExport()
        cancelDelivery()
        let attemptValid = exportValidity.ticket()
        let selection = accessTicket()
        let preview = attempt.previewTicket
        let version = historyRevision.current
        let valid: @Sendable () -> Bool = {
            attemptValid() && selection() && preview?() != false && historyRevision.current == version
        }
        // A second copy from the menu runs on the ticket its dismissal already renewed.
        if let visible = attempt.menuTicket, attempt.menuAuthorization?.permitsDismissedExport != true {
            let approval = MenuExportAuthorization(id: attempt.id, revision: attempt.revision) {
                valid() && visible()
            }
            attempt.menuAuthorization = approval
            pendingMenuExport = approval
        }
        let selected: @MainActor @Sendable () -> Bool = { [weak self] in
            valid() && self?.exportSelectionIsCurrent(attempt) == true
        }
        exportTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if attemptValid() {
                    pendingMenuExport = nil
                    exportTask = nil
                    exportValidity.invalidate()
                    recordingDetectorDidClose()
                }
            }
            guard selected(), let live = try? await query.deliveryRow(for: attempt.id),
                  live.revision == attempt.revision, live.isLive(at: Date()), !live.requiresRecopy,
                  !live.unreadable, live.isAvailable || live.isProxy, attempt.content.permits(live),
                  selected() else { return }
            attemptStartRecordingDetector()
            guard selected() else { return }
            let folder: URL?
            do {
                folder = try exportDefaultFolder()
            } catch {
                guard selected(), await chooseHistoryExportDestination(), selected() else { return }
                folder = nil
            }
            let preference: HistoryExportTextFormat = switch settings.exportTextPreference {
            case .automatic: .matchContent
            case .plain: .plainText
            case .markdown: .markdown
            }
            let access = HistoryExportAccess.requiringAuthentication(
                id: attempt.id, revision: attempt.revision, gate: SystemAuthGate(),
                ifCurrent: valid, isSelected: selected,
                willCommit: { [weak self] url in
                    guard let self, selected() else { return false }
                    let watching = settings.shouldWatchFolders(
                        canCapture: session.canCapture, historyFull: historyFull,
                        suspended: coordinator?.isCaptureSuspended ?? true
                    )
                    attempt.destination = HistoryExportDestinationPolicy.check(
                        url, watching: watching, folders: settings.activeWatchedFolders
                    )
                    return attempt.destination == .allowed && selected()
                }
            )
            guard selected(), modalDepth == 0 else { return }
            modalDepth += 1
            exportPanel.present(
                row: live, query: query, defaultFolder: folder, textFormat: preference, access: access,
                content: attempt.content,
                locateOriginal: { id, revision in
                    attempt.locateRequested = id == attempt.id && revision == attempt.revision && selected()
                },
                openSettings: { [weak self] in self?.openSettings(to: .saveToFile) },
                completion: { [weak self] destination in
                    guard let self else { return }
                    modalDepth -= 1
                    let current = selected() && live.isLive(at: Date())
                    if attemptValid() {
                        pendingMenuExport = nil
                        exportValidity.invalidate()
                        exportTask?.cancel()
                        exportTask = nil
                    }
                    recordingDetectorDidClose()
                    guard current else { return }
                    if let destination { showFileSaved(destination, attempt: attempt, row: live) }
                    else { finishHistoryExport(attempt, row: live) }
                }
            )
            while !Task.isCancelled, attemptValid(), exportPanel.isPresenting {
                let now = Date()
                guard selected(), live.isLive(at: now) else { cancelHistoryExport(); return }
                let remaining = live.pinned ? 1 : live.expiresAt?.timeIntervalSince(now) ?? 1
                do { try await Task.sleep(for: .seconds(max(0.001, min(0.1, remaining)))) }
                catch { return }
            }
        }
        return true
    }

    /// Only a completed write gets here. The file name and folder never reach the log.
    private func showFileSaved(_ destination: URL, attempt: HistoryExportAttempt, row: HistoryRow) {
        attemptStartRecordingDetector()
        guard exportSelectionIsCurrent(attempt) else { return }
        let parent = attempt.menuTicket == nil && panel?.isVisible == true ? panel : nil
        let window = fileSaved.show(
            FileSavedSummary(destination: destination, protected: row.isProtected), on: parent,
            again: { [weak self] in self?.repeatHistoryExport(attempt) },
            closed: { [weak self] window in
                guard let self else { return }
                if activeSheet === window { activeSheet = nil }
                recordingDetectorDidClose()
            }
        )
        // A sheet holds History like the other review dialogs. A window of its own must not.
        if parent != nil { activeSheet = window }
    }

    /// Every check of the first save runs again, a new authentication for a protected record included.
    private func repeatHistoryExport(_ attempt: HistoryExportAttempt) {
        attempt.destination = .allowed
        attempt.locateRequested = false
        guard !startHistoryExport(attempt) else { return }
        modalDepth += 1
        Task {
            defer { modalDepth -= 1 }
            await reportFailure(HistoryExportPanel.message(for: .unavailable),
                                logged: "The item expired or changed. Select it again in History.")
        }
    }

    private func finishHistoryExport(_ attempt: HistoryExportAttempt, row: HistoryRow) {
        if attempt.locateRequested && !row.isProtected && row.isProxy {
            let ticket = accessTicket()
            activePresentation?.cancel()
            activePresentation = Task { [weak self] in
                guard let self, ticket(), exportSelectionIsCurrent(attempt) else { return }
                await relinkOriginal(attempt.id, revision: attempt.revision, valid: ticket)
            }
        } else if attempt.destination != .allowed {
            let message = attempt.destination == .watched
                ? LocalizedStringResource("Choose a folder CopyFrost doesn’t watch. Saving here could add the copy to History again.")
                : LocalizedStringResource("CopyFrost couldn’t verify the destination against watched folders. Check folder access and try again.")
            modalDepth += 1
            Task {
                defer { modalDepth -= 1 }
                await reportFailure(localized: message)
            }
        }
    }

    private func chooseHistoryExportDestination() async -> Bool {
        modalDepth += 1
        defer { modalDepth -= 1 }
        let alert = NSAlert.question(
            String(localized: "Default folder unavailable"),
            String(localized: "Choose a destination for this copy. Your default folder will stay the same."),
            choices: [String(localized: "Choose destination…")])
        return await contentDialog.run(alert) == .alertSecondButtonReturn
    }

    private func exportDefaultFolder() throws -> URL? {
        let bookmark = settings.exportFolderBookmark
        if bookmark.isEmpty { return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first }
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark,
                          options: [.withSecurityScope, .withoutUI, .withoutMounting],
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale, url.isFileURL, url.startAccessingSecurityScopedResource() else {
            throw HistoryExportError.destinationUnavailable
        }
        defer { url.stopAccessingSecurityScopedResource() }
        guard try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw HistoryExportError.destinationUnavailable
        }
        return url
    }
}
#endif
