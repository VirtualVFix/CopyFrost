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
    /// File commands use a live user-visible identity. File URLs never come from displayed labels.
    private func canAccess(_ id: UUID, revision: UUID, menu: Bool, selected: Bool = false) -> Bool {
        guard !session.isLocked, !Task.isCancelled else { return false }
        if menu {
            guard !popoverIsLocked, menuFeed[id] == revision, !selected || menuSelection == id,
                  menuBar?.visibleClipIDs.contains(id) == true else { return false }
        } else {
            guard let vm = panelVM, panel?.isVisible == true, !vm.isLocked, !vm.isPanelHidden,
                  !selected || vm.selectedID == id,
                  vm.rows.contains(where: { $0.id == id && $0.revision == revision && $0.isLive(at: Date()) }) else { return false }
        }
        return !recording.isMasked(settings) || panelVM?.isRevealed(id) == true
    }

    func selectedMedia(_ row: HistoryRow) async -> HistoryMedia? {
        guard let query = historyQuery, !row.isProtected, row.isAvailable, let revision = row.revision,
              canAccess(row.id, revision: revision, menu: false, selected: true) else { return nil }
        let current = accessTicket()
        guard let value = try? await query.mediaPreview(for: row.id, revision: revision),
              current(), canAccess(row.id, revision: revision, menu: false, selected: true) else { return nil }
        return value
    }

    func attachedText(_ row: HistoryRow) async -> String? {
        guard let query = historyQuery, !row.isProtected, row.hasPlainText, let revision = row.revision,
              canAccess(row.id, revision: revision, menu: false, selected: true) else { return nil }
        let current = accessTicket()
        guard let value = try? await query.attachedText(for: row.id, revision: revision),
              current(), canAccess(row.id, revision: revision, menu: false, selected: true) else { return nil }
        return value
    }

    func thumbnail(_ row: HistoryRow, menu: Bool) async -> NSImage? {
        guard let query = historyQuery, !row.isProtected, row.isAvailable, let revision = row.revision,
              menu ? settings.showImageThumbnails : (settings.showImageThumbnails || panelVM?.displayMode == .strip),
              canAccess(row.id, revision: revision, menu: menu) else { return nil }
        let valid = session.commitPermission()
        guard let data = try? await query.mediaPreview(for: row.id, revision: revision),
              valid(), canAccess(row.id, revision: revision, menu: menu),
              let image = try? await MediaPreviewSupport.thumbnail(for: data, type: row.primaryType, maxPixelSize: 224),
              valid(), canAccess(row.id, revision: revision, menu: menu),
              let live = try? await query.deliveryRow(for: row.id),
              live.revision == revision, live.isAvailable, !live.isProtected, valid(),
              canAccess(row.id, revision: revision, menu: menu) else { return nil }
        return NSImage(cgImage: image.image, size: .zero)
    }

    func openOriginal(_ id: UUID, revision: UUID, locate: Bool = false, menu: Bool = false) {
        guard let query = historyQuery, canAccess(id, revision: revision, menu: menu, selected: true) else { return }
        activePresentation?.cancel()
        let valid = accessTicket(menu: menu)
        activePresentation = Task { [weak self] in
            guard let self, valid(), let live = try? await query.deliveryRow(for: id),
                  !live.isProtected, live.revision == revision, valid(),
                  canAccess(id, revision: revision, menu: menu, selected: true) else { return }
            if locate || !live.isAvailable {
                await relinkOriginal(id, revision: revision, valid: valid)
                return
            }
            do {
                guard let media = try await query.mediaPreview(for: id, revision: revision),
                      valid(), canAccess(id, revision: revision, menu: menu, selected: true) else { return }
                let resolver = FileResolver()
                let reference: FileReference
                switch media {
                case .proxy(let ref), .original(let ref): reference = ref
                case .inline: return
                }
                try resolver.withVerifiedURL(reference) { url in
                    guard valid(), canAccess(id, revision: revision, menu: menu, selected: true) else { return }
                    // Select in the system file viewer. Do not execute, open or copy the document.
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            } catch {
                guard valid() else { return }
                reconcileProxies()
                await reportFailure(localized: "The original is unavailable. Reconnect its volume or locate it again.")
            }
        }
    }

    private func selectOriginal(title: String, prompt: String, message: String) async -> URL? {
        let picker = NSOpenPanel()
        picker.canChooseFiles = true
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.resolvesAliases = false
        picker.canCreateDirectories = false
        picker.title = title
        picker.prompt = prompt
        picker.message = message
        CopyFrostAppearance.prepare(picker)
        modalDepth += 1
        defer { modalDepth -= 1 }
        return await contentDialog.run(picker) == .OK ? picker.url : nil
    }

    func relinkOriginal(_ id: UUID, revision: UUID, valid: @escaping @Sendable () -> Bool) async {
        guard let store, let query = historyQuery, valid(),
              let reference = try? await query.fileReference(for: id, revision: revision),
              valid() else { return }
        // Once the picker owns this selection, closing the transient menu is expected.
        let authorized = accessTicket()
        guard let url = await selectOriginal(title: String(localized: "Locate Original"), prompt: String(localized: "Use Original"),
                                             message: String(localized: "Select the original file. CopyFrost checks its identity before restoring the reference.")),
              authorized() else { return }
        do {
            let checked = try FileResolver().relink(reference, to: url)
            guard authorized(), try await store.relinkProxy(id: id, revision: revision, reference: checked, ifCurrent: authorized)
            else { return }
            reconcileProxies(restart: true)
            await refreshPanelIfNeeded()
            refreshMenuBarCount()
        } catch {
            if authorized() { await reportFailure(localized: "This is not the same accessible file and revision. The reference was kept.") }
        }
    }

    func saveFile(_ row: HistoryRow, document: MediaTextDocument, text: String) async -> Bool {
        guard !savingFile, let store, let query = historyQuery, let revision = row.revision, row.isAvailable,
              !row.isProtected, !recording.isMasked(settings), previewController.isEditing,
              canAccess(row.id, revision: revision, menu: false, selected: true) else { return false }
        let valid = accessTicket()
        guard let url = await selectOriginal(title: String(localized: "Save Changes to Original"), prompt: String(localized: "Save Changes"),
                                             message: String(localized: "Select \(document.fileName) to replace its contents. No other file will be changed.")),
              valid(), let live = try? await query.deliveryRow(for: row.id), live.revision == revision,
              !live.isProtected, live.isAvailable, valid(), previewController.isEditing else { return false }
        let scope = url.startAccessingSecurityScopedResource()
        defer { if scope { url.stopAccessingSecurityScopedResource() } }
        savingFile = true
        fileMonitor.stop()
        defer {
            savingFile = false
            reconcileProxies(restart: true)
        }
        var written = false
        do {
            let plan: ClipStore.ProxySavePlan?
            if row.isProxy || row.hasFileURL {
                guard let checked = try await store.planProxySave(id: row.id, revision: revision, selectedURL: url, ifCurrent: valid) else {
                    throw MediaPreviewError.conflict
                }
                plan = checked
            } else { plan = nil }
            guard valid(), previewController.isEditing else { return false }
            let replacement = try await document.save(text, selectedURL: url, ifCurrent: valid)
            written = true
            if let plan {
                guard valid(), try await store.commitProxySave(confirming: plan, replacement: replacement, ifCurrent: valid)
                else { throw MediaPreviewError.savedNeedsRefresh }
            }
            #if DEBUG && COPYFROST_TELEMETRY
            DebugUsage.shared.count(.edit, category: row.primaryType)
            #endif
            if valid() {
                // The reference has a new revision. Without this the list would drop the selection and the Peek.
                if plan != nil { panelVM?.refreshAfterSave(row.id, replacing: revision) }
                await refreshPanelIfNeeded()
                refreshMenuBarCount()
            }
            return true
        } catch MediaPreviewError.savedNeedsRefresh {
            written = true
        } catch {
            if !written, valid() { await reportFailure(localized: "The original changed or cannot be written. Review the file and try again.") }
        }
        if written && valid() {
            await reportFailure(localized: "The file was saved. Its reference needs to be refreshed. Copy the file again in Finder.")
            await refreshPanelIfNeeded()
        }
        return written
    }
}
#endif
