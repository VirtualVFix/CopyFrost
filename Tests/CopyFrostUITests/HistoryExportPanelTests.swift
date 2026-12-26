// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import CryptoKit
import os
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

final class HistoryExportPanelTests: XCTestCase {
    func testSaveToFileIsDistinctFromCopyAndEditAndUnavailableUnderMaskOrLock() throws {
        let row = HistoryRow(
            id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
            capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
            byteSize: 8, preview: "", labels: [], hasPlainText: true, revision: UUID()
        )
        func actions(locked: Bool = false, masked: Bool = false) -> [RowMenuEntry] {
            RowMenuModel.sections(for: row, isLocked: locked, isMasked: masked).flatMap { $0 }
        }

        let entries = actions()
        XCTAssertTrue(entries.contains { $0.action == .copyWithoutPasting })
        XCTAssertTrue(entries.contains { $0.action == .editItem })
        for restricted in [actions(locked: true), actions(masked: true)] {
            XCTAssertFalse(restricted.contains { $0.title == "Save to File…" && $0.action != nil })
        }
        let saves = entries.filter { $0.title == "Save to File…" }
        let save = try XCTUnwrap(saves.first?.action, "An eligible record needs a Save to File… action")
        XCTAssertEqual(saves.count, 1)
        XCTAssertFalse(entries.contains { $0.title != "Save to File…" && $0.action == save })
    }

    private struct ApprovingGate: AuthGating {
        func authenticate(reason: String) async -> Bool { true }
    }

    /// The link under the note leaves the panel. Nothing is written, and Settings opens only while
    /// the selection that opened the panel is still allowed, so a lock or masking in between stops it.
    @MainActor
    func testSaveOptionsClosesThePanelAndOpensSettingsOnlyWhileAccessHolds() async throws {
        _ = NSApplication.shared
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("save-options-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }

        func row(protected: Bool) async throws -> HistoryRow {
            // Each case needs its own content: the store rejects a second identical row.
            let kind = protected ? "Synthetic protected example" : "Synthetic note"
            let bytes = Data("\(kind) \(UUID().uuidString)".utf8)
            let item = ClipItem(
                contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: protected ? .credential : .text, redacted: protected,
                byteSize: bytes.count, contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID)
            )
            try await store.insert(item)
            let delivery = try await query.deliveryRow(for: item.id)
            return try XCTUnwrap(delivery)
        }

        enum Choice { case link, linkAfterLock, cancel }
        let presenter = HistoryExportPanel()
        for (protected, choice, expected) in [(false, Choice.link, 1), (true, .link, 1),
                                              (false, .linkAfterLock, 0), (false, .cancel, 0)] {
            let selected = try await row(protected: protected)
            let locked = OSAllocatedUnfairLock(initialState: false)
            var linkFound = false
            presenter.runPanel = { panel in
                guard let link = Self.button("export.options", in: panel.accessoryView) else { return .cancel }
                linkFound = true
                if choice == .linkAfterLock { locked.withLock { $0 = true } }
                if choice != .cancel { link.performClick(nil) }
                return .cancel
            }
            let access = HistoryExportAccess.requiringAuthentication(
                id: selected.id, revision: try XCTUnwrap(selected.revision), gate: ApprovingGate(),
                ifCurrent: { !locked.withLock { $0 } }, isSelected: { true }, willCommit: { _ in true }
            )
            var opened = 0
            var saved: [URL?] = []
            let done = expectation(description: "The panel finished")
            presenter.present(
                row: selected, query: query, defaultFolder: folder, textFormat: .matchContent, access: access,
                locateOriginal: { _, _ in XCTFail("Nothing to locate") }, openSettings: { opened += 1 },
                completion: { saved.append($0); done.fulfill() }
            )
            await fulfillment(of: [done], timeout: 5)
            await Task.yield()
            XCTAssertTrue(linkFound, "Every kind of record offers Save options")
            XCTAssertEqual(opened, expected, "\(choice) protected=\(protected)")
            XCTAssertEqual(saved, [nil])
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
        }
    }

    @MainActor
    private static func button(_ identifier: String, in view: NSView?) -> NSButton? {
        guard let view else { return nil }
        if let button = view as? NSButton, button.accessibilityIdentifier() == identifier { return button }
        return view.subviews.lazy.compactMap { button(identifier, in: $0) }.first
    }

    // The existing editor only replaces an original. There is no injectable destination picker yet.
    func testNativeSavePanelOffersAFormatAccessoryForTheChosenDestination() throws {
        let panel = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyFrostUI/Panel", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: panel, includingPropertiesForKeys: nil)
        XCTAssertTrue(files.contains { $0.lastPathComponent == "PanelWindow.swift" }, "Expected native History sources")
        let sources = try files.filter {
            $0.pathExtension == "swift" &&
                ($0.lastPathComponent.hasPrefix("HistoryExport") || $0.lastPathComponent.hasPrefix("ClipExport"))
        }.map { try String(contentsOf: $0, encoding: .utf8) }
        let picker = try XCTUnwrap(sources.first { $0.contains("NSSavePanel()") },
                                   "History needs a system save panel for the user-selected copy")
        XCTAssertTrue(picker.contains(".accessoryView"), "Offer the compatible formats in the save panel")
        XCTAssertTrue(picker.contains(".allowedContentTypes"), "Constrain the destination to the chosen format")
    }
}
#endif
