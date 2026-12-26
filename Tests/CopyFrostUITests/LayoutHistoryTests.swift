// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CryptoKit
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class LayoutHistoryTests: XCTestCase {
    private func row(id: UUID = UUID(), protected: Bool = false, pinned: Bool = false, proxy: FileAvailability? = nil,
                     unreadable: Bool = false) -> HistoryRow {
        HistoryRow(id: id, primaryType: proxy == nil ? .text : .file, sourceBundleID: nil,
                   sourceAppName: "Preview", capturedAt: Date(), expiresAt: nil, pinned: pinned,
                   redacted: protected, byteSize: 14, preview: "Synthetic text", labels: [], unreadable: unreadable,
                   hasPlainText: proxy == nil, quickNumber: 1, revision: UUID(), fileAvailability: proxy)
    }

    func testEditAndTransformCanBeEnabledTogetherOrSeparatelyOnEitherSurface() {
        for menu in [false, true] {
            var view = HistoryRowView(row: row(), isSelected: true, isMasked: false, inlineActions: true,
                                      rowButtons: menu ? .menu : .history, isMenu: menu,
                                      transformOptions: [ClipTransformOption(.builtin(.trimWhitespace))])
            let common: [InlineRowAction] = [.moveToSecure, .paste, .pin(pinned: false), .delete]
            XCTAssertEqual(view.visibleActions, menu ? [.transform] + common : common)
            view.rowButtons[.edit] = true
            view.rowButtons[.transform] = true
            XCTAssertEqual(view.visibleActions, [.transform, .edit] + common)
            view.rowButtons[.transform] = false
            XCTAssertEqual(view.visibleActions, [.edit] + common)
            view.rowButtons[.edit] = false
            XCTAssertEqual(view.visibleActions, common)
            view.rowButtons[.moveToSecrets] = false
            view.rowButtons[.pin] = false
            XCTAssertEqual(view.visibleActions, [.paste, .delete])
            view.pasteOnClick = true
            XCTAssertEqual(view.visibleActions, [.delete])
            view.inlineActions = false
            XCTAssertEqual(view.visibleActions, menu ? [.delete] : [])
        }
    }

    func testPanelForwardsBothOptInsWithAndWithoutTheSidePane() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let item = row()
        for pane in [false, true] {
            var settings = AppSettings.default
            settings.previewPaneEnabled = pane
            let model = HistoryPanelViewModel(query: query, settings: settings,
                                              availableTransforms: [.builtin(.trimWhitespace)])
            model.selectedID = item.id
            let panel = HistoryPanelView(viewModel: model)
            let common: [InlineRowAction] = [.moveToSecure, .paste, .pin(pinned: false), .delete]
                + (pane ? [] : [.more])
            XCTAssertEqual(panel.historyRow(item).visibleActions, common)
            settings.historyRowButtons[.edit] = true
            settings.historyRowButtons[.transform] = true
            model.setSettings(settings)
            XCTAssertEqual(panel.historyRow(item).visibleActions, [.transform, .edit] + common)
            model.isMaskedForRecording = true
            XCTAssertFalse(panel.historyRow(item).visibleActions.contains(.transform))
            XCTAssertFalse(panel.historyRow(item).visibleActions.contains(.edit))
        }
    }

    func testListLayoutAlwaysEndsTheChosenUnmaskedRowWithMore() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = false
        settings.inlineActions = false
        for button in RowButton.allCases { settings.historyRowButtons[button] = false }
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                          settings: settings)
        let panel = HistoryPanelView(viewModel: model)
        let item = row()
        XCTAssertTrue(panel.historyRow(item).visibleActions.isEmpty)
        model.selectedID = item.id
        XCTAssertEqual(panel.historyRow(item).visibleActions, [.more])

        // A covered row gains no button it did not have.
        let secret = row(protected: true)
        model.selectedID = secret.id
        XCTAssertFalse(panel.historyRow(secret).visibleActions.contains(.more))
        model.selectedID = item.id
        model.isMaskedForRecording = true
        XCTAssertFalse(panel.historyRow(item).visibleActions.contains(.more))
    }

    func testRowsFollowTheDensityAndKeepCodeToOneLine() {
        func lines(_ type: PrimaryType, _ density: RowDensity, menu: Bool = false) -> Int {
            let item = HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                                  capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                                  byteSize: 4, preview: "Synthetic", labels: [])
            return HistoryRowView(row: item, isSelected: false, isMasked: false, density: density,
                                  isMenu: menu).captionLines
        }
        XCTAssertEqual(lines(.text, .comfortable), 2)
        XCTAssertEqual(lines(.link, .comfortable), 2)
        XCTAssertEqual(lines(.code, .comfortable), 1)
        XCTAssertEqual(lines(.data, .comfortable), 1)
        XCTAssertEqual(lines(.code, .rich), 1)
        XCTAssertEqual(lines(.data, .rich), 1)
        XCTAssertEqual(lines(.text, .rich), 3)
        XCTAssertEqual(lines(.text, .compact), 1)
        XCTAssertEqual(lines(.text, .comfortable, menu: true), 1)
    }

    func testOnlyOpenColorRowsShowTheCopiedColor() {
        func color(_ preview: String, protected: Bool = false, masked: Bool = false) -> Color? {
            let item = HistoryRow(id: UUID(), primaryType: .color, sourceBundleID: nil, sourceAppName: nil,
                                  capturedAt: Date(), expiresAt: nil, pinned: false, redacted: protected,
                                  byteSize: 7, preview: preview, labels: [])
            return HistoryRowView(row: item, isSelected: false, isMasked: masked).swatch
        }
        XCTAssertEqual(color("#0A84FF"), PreviewText.swatch("#0A84FF"))
        XCTAssertNotNil(color("#0A84FF"))
        XCTAssertNil(color("#0A84FF", protected: true))
        XCTAssertNil(color("#0A84FF", masked: true))
        XCTAssertNil(color("not a color"))
    }

    func testSearchMarksUnderlineWithoutChangingTheWeight() {
        let marked = [HistoryMatch.styled("Rate limiter", needle: "rate"),
                      PreviewText.styled("Rate limiter", syntax: nil, search: "rate")]
        for result in marked {
            let runs = result.runs.filter { run in
                let fill: Color? = run.backgroundColor
                return fill != nil
            }
            XCTAssertEqual(runs.map { String(result.characters[$0.range]) }, ["Rate"])
            for run in runs {
                let underline: Text.LineStyle? = run.underlineStyle
                XCTAssertNotNil(underline)
                XCTAssertNil(run.inlinePresentationIntent)
            }
        }
    }

    func testOnlyOpenLinkRowsGetLinkStyleAndSearchKeepsIt() {
        func link(_ type: PrimaryType, protected: Bool = false) -> HistoryRow {
            HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: Date(), expiresAt: nil, pinned: false, redacted: protected,
                       byteSize: 4, preview: "https://example.org/review/42", labels: [])
        }
        XCTAssertTrue(ClipCaption.showsLink(link(.link), masked: false))
        XCTAssertFalse(ClipCaption.showsLink(link(.link), masked: true))
        XCTAssertFalse(ClipCaption.showsLink(link(.link, protected: true), masked: false))
        XCTAssertFalse(ClipCaption.showsLink(link(.text), masked: false))

        let ink = Color(.sRGB, red: 7/255, green: 104/255, blue: 206/255)
        for needle in ["", "review"] {
            let result = HistoryMatch.styled("https://example.org/review/42", needle: needle, link: ink)
            XCTAssertTrue(result.runs.allSatisfy { run in
                let color: Color? = run.foregroundColor
                let underline: Text.LineStyle? = run.underlineStyle
                return color == ink && underline != nil
            }, needle)
            let marked = result.runs.filter { run in
                let background: Color? = run.backgroundColor
                return background != nil
            }.map { String(result[$0.range].characters) }
            XCTAssertEqual(marked, needle.isEmpty ? [] : ["review"])
        }
    }

    func testInlineMasterKeepsOnlyEnabledLegacyControlsAndLeavesMenuIndependent() {
        var view = HistoryRowView(row: row(pinned: true), isSelected: true, isMasked: false,
                                  inlineActions: false, transformOptions: [ClipTransformOption(.builtin(.trimWhitespace))])
        view.rowButtons[.edit] = true
        view.rowButtons[.transform] = true
        XCTAssertEqual(view.visibleActions, [.paste, .pin(pinned: true)])
        view.rowButtons[.pin] = false
        view.rowButtons[.paste] = false
        XCTAssertTrue(view.visibleActions.isEmpty)
        view.isMenu = true
        XCTAssertEqual(view.visibleActions, [.transform, .edit, .moveToSecure, .delete])
        XCTAssertEqual(MenuBarPopoverModel().menuRowButtons, .menu)
    }

    func testPinnedRowReservesTheDeleteSlotExactlyWhenHoverCanShowDelete() {
        for protected in [false, true] {
            for inline in [false, true] {
                let item = row(protected: protected, pinned: true)
                var idle = HistoryRowView(row: item, isSelected: false, isMasked: false, inlineActions: inline)
                let active = HistoryRowView(row: item, isSelected: true, isMasked: false, inlineActions: inline)
                XCTAssertEqual(idle.visibleActions, [.pin(pinned: true)])
                XCTAssertEqual(active.visibleActions.contains(.delete), protected || inline)
                XCTAssertEqual(idle.reservesDeleteSlot, active.visibleActions.contains(.delete))
                XCTAssertFalse(active.reservesDeleteSlot)
                idle.rowButtons[.delete] = false
                XCTAssertFalse(idle.reservesDeleteSlot)
                idle.rowButtons[.delete] = true
                idle.rowButtons[.pin] = false
                XCTAssertFalse(idle.reservesDeleteSlot)
            }
        }
    }

    func testMaskedActionSlotsDoNotMoveWhenPasteAndMoreAppearOnHover() {
        for pinned in [true, false] {
            for mask in 0..<16 {
                let item = row(pinned: pinned)
                var idle = HistoryRowView(row: item, isSelected: false, isMasked: true, inlineActions: true,
                                          recordingMaskEnabled: true)
                var active = HistoryRowView(row: item, isSelected: true, isMasked: true, inlineActions: true,
                                            recordingMaskEnabled: true)
                for (index, action) in [RowButton.reveal, .paste, .pin, .more].enumerated() {
                    let enabled = mask & (1 << index) != 0
                    idle.rowButtons[action] = enabled
                    active.rowButtons[action] = enabled
                }
                XCTAssertEqual(idle.actionSlots, active.visibleActions)
                XCTAssertEqual(active.actionSlots, active.visibleActions)
                XCTAssertTrue(idle.visibleActions.allSatisfy { active.visibleActions.contains($0) })
                XCTAssertFalse(idle.visibleActions.contains(.paste))
                XCTAssertFalse(idle.visibleActions.contains(.more))
            }
        }
    }

    func testRetainedPopoverCommandsRejectReplacementConcealAndMaskTransitions() {
        let item = row()
        let shown = MenuBarPopoverModel(recentClips: [item])
        let target = shown.actionTarget(for: item)
        let now = Date()
        XCTAssertTrue(shown.permits(target, at: now))
        XCTAssertFalse(shown.permits(nil, at: now))
        XCTAssertFalse(MenuBarPopoverModel(recentClips: [row(id: item.id)]).permits(target, at: now))
        XCTAssertFalse(MenuBarPopoverModel(recentClips: [item], isLocked: true).permits(target, at: now))
        XCTAssertTrue(MenuBarPopoverModel(recentClips: [item], paused: true).permits(target, at: now))
        XCTAssertTrue(MenuBarPopoverModel(recentClips: [item], awaitingSetup: true).permits(target, at: now))
        var masked = MenuBarPopoverModel(recentClips: [item], isMaskedForRecording: true,
                                         selectedClipID: item.id, revealedClipID: item.id)
        XCTAssertFalse(masked.permits(target, at: now))
        let hide = masked.actionTarget(for: item)
        XCTAssertTrue(masked.permits(hide, at: now))
        masked.clearReveal()
        XCTAssertFalse(masked.permits(hide, at: now))
        XCTAssertTrue(masked.permits(masked.actionTarget(for: item), at: now))
        XCTAssertFalse(shown.permits(masked.actionTarget(for: item), at: now))
    }

    func testRecordingCanRevealOrdinaryMediaButNeverProtectedFilesWithoutText() {
        for menu in [false, true] {
            for protected in [false, true] {
                let media = row(protected: protected, proxy: .available)
                XCTAssertFalse(media.hasPlainText)
                XCTAssertFalse(media.canRevealInRow(recording: false))
                XCTAssertEqual(media.canRevealInRow(recording: true), !protected)
                for revealed in [false, true] {
                    let view = HistoryRowView(row: media, isSelected: true, isMasked: !revealed,
                                              inlineActions: true, isMenu: menu,
                                              recordingMaskEnabled: true, revealed: revealed)
                    XCTAssertEqual(view.visibleActions.contains(.reveal(revealed: revealed)), !protected)
                    XCTAssertFalse(view.visibleActions.contains(.location))
                }
            }
        }
        XCTAssertTrue(row(protected: true).canRevealInRow(recording: false))
        XCTAssertTrue(row(protected: true).canRevealInRow(recording: true))
        XCTAssertFalse(row(proxy: .deleted).canRevealInRow(recording: true))
    }

    func testAvailableProxyKeepsIndependentLocationOnBothSurfaces() {
        for menu in [false, true] {
            var view = HistoryRowView(row: row(proxy: .available), isSelected: true, isMasked: false,
                                      inlineActions: true, rowButtons: menu ? .menu : .history, isMenu: menu)
            view.rowButtons[.edit] = true
            view.rowButtons[.transform] = true
            XCTAssertEqual(view.visibleActions, [.location, .moveToSecure, .paste, .pin(pinned: false), .delete])
            view.rowButtons[.location] = false
            XCTAssertEqual(view.visibleActions, [.moveToSecure, .paste, .pin(pinned: false), .delete])
        }
    }

    func testHiddenPinnedAndMaskedActionsStayHiddenOutsideTheActiveCluster() {
        for selected in [true, false] {
            var view = HistoryRowView(row: row(pinned: true), isSelected: selected, isMasked: true,
                                      inlineActions: true, recordingMaskEnabled: true,
                                      transformOptions: [ClipTransformOption(.builtin(.trimWhitespace))])
            view.rowButtons[.edit] = true
            view.rowButtons[.transform] = true
            view.rowButtons[.more] = true
            XCTAssertEqual(view.visibleActions, selected
                ? [.reveal(revealed: false), .paste, .pin(pinned: true), .more]
                : [.reveal(revealed: false), .pin(pinned: true)])
            XCTAssertNil(view.visibleSource)
            view.rowButtons[.delete] = false
            XCTAssertEqual(view.visibleActions.contains(.more), selected)
            for button in [RowButton.reveal, .pin, .paste, .more] { view.rowButtons[button] = false }
            XCTAssertTrue(view.visibleActions.isEmpty)
            view.isMenu = true
            XCTAssertTrue(view.visibleActions.isEmpty)
        }
    }

    func testLocationAndPasteAreIndependentForMissingOriginals() {
        for menu in [false, true] {
            var view = HistoryRowView(row: row(proxy: .deleted), isSelected: true, isMasked: false,
                                      inlineActions: true, isMenu: menu)
            XCTAssertTrue(view.visibleActions.contains(.location))
            XCTAssertTrue(view.visibleActions.contains(.paste))
            XCTAssertFalse(view.row.isAvailable)
            XCTAssertFalse(view.visibleActions.contains(.moveToSecure))
            view.pasteOnClick = true
            XCTAssertFalse(view.visibleActions.contains(.paste))
            XCTAssertTrue(view.visibleActions.contains(.location))
            view.rowButtons[.location] = false
            XCTAssertFalse(view.visibleActions.contains(.location))
            let masked = HistoryRowView(row: view.row, isSelected: true, isMasked: true, inlineActions: true,
                                        isMenu: menu, recordingMaskEnabled: true)
            XCTAssertFalse(masked.visibleActions.contains(.location))
        }
    }

    func testUnreadableRowsDoNotReserveIneligibleActionSlots() {
        for menu in [false, true] {
            var view = HistoryRowView(row: row(unreadable: true), isSelected: true, isMasked: false,
                                      inlineActions: true, rowButtons: menu ? .menu : .history, isMenu: menu,
                                      transformOptions: [ClipTransformOption(.builtin(.trimWhitespace))])
            view.rowButtons[.transform] = true
            view.rowButtons[.edit] = true
            XCTAssertEqual(view.visibleActions, [.pin(pinned: false), .delete])
            view.rowButtons[.pin] = false
            view.rowButtons[.delete] = false
            XCTAssertTrue(view.visibleActions.isEmpty)
        }
    }

    func testHiddenButtonsLeaveMenuShortcutsAndAuthorizedTransformsAvailable() throws {
        let item = row()
        var choices = RowButtonPreferences.menu
        for button in RowButton.allCases { choices[button] = false }
        let transform = Transform.builtin(.trimWhitespace)
        let model = MenuBarPopoverModel(recentClips: [item], selectedClipID: item.id,
                                        availableTransforms: [transform], menuRowButtons: choices)
        XCTAssertEqual(model.menuRowButtons, choices)
        let menu = HistoryRowView(row: item, isSelected: false, isMasked: false, inlineActions: true,
                                  rowButtons: model.menuRowButtons, isMenu: true, transformOptions: model.transformOptions)
        XCTAssertTrue(menu.visibleActions.isEmpty)
        XCTAssertEqual(model.shortcutTarget(index: nil)?.id, item.id)
        let revision = try XCTUnwrap(item.revision)
        XCTAssertTrue(model.permitsTransform(transform.id, id: item.id, revision: revision, now: Date()))
        let masked = MenuBarPopoverModel(recentClips: [item], isMaskedForRecording: true,
                                         availableTransforms: [transform], menuRowButtons: choices)
        XCTAssertFalse(masked.permitsTransform(transform.id, id: item.id, revision: revision, now: Date()))
        var secret = HistoryRowView(row: row(protected: true), isSelected: true, isMasked: false,
                                    inlineActions: true, transformOptions: model.transformOptions)
        secret.rowButtons[.edit] = true
        secret.rowButtons[.transform] = true
        XCTAssertEqual(secret.visibleActions, [.reveal(revealed: false), .paste, .pin(pinned: false), .delete])
        XCTAssertNil(secret.visibleSource)
    }

    func testMatchesKeepTheRowInkAndWeightIncludingSourceAndLinkSubstrings() {
        for text in ["Preview", "https://example.org/review/42", "Review and REVIEW"] {
            let result = HistoryMatch.styled(text, needle: "review")
            let hits = result.runs.filter { run in
                let background: Color? = run.backgroundColor
                return background != nil
            }
            XCTAssertEqual(hits.map { String(result[$0.range].characters) },
                           text == "Review and REVIEW" ? ["Review", "REVIEW"] : ["review"])
            for hit in hits {
                let foreground: Color? = hit.foregroundColor
                XCTAssertNil(foreground)
                XCTAssertNil(hit.inlinePresentationIntent)
                XCTAssertEqual(hit.backgroundColor, Color(.sRGB, red: 246/255, green: 191/255, blue: 70/255, opacity: 0.28))
            }
            XCTAssertEqual(HistoryMatch.styled(text, needle: ""), AttributedString(text))
        }
    }

    func testPrefilledSearchStartsWithAnInsertionPointAndEmptySearchHasNoSelection() throws {
        let query = "Review 🪶"
        let full = NSRange(location: 0, length: query.utf16.count)
        let initial = try XCTUnwrap(HistoryPanelView.initialSearchSelection(query: query, current: full))
        XCTAssertEqual(initial, NSRange(location: query.utf16.count, length: 0))
        XCTAssertNil(HistoryPanelView.initialSearchSelection(query: query, current: NSRange(location: 1, length: 3)))
        XCTAssertNil(HistoryPanelView.initialSearchSelection(query: "a", current: full))
        XCTAssertNil(HistoryPanelView.initialSearchSelection(query: "", current: full))
    }
}
#endif
