// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import XCTest
import CopyNestCore
@testable import CopyNestUI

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

    // The existing editor only replaces an original. There is no injectable destination picker yet.
    func testNativeSavePanelOffersAFormatAccessoryForTheChosenDestination() throws {
        let panel = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyNestUI/Panel", isDirectory: true)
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
