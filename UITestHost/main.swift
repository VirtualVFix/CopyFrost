// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

#if DEBUG
import Combine
import CopyNestCore
import CopyNestUI

@MainActor
final class FixtureDelegate: NSObject, NSApplicationDelegate {
    private var panel: PanelWindow?
    private var model: HistoryPanelViewModel?
    private var visualFixture: VisualFixture?
    private var layout: AnyCancellable?
    private var initialEdit: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            do {
                let options = try FixtureConfiguration()
                try options.configureSession()
                let history = try FixtureHistory(options: options)
                try await history.seed()
                if options.scene.panel {
                    try await showHistory(history)
                } else {
                    let fixture = VisualFixture(history: history)
                    visualFixture = fixture
                    try await fixture.show()
                }
            } catch {
                NSApp.terminate(nil)
            }
        }
    }

    private func showHistory(_ history: FixtureHistory) async throws {
        let options = history.options
        let index = SearchIndex()
        if !options.masked && !options.locked {
            let query = history.query
            await index.rebuildIfNeeded { try await query.indexableEntries() }
        }
        let preview = PreviewController()
        let model = HistoryPanelViewModel(
            query: history.query, settings: options.settings, searchIndex: index,
            onClose: { [weak self] in
                if preview.requestClose() { self?.panel?.hide() }
            },
            // Unexpected delivery is a test failure. The slot scene reports the synthetic
            // callback through the selected row only, without a clipboard or target app.
            onPaste: { [weak self] id, plain, transform in
                guard options.scene == .pasteSlots, !plain, transform == nil,
                      let model = self?.model, model.deliveryApproval?.id == id,
                      let index = history.ids.prefix(9).firstIndex(of: id) else { NSApp.terminate(nil); return }
                model.select(id)
                self?.panel?.setAccessibilityIdentifier("fixture.paste.\(index + 1)")
            },
            onPin: { [weak self] id in
                Task {
                    do {
                        try await history.togglePin(id)
                        await self?.model?.reload()
                    } catch { NSApp.terminate(nil) }
                }
            },
            onCopy: { _ in NSApp.terminate(nil) },
            urlOpener: { _ in },
            availableTransforms: TransformConfig.empty.availableTransforms()
        )
        self.model = model
        if options.scene.includesMedia {
            model.mediaThumbnail = { row in await history.thumbnail(for: row) }
            preview.loadMedia = { row in await history.media(for: row) }
        }
        model.onMoveRow = { [weak model] id, destination, visible in
            Task {
                do {
                    guard try await history.store.move(id: id, to: destination, visibleIDs: visible) else {
                        NSApp.terminate(nil)
                        return
                    }
                    await model?.reload()
                } catch { NSApp.terminate(nil) }
            }
        }
        model.onEditItem = { [weak model] id, revision in
            guard let model, !model.isMaskedForRecording, !model.isLocked,
                  let row = model.rows.first(where: { $0.id == id }), !row.isProtected else { return }
            preview.startEdit(id: id, revision: revision)
        }
        preview.saveText = { [weak model] row, text in
            guard let model, !model.isLocked, !model.isMaskedForRecording, !model.isPanelHidden,
                  model.selectedID == row.id, !row.isProtected, let revision = row.revision else { return false }
            do {
                guard try await history.store.replaceText(id: row.id, revision: revision, text: text)
                else { return false }
            } catch { return false }
            await index.remove(ids: [row.id])
            if let entry = try? await history.query.indexableEntry(for: row.id) {
                await index.add(id: entry.id, text: entry.text)
            }
            await model.reload()
            return true
        }
        model.listedNotices = options.notices
        model.onNoticeAction = { [weak model] _, notice in
            model?.listedNotices.removeAll { $0.id == notice.id }
        }
        model.markNeverOpened()
        model.isRecordingDetected = options.recording
        model.isMaskedForRecording = options.masked
        model.setLocked(options.locked)
        model.requestOpen()
        if options.filtered { model.searchText = "cedar" }
        if options.scene == .proxyHistory { model.activeFilter = .proxies }
        if options.scene == .peek && options.after && !options.locked && !options.masked {
            await model.reload()
            guard let fourth = model.rows.first(where: { $0.quickNumber == 4 }) else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
            model.clickRow(id: fourth.id)
        }

        let window = PanelWindow(rootView: HistoryPanelView(viewModel: model, previewController: preview))
        window.suppressAutoHide = { preview.isEditing }
        window.onHide = {
            preview.dismiss()
            model.panelDidHide()
        }
        panel = window
        // Reset only the synthetic host's geometry. The product defaults domain is never opened.
        if !options.scene.detailedPanel { window.resetHistorySize() }
        layout = model.$displayMode.combineLatest(model.$settings)
            .removeDuplicates { previous, next in
                previous.0 == next.0 && previous.1.previewPaneEnabled == next.1.previewPaneEnabled &&
                previous.1.quickStripRows == next.1.quickStripRows
            }
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak window] mode, settings in
                window?.configure(mode: mode, previewPaneEnabled: settings.previewPaneEnabled,
                                  quickStripRows: settings.quickStripRows)
            }
        window.configure(mode: model.displayMode, previewPaneEnabled: model.settings.previewPaneEnabled,
                         quickStripRows: model.settings.quickStripRows)
        if options.scene.detailedPanel {
            window.setContentSize(NSSize(width: 860, height: 630), anchoredTopLeft: false)
            if options.scene.opensEditor && !options.masked && !options.locked, let first = history.ids.first {
                // HistoryPanelView binds its controller on appearance, then publishes the loaded rows.
                initialEdit = model.$rows
                    .first(where: { rows in rows.contains { $0.id == first } })
                    .receive(on: RunLoop.main)
                    .sink { [weak model] _ in
                        guard let model, !model.isPanelHidden, !model.isLocked, !model.isMaskedForRecording,
                              model.selectedID == first else { return }
                        model.editItem(rowID: first)
                    }
            }
        } else if options.scene == .peek {
            window.setContentSize(NSSize(width: 520, height: 670), anchoredTopLeft: false)
        } else if options.scene == .resize && options.after {
            window.setContentSize(NSSize(width: 840, height: 620), anchoredTopLeft: false)
        }
        NSApp.activate()
        window.show()
    }
}

guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else { exit(EXIT_FAILURE) }
let app = NSApplication.shared
let delegate = FixtureDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
#else
exit(EXIT_FAILURE)
#endif
