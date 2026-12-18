// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

#if DEBUG
import CryptoKit
import CopyNestCore
import CopyNestUI

@MainActor
final class FixtureDelegate: NSObject, NSApplicationDelegate {
    private var panel: PanelWindow?
    private var model: HistoryPanelViewModel?
    private var visualFixture: VisualFixture?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            do {
                try await showHistory()
            } catch {
                NSApp.terminate(nil)
            }
        }
    }

    private func showHistory() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let scene = ProcessInfo.processInfo.environment["COPYNEST_UI_SCENE"] ?? "keyboard"
        let samples = scene == "empty" ? [] : ["alpine lake", "cedar grove"]
        for text in samples {
            let bytes = Data(text.utf8)
            let content = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)
            try await store.insert(ClipItem(
                contentRefs: [content], primaryType: .text, byteSize: bytes.count,
                contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID)
            ))
        }

        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        if scene != "keyboard", scene != "empty" {
            let fixture = VisualFixture()
            visualFixture = fixture
            try await fixture.show(scene: scene, query: query)
            return
        }
        let index = SearchIndex()
        await index.rebuildIfNeeded { try await query.indexableEntries() }
        var settings = AppSettings.default
        settings.previewPaneEnabled = false
        let model = HistoryPanelViewModel(
            query: query, settings: settings, searchIndex: index,
            onClose: { [weak self] in self?.panel?.hide() },
            // A search digit must never trigger delivery, even in this clipboard-free fixture.
            onPaste: { _, _, _ in NSApp.terminate(nil) },
            onPin: { [weak self] id in
                Task {
                    do {
                        guard let pinned = try await query.isPinned(id) else { return }
                        try await store.setPinned(!pinned, id: id)
                        await self?.model?.reload()
                    } catch {
                        NSApp.terminate(nil)
                    }
                }
            }
        )
        if scene == "empty" { model.listedNotices = [.screenRecordingNeeded()] }
        self.model = model
        model.requestOpen()
        let window = PanelWindow(rootView: HistoryPanelView(viewModel: model))
        window.onHide = { model.panelDidHide() }
        panel = window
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
