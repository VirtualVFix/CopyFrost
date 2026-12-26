// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

extension RowDeliveryWordingTests {
    func testStatusKeyboardCopyUsesThePresentedRevisionAndClipboardOnlyAction() throws {
        _ = NSApplication.shared
        let now = Date()
        let id = UUID()
        func credential() -> HistoryRow {
            HistoryRow(id: id, primaryType: .credential, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: now, expiresAt: nil, pinned: false, redacted: true,
                       byteSize: 4, preview: "", labels: [], revision: UUID())
        }
        let original = credential()
        for (automatic, title) in [(true, "Copy without pasting"), (false, "Copy original")] {
            let model = MenuBarPopoverModel(recentClips: [original], autoPasteEnabled: automatic)
            let menu = NSMenu()
            var requests: [MenuBarController.Action] = []
            var current = model
            var blocked = false
            let item = try XCTUnwrap(MenuBarController.copyOriginalItem(for: original, in: model) { action, target in
                if current.permitsDelivery(target, blocked: blocked, at: now) { requests.append(action) }
            })
            XCTAssertEqual(item.title, title)
            XCTAssertEqual(item.toolTip, "Copy the original without applying source app rules or pasting.")
            XCTAssertEqual(item.identifier?.rawValue, "menu.row.copyOriginal")
            menu.addItem(item)
            blocked = true
            menu.performActionForItem(at: 0)
            XCTAssertTrue(requests.isEmpty, "A drag must block activation.")
            blocked = false
            current.recentClips = [credential()]
            menu.performActionForItem(at: 0)
            XCTAssertTrue(requests.isEmpty, "A replacement with the same ID must invalidate the open command.")
            current = model
            menu.performActionForItem(at: 0)
            XCTAssertEqual(requests, [.copyWithoutPasting(id)])
        }
    }

    func testStatusMenuButtonUsesDeliverySettingEvenWhenMasked() throws {
        for (automatic, verb) in [(true, "Paste"), (false, "Copy")] {
            for masked in [false, true] {
                let model = MenuBarPopoverModel(recentClips: [row()], isMaskedForRecording: masked,
                                                autoPasteEnabled: automatic)
                let item = try XCTUnwrap(model.visibleRows.first)
                let target = model.actionTarget(for: item)
                let view = HistoryRowView(row: item, isSelected: false, isMasked: model.isMaskedForRecording,
                                          inlineActions: true, rowButtons: model.menuRowButtons,
                                          pasteOnClick: model.menuPasteOnSelect, autoPasteEnabled: model.autoPasteEnabled,
                                          isMenu: true, recordingMaskEnabled: model.isMaskedForRecording)
                checkButton(view, id: "menu.row.paste", title: verb, enabled: !masked)
                XCTAssertEqual(model.permitsDelivery(target, blocked: false, at: Date()), !masked)
                XCTAssertFalse(model.permitsDelivery(target, blocked: true, at: Date()))
            }
        }
    }

    func testDisabledRowHintsPreserveReasonAndDoNotOfferDelivery() throws {
        let missing = HistoryRow(id: UUID(), primaryType: .file, sourceBundleID: nil, sourceAppName: nil,
                                 capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                                 byteSize: 0, preview: "", labels: [], revision: UUID(), fileAvailability: .deleted)
        for menu in [false, true] {
            let view = HistoryRowView(row: missing, isSelected: true, isMasked: false, inlineActions: true,
                                      autoPasteEnabled: false, isMenu: menu)
            XCTAssertEqual(view.deliveryHint, "Locate the original before copying.")
            checkButton(view, id: menu ? "menu.proxy.paste" : "history.proxy.paste",
                        title: "Copy", enabled: false)
            let masked = HistoryRowView(row: row(), isSelected: true, isMasked: true, inlineActions: true,
                                        autoPasteEnabled: false, isMenu: menu, recordingMaskEnabled: true)
            XCTAssertFalse(masked.pasteEnabled)
            XCTAssertEqual(masked.deliveryHint, "Copy unavailable while masked")
        }
        let entries = RowMenuModel.sections(for: missing, isLocked: false, autoPasteEnabled: false).flatMap { $0 }
        XCTAssertFalse(entries.contains { ["paste", "paste-plain", "copy"].contains($0.id) })
        XCTAssertTrue(entries.contains { $0.action == .relinkProxy })
    }

    func testManualItemMenuAndPreviewMoreKeepRoutesAndShortcuts() throws {
        let item = row()
        let transforms: [Transform] = [.builtin(.trimWhitespace)]
        let menu = RowMenuModel.sections(for: item, isLocked: false, transforms: transforms, autoPasteEnabled: false)
        let more = PreviewMoreMenu.sections(row: item, locked: false, recording: false, revealed: false,
                                            transforms: transforms, canEdit: true, file: false,
                                            customExpiration: true, autoPasteEnabled: false)
        for sections in [menu, more] {
            let entries = sections.flatMap { $0 }
            let commands = entries.filter { ["paste", "paste-plain", "copy"].contains($0.id) }
            XCTAssertEqual(commands.map(\.id), ["paste", "paste-plain", "copy"])
            XCTAssertEqual(commands.map(\.title), ["Copy", "Copy as text", "Copy original"])
            XCTAssertEqual(commands.compactMap(\.action), [.paste, .pastePlainText, .copyWithoutPasting])
            XCTAssertEqual(commands.map(\.keyHint), [.returnKey, .optionReturn, nil])
            let transform = try XCTUnwrap(entries.first { $0.id == "transform" })
            XCTAssertEqual(transform.title, "Copy with transform")
            XCTAssertNil(transform.keyHint, "Repeat transform carries the hint")
            XCTAssertEqual(transform.submenu.compactMap(\.action), [.pasteWithTransform(BuiltinTransform.trimWhitespace.id)])
        }
    }

    func testManualProtectedMoreKeepsExplicitCopyOnlyWhenPermitted() {
        let secret = HistoryRow(id: UUID(), primaryType: .credential, sourceBundleID: nil, sourceAppName: nil,
                                capturedAt: Date(), expiresAt: nil, pinned: false, redacted: true,
                                byteSize: 0, preview: "", labels: [], hasPlainText: true, revision: UUID())
        func entries(locked: Bool = false, recording: Bool = false) -> [RowMenuEntry] {
            PreviewMoreMenu.sections(row: secret, locked: locked, recording: recording, revealed: false,
                                     transforms: [.builtin(.trimWhitespace)], canEdit: false, file: false,
                                     customExpiration: false, autoPasteEnabled: false).flatMap { $0 }
        }
        let delivery = entries().filter { ["paste", "paste-plain", "copy", "transform"].contains($0.id) }
        XCTAssertEqual(delivery.map(\.title), ["Copy"])
        XCTAssertEqual(delivery.compactMap(\.action), [.copyWithoutPasting])
        XCTAssertEqual(entries(recording: true).map(\.id), ["pin", "ttl", "delete"])
        XCTAssertTrue(entries(locked: true).isEmpty)
    }
}
#endif
