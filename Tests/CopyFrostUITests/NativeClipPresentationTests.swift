// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class NativeClipPresentationTests: XCTestCase {
    private func row(_ number: Int? = nil, type: PrimaryType = .text, pinned: Bool = false,
                     status: FileAvailability? = nil, unreadable: Bool = false,
                     protected: Bool = false, origin: SecretOrigin? = nil, expiry: Date? = nil) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: "Synthetic source",
                   capturedAt: Date(timeIntervalSince1970: 1_750_000_000), expiresAt: expiry,
                   pinned: pinned, redacted: protected, byteSize: 0, preview: "Synthetic preview",
                   labels: [], unreadable: unreadable, hasPlainText: type == .text,
                   quickNumber: number, revision: UUID(), fileAvailability: status, secretOrigin: origin)
    }

    func testMenuGroupsPinsBeforeLimitingEvenForLegacyManualOrder() {
        let rows = [row(3), row(4, pinned: true), row(9), row(10, pinned: true)]
        let grouped = MenuBarPopoverModel(recentClips: rows, menuRecentItemCount: 3)
        XCTAssertEqual(grouped.visibleRows.map(\.id), [rows[1].id, rows[3].id, rows[0].id])
        XCTAssertEqual(grouped.visibleRows.map(\.shortcutDigit), [4, nil, 3])
        let manual = MenuBarPopoverModel(recentClips: rows, menuRecentItemCount: 2, manualMenuOrder: true)
        XCTAssertEqual(manual.visibleRows.map(\.id), [rows[1].id, rows[3].id])
        XCTAssertEqual(manual.visibleRows.map(\.shortcutDigit), [4, nil])
        XCTAssertTrue(MenuBarPopoverModel(recentClips: rows, menuRecentItemCount: 0).visibleRows.isEmpty)
        let idle = MenuBarPopoverModel(recentClips: rows, paused: true, awaitingSetup: true)
        XCTAssertEqual(idle.visibleRows.map(\.id), [rows[1].id, rows[3].id, rows[0].id, rows[2].id])
    }

    func testCustomBindingsReplaceDefaultsAndKeepNavigationAndSearchEditing() {
        var preferences = ShortcutPreferences()
        preferences.bindings[.numbered] = LocalShortcut(key: "1–9", modifiers: .control)
        preferences.bindings[.pin] = LocalShortcut(key: "b", modifiers: .command)
        preferences.bindings[.paste] = LocalShortcut(key: "j", modifiers: .command)
        preferences.bindings[.remove] = LocalShortcut(key: "k", modifiers: .command)
        XCTAssertTrue(preferences.isValid)
        func key(_ code: UInt16, _ characters: String?, _ flags: NSEvent.ModifierFlags = [],
                 editing: Bool = false, mode: PanelDisplayMode = .full, locked: Bool = false) -> PanelKeyCommand? {
            PanelKeyCommand.resolve(key: code, characters: characters, flags: flags, mode: mode,
                                    editing: editing, locked: locked, preferences: preferences)
        }
        XCTAssertNil(key(35, "p", .command))
        XCTAssertEqual(key(11, "b", .command), .pin)
        XCTAssertNil(key(36, nil))
        XCTAssertEqual(key(38, "j", .command), .paste(index: nil, plain: false))
        XCTAssertNil(key(51, nil))
        XCTAssertNil(key(40, "k", .command, editing: true))
        XCTAssertEqual(key(40, "k", .command), .delete)
        XCTAssertNil(key(21, "4", .command))
        XCTAssertEqual(key(21, "4", .control), .paste(index: 3, plain: false))
        XCTAssertEqual(key(21, "4", mode: .strip), .paste(index: 3, plain: false))
        XCTAssertNil(key(21, "4", editing: true, mode: .strip))
        XCTAssertEqual(key(36, nil, locked: true), .unlock)
        XCTAssertNil(key(38, "j", .command, locked: true))
        XCTAssertNil(key(49, " ", editing: true))
        XCTAssertEqual(key(125, nil, .option), .reorder(1))
        XCTAssertNil(key(125, nil, .option, editing: true))
        XCTAssertEqual(key(53, nil), .close)
    }

    func testMenuShortcutResolvesAStableSlotAndRejectsAbsentBindings() {
        let regular = row(1)
        let pin = row(4, pinned: true)
        let model = MenuBarPopoverModel(recentClips: [regular, pin], selectedClipID: regular.id)
        XCTAssertEqual(model.shortcutTarget(index: 3)?.id, pin.id)
        XCTAssertEqual(model.shortcutTarget(index: 0)?.id, regular.id)
        XCTAssertEqual(model.shortcutTarget(index: nil)?.id, regular.id)
        XCTAssertNil(model.shortcutTarget(index: 1))
        XCTAssertNil(model.shortcutTarget(index: 9))
        XCTAssertNil(MenuBarPopoverModel(recentClips: [regular], isLocked: true).shortcutTarget(index: 0))
    }

    func testMenuRoutesOnlyExplicitClickModeToDelivery() {
        let live = row(4)
        let missing = row(5, type: .file, status: .unavailable)
        var actions: [MenuBarController.ClipAction] = []
        var deliveries: [UUID] = []
        for paste in [false, true] {
            let model = MenuBarPopoverModel(recentClips: [live, missing], menuPasteOnSelect: paste)
            let view = MenuBarPopoverContent(model: model, onAction: { action in
                guard case .pasteClip(let id) = action else { return XCTFail("Unexpected application command") }
                deliveries.append(id)
            }, onClipAction: { actions.append($0) })
            view.activateRow(live)
            view.activateRow(missing)
            view.activateRow(row(4))
            XCTAssertEqual(deliveries, paste ? [live.id] : [])
        }
        XCTAssertEqual(actions, [.select(live.id), .relinkProxy(missing.id), .relinkProxy(missing.id)])
        let order = HistoryRowView.inlineActionOrder(isSecretShaped: false, revealed: false,
                                                    pinned: false, pasteOnClick: true)
        XCTAssertFalse(order.contains(.paste))
        XCTAssertEqual(Array(order.suffix(2)), [.pin(pinned: false), .delete])
    }

    func testExpiredMenuRevealAndShortcutAreDroppedWhilePinnedRowsStay() {
        let expiry = Date(timeIntervalSince1970: 1_750_000_300)
        let first = row(1, protected: true, expiry: expiry)
        let pinned = row(4, pinned: true, expiry: expiry)
        var model = MenuBarPopoverModel(recentClips: [first, pinned], selectedClipID: first.id,
                                        revealedClipID: first.id, revealedText: "Synthetic")
        XCTAssertEqual(model.nextExpiry, expiry)
        model.removeExpired(at: expiry.addingTimeInterval(-1))
        XCTAssertNotNil(model.revealedText)
        model.removeExpired(at: expiry.addingTimeInterval(1))
        XCTAssertNil(model.nextExpiry)
        XCTAssertNil(model.revealedText)
        XCTAssertNil(model.shortcutTarget(index: 0))
        XCTAssertEqual(model.visibleRows.map(\.id), [pinned.id])
    }

    func testMenuRevealsOnlySelectedLiveIdentityAndDropsTheValueOnLock() {
        let first = row(1, protected: true)
        let second = row(2)
        for locked in [false, true] {
            for selected in [first.id, second.id] {
                let model = MenuBarPopoverModel(recentClips: [first, second], isMaskedForRecording: true,
                                                isLocked: locked, selectedClipID: selected,
                                                revealedClipID: first.id, revealedText: "Synthetic")
                XCTAssertEqual(model.revealedText != nil, !locked && selected == first.id)
                XCTAssertEqual(model.isRevealed(first), !locked && selected == first.id)
                XCTAssertFalse(model.isRevealed(second))
                if locked { XCTAssertTrue(model.visibleRows.isEmpty) }
            }
        }
    }

    func testProxyStatusBlocksStaleMediaAndFinderWithoutChangingType() {
        for (state, label) in [(FileAvailability.available, "Proxy"), (.inBin, "In Bin"),
                               (.deleted, "Deleted"), (.unavailable, "Unavailable")] {
            let item = row(7, type: .video, status: state)
            let available = state == .available
            XCTAssertEqual(item.proxyLabel(masked: false), label)
            XCTAssertNil(item.proxyLabel(masked: true))
            XCTAssertEqual(item.shortcutDigit, available ? 7 : nil)
            XCTAssertEqual(item.showsThumbnail(enabled: true, masked: false), available)
            let entries = RowMenuModel.sections(for: item, isLocked: false).flatMap { $0 }.compactMap(\.action)
            XCTAssertEqual(entries.contains(.paste), available)
            XCTAssertEqual(entries.contains(.copyWithoutPasting), available)
            XCTAssertEqual(entries.contains(.showInFinder), available)
            XCTAssertEqual(entries.contains(.relinkProxy), !available)
            let hidden = RowMenuModel.sections(for: item, isLocked: false, isMasked: true).flatMap { $0 }
            XCTAssertFalse(hidden.contains { $0.action == .showInFinder || $0.action == .relinkProxy })
            XCTAssertFalse(clipAccessibilityLabel(item, masked: true).contains("Synthetic"))
            XCTAssertFalse(clipAccessibilityLabel(item, masked: true).contains(label))
        }
    }

    func testPDFThumbnailsUseTheSameVisibilityPolicyAsOtherMedia() {
        func file(_ name: String?, proxy: FileAvailability? = nil, protected: Bool = false) -> HistoryRow {
            HistoryRow(id: UUID(), primaryType: .file, sourceBundleID: nil, sourceAppName: nil, capturedAt: Date(),
                       expiresAt: nil, pinned: false, redacted: protected, byteSize: 200, preview: "", labels: [],
                       fileName: proxy == nil ? name : nil, revision: UUID(), fileAvailability: proxy,
                       referenceName: proxy == nil ? nil : name)
        }
        // Public PDF pasteboard data can arrive without a name. Backed files require a verified PDF label.
        for item in [file(nil), file("Guide.PDF"), file("Guide.pdf", proxy: .available)] {
            XCTAssertTrue(item.showsThumbnail(enabled: true, masked: false))
            XCTAssertFalse(item.showsThumbnail(enabled: false, masked: false))
            XCTAssertFalse(item.showsThumbnail(enabled: true, masked: true))
        }
        for item in [file("Notes.txt"), file("Guide.pdf", protected: true), file(nil, proxy: .available),
                     file("Guide.pdf", proxy: .inBin), file("Guide.pdf", proxy: .deleted)] {
            XCTAssertFalse(item.showsThumbnail(enabled: true, masked: false))
        }
    }

    func testConcealmentAndPreferenceIndependentlyBlockMedia() {
        for type in [PrimaryType.image, .music, .video] {
            let item = row(9, type: type)
            XCTAssertTrue(item.showsThumbnail(enabled: true, masked: false))
            XCTAssertFalse(item.showsThumbnail(enabled: false, masked: false))
            XCTAssertFalse(item.showsThumbnail(enabled: true, masked: true))
            XCTAssertFalse(row(type: type, protected: true).showsThumbnail(enabled: true, masked: false))
            XCTAssertFalse(row(type: type, unreadable: true).showsThumbnail(enabled: true, masked: false))
        }
    }

    func testSecretEditingRequiresRevealAndAllOriginsOfferCorrectionUnlessCovered() {
        for origin in [SecretOrigin.manual, .automatic, .legacy] {
            let item = row(protected: true, origin: origin)
            for revealed in [false, true] {
                let actions = RowMenuModel.sections(for: item, isLocked: false, revealed: revealed)
                    .flatMap { $0 }.compactMap(\.action)
                XCTAssertEqual(actions.contains(.editItem), revealed)
                XCTAssertTrue(actions.contains(.moveOutOfSecrets))
                let covered = RowMenuModel.sections(for: item, isLocked: false, isMasked: true, revealed: revealed)
                    .flatMap { $0 }.compactMap(\.action)
                XCTAssertFalse(covered.contains(.moveOutOfSecrets))
                XCTAssertFalse(covered.contains(.editItem))
            }
        }
    }

    func testWholeUnitCountdownAndStrictUrgencyBoundaries() {
        let examples: [(TimeInterval, String, ClipTimeLabel.Urgency)] = [
            (0, "Expired", .urgent), (0.25, "left 1 sec", .urgent), (59.9, "left 59 sec", .urgent),
            (60, "left 1 min", .near), (299, "left 4 min", .near),
            (300, "left 5 min", .soon), (3599, "left 59 min", .soon),
            (3600, "left 1 hour", .normal), (7500, "left 2 hours", .normal),
            (86400, "left 1 day", .normal), (172800, "left 2 days", .normal)
        ]
        for (duration, text, urgency) in examples {
            XCTAssertEqual(ClipTimeLabel.remaining(duration), ClipTimeLabel(text: text, urgency: urgency))
        }
    }

    func testEachUrgencyHasTheStudiosInkAndWeight() throws {
        let studio: [(ClipTimeLabel.Urgency, Font.Weight, [Int]?, [Int]?)] = [
            (.normal, .regular, nil, nil),
            (.soon, .medium, [235, 209, 99], [121, 96, 0]),
            (.near, .semibold, [255, 163, 92], [163, 72, 0]),
            (.urgent, .bold, [255, 127, 121], [181, 33, 40])
        ]
        func bytes(_ color: Color?) throws -> [Int]? {
            guard let color else { return nil }
            let value = try XCTUnwrap(NSColor(color).usingColorSpace(.sRGB))
            return [value.redComponent, value.greenComponent, value.blueComponent].map { Int(($0 * 255).rounded()) }
        }
        for (urgency, weight, dark, light) in studio {
            XCTAssertEqual(urgency.weight, weight)
            XCTAssertEqual(try bytes(urgency.ink(.dark)), dark)
            XCTAssertEqual(try bytes(urgency.ink(.light)), light)
        }
    }

    func testARunningDeadlineCarriesTheTimerBesideItsText() {
        let expiry = Date(timeIntervalSinceNow: 29 * 86_400 + 3_600)
        func size(icon: Bool) -> CGSize {
            let view = DeadlineText(expiresAt: expiry, icon: icon).font(.system(size: 11.5)).fixedSize()
            return NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: 400, height: 100))
        }
        // A 12 pt timer and a 4 pt gap.
        XCTAssertEqual(size(icon: true).width, size(icon: false).width + 16, accuracy: 0.6)
    }

    func testTheLineUnderThePreviewCarriesTheTimerToo() {
        let item = row(expiry: Date(timeIntervalSinceNow: 29 * 86_400 + 3_600))
        func width(_ view: some View) -> CGFloat {
            NSHostingController(rootView: view.font(.system(size: 11.5)).fixedSize())
                .sizeThatFits(in: CGSize(width: 400, height: 100)).width
        }
        XCTAssertEqual(width(PreviewRetention(row: item, header: false)),
                       width(DeadlineText(expiresAt: item.expiresAt!)), accuracy: 0.6)
    }

    func testVisibleAgesShortenHoursOnly() {
        let examples: [(TimeInterval, String)] = [
            (59, "59 sec"), (120, "2 min"), (3600, "1 hr"), (10800, "3 hr"), (86400, "1 day"), (172800, "2 days")
        ]
        for (duration, text) in examples {
            XCTAssertEqual(ClipTimeLabel.duration(duration, compact: true), text)
        }
        XCTAssertEqual(ClipTimeLabel.duration(10800), "3 hours")
    }

    func testStripCuesIgnoreHiddenOuterPaddingButStillRevealClippedCards() {
        let area = CGSize(width: 980, height: 727)
        func cues(_ y: CGFloat) -> StripEdges {
            StripEdges(visible: CGRect(x: 0, y: y, width: 980, height: 510), content: area, horizontal: false)
        }
        XCTAssertFalse(cues(4).before)
        XCTAssertTrue(cues(8).before)
        XCTAssertFalse(cues(213).after)
        XCTAssertTrue(cues(209).after)
        let single = StripEdges(visible: CGRect(x: 3, y: 0, width: 806, height: 114),
                                content: CGSize(width: 812, height: 114), horizontal: true)
        XCTAssertTrue(single.before)
        XCTAssertTrue(single.after)
    }

    func testStripOverflowCuesFollowOnlyScrollableAxis() {
        let content = CGSize(width: 500, height: 360)
        let first = CGRect(x: 0, y: 0, width: 250, height: 360)
        let leading = StripEdges(visible: first, content: content, horizontal: true)
        XCTAssertFalse(leading.before)
        XCTAssertTrue(leading.after)
        XCTAssertEqual(StripEdges(visible: first, content: content, horizontal: false), StripEdges())
        let last = StripEdges(visible: first.offsetBy(dx: 250, dy: 0), content: content, horizontal: true)
        XCTAssertTrue(last.before)
        XCTAssertFalse(last.after)
        let middle = CGRect(x: 0, y: 100, width: 500, height: 150)
        let wrapped = StripEdges(visible: middle, content: content, horizontal: false)
        XCTAssertTrue(wrapped.before && wrapped.after)
        XCTAssertEqual(QuickStripView.size(rows: 0), QuickStripView.stripSize)
        XCTAssertEqual(QuickStripView.size(rows: 5), QuickStripView.size(rows: 4))
        for count in 2...4 {
            XCTAssertGreaterThan(QuickStripView.size(rows: count).height, QuickStripView.size(rows: count - 1).height)
        }
    }

    func testSplitReservesListAndPreviewWidths() {
        XCTAssertEqual(HistoryPanelView.listWidth(340, available: 720), 340)
        XCTAssertEqual(HistoryPanelView.listWidth(60, available: 720), 266)
        XCTAssertEqual(HistoryPanelView.listWidth(880, available: 720), 420)
    }

    func testDragMovesOnceAndRejectsEscapeStaleOrderOrOutsideDrop() {
        let drag = ClipReorder()
        let ids = [UUID(), UUID()]
        let viewport = CGRect(x: 0, y: 0, width: 100, height: 100)
        let frames = [ids[0]: CGRect(x: 0, y: 0, width: 100, height: 50),
                      ids[1]: CGRect(x: 0, y: 50, width: 100, height: 50)]
        func begin(_ y: CGFloat = 88) {
            drag.update(start: CGPoint(x: 30, y: 25), location: CGPoint(x: 30, y: y),
                        frames: frames, ids: ids, viewport: viewport, horizontal: false)
        }
        var moves: [[UUID]] = []
        begin()
        XCTAssertEqual(drag.edge, 1)
        XCTAssertEqual(drag.target, ids[1])
        drag.finish(ids: ids) { moves.append([$0, $1]) }
        begin()
        drag.cancel()
        begin()
        drag.finish(ids: ids) { moves.append([$0, $1]) }
        begin()
        drag.finish(ids: Array(ids.reversed())) { moves.append([$0, $1]) }
        begin(105)
        drag.finish(ids: ids) { moves.append([$0, $1]) }
        XCTAssertEqual(moves, [ids])
        XCTAssertFalse(drag.dragging)
        XCTAssertTrue(drag.blocksActivation)
    }

    func testNoticeGroupingPreservesDistinctIssuesAndConcealsNames() {
        let folder = NoticeEntry(notice: .watchedFolderAccessLost(folderID: UUID(), folderDisplayName: "Synthetic"))
        let image = NoticeEntry(notice: .oversizedImage(limitBytes: 100, sourceApp: "Synthetic"), state: .snoozed)
        let closed = NoticeEntry(notice: .screenRecordingNeeded(), state: .closed)
        let issues = NoticeSummary.unresolved([folder, folder, image, closed])
        XCTAssertEqual(issues.map(\.id), [folder.id, image.id])
        for entry in issues {
            let safe = entry.notice.concealedPresentation
            XCTAssertFalse(safe.message.contains("Synthetic"))
            XCTAssertFalse(safe.actions.contains { $0.title.contains("Synthetic") })
            XCTAssertEqual(safe.actions.map(\.id), entry.notice.actions.map(\.id))
        }
    }

    func testActivitySymbolsAreDistinct() {
        let activities = MenuBarController.Activity.allCases
        XCTAssertEqual(Set(activities.map(\.symbol)).count, activities.count)
    }
}
#endif
