// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CryptoKit
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class HistoryControlsTests: XCTestCase {
    func testColorReviewChoiceIsScopedToTheSelectedRevisionAndThisDeliveryOnly() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let bytes = Data("#0A84FF".utf8)
        let content = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)
        try await store.insert(ClipItem(contentRefs: [content], primaryType: .color, byteSize: bytes.count,
                                       contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID)))
        var choices: [TransformColorFormat?] = []
        var transforms: [TransformID?] = []
        weak var owner: HistoryPanelViewModel?
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
            onPaste: { _, _, id in choices.append(owner?.deliveryApproval?.colorFormat); transforms.append(id) },
            availableTransforms: TransformConfig.empty.availableTransforms())
        owner = vm
        await vm.reload()
        let row = try XCTUnwrap(vm.rows.first)
        let revision = try XCTUnwrap(row.revision)
        vm.select(row.id)
        vm.reviewColor(.cmyk, id: row.id, revision: UUID())
        XCTAssertTrue(choices.isEmpty)
        vm.reviewColor(.cmyk, id: row.id, revision: revision)
        XCTAssertEqual(choices, [.cmyk])
        XCTAssertEqual(transforms, [BuiltinTransform.colorFormat.id])
        XCTAssertNil(vm.deliveryApproval)
        vm.pasteRow(id: row.id, asPlainText: false)
        XCTAssertEqual(choices, [.cmyk, nil])
        vm.isMaskedForRecording = true
        vm.reviewColor(.rgb, id: row.id, revision: revision)
        vm.setLocked(true)
        vm.reviewColor(.rgb, id: row.id, revision: revision)
        XCTAssertEqual(choices.count, 2)
    }

    func testPillShowsPlainCountEvenForAnEmptyActiveFilter() {
        for count in [0, 1, 25, 5000] {
            let pill = CategoryPill(filter: .proxies, isSelected: true, count: count, onTap: {})
            XCTAssertEqual(pill.filter.label, "Proxies")
            XCTAssertEqual(pill.countText, String(count))
        }
    }

    func testPillReservesWidthForFourDigitCountsWithoutChangingHeight() {
        func size(_ count: Int) -> CGSize {
            let pill = CategoryPill(filter: .proxies, isSelected: count == 1, count: count, onTap: {})
            return NSHostingView(rootView: pill).fittingSize
        }
        let one = size(1)
        let many = size(5000)
        XCTAssertGreaterThan(many.width, one.width)
        XCTAssertGreaterThanOrEqual(one.height, 25)
        XCTAssertEqual(many.height, one.height, accuracy: 1)
    }

    func testStripMediaRemainsAvailableWithHistoryThumbnailsAndStripIconsOff() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let bytes = Data([1, 2, 3])
        let content = ContentRef(uti: "public.movie", storage: .inline(bytes), byteSize: bytes.count)
        try await store.insert(ClipItem(contentRefs: [content], primaryType: .video, byteSize: bytes.count,
                                        contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID)))
        var settings = AppSettings.default
        settings.showImageThumbnails = false
        settings.quickStripShowsIcons = false
        settings.previewPaneEnabled = false
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        await vm.reload()
        let row = try XCTUnwrap(vm.rows.first)
        let poster = NSImage(size: CGSize(width: 4, height: 4))
        var calls = 0
        vm.mediaThumbnail = { _ in calls += 1; return poster }
        let hidden = await vm.thumbnail(for: row)
        XCTAssertNil(hidden)
        XCTAssertEqual(calls, 0)
        vm.displayMode = .strip
        let shown = await vm.thumbnail(for: row)
        XCTAssertTrue(shown === poster)
        vm.setLocked(true)
        let locked = await vm.thumbnail(for: row)
        XCTAssertNil(locked)
        XCTAssertEqual(calls, 1)
    }

    func testAllAndProxiesLeadAndTheActiveFilterStaysReachable() {
        let visible = HistoryFilters.visible(active: .data, masked: false) { filter in
            [.text, .proxies, .music].contains(filter) ? 2 : 0
        }
        XCTAssertEqual(visible, [.all, .proxies, .text, .data, .music])
        XCTAssertEqual(HistoryFilters.visible(active: .all, masked: false) { _ in 0 }, [.all])
        XCTAssertEqual(HistoryFilters.visible(active: .proxies, masked: false) { _ in 0 }, [.all, .proxies])
        XCTAssertTrue(HistoryFilters.visible(active: .proxies, masked: true) { _ in
            XCTFail("Concealed controls must not request counts")
            return 0
        }.isEmpty)
    }

    func testNarrowFilterBarPagesInBothDirectionsAndStopsAtBounds() {
        let first = FilterViewport(offset: 0, width: 220, contentWidth: 650)
        XCTAssertFalse(first.before)
        XCTAssertTrue(first.after)
        let next = first.page(forward: true)
        XCTAssertGreaterThan(next, 0)
        XCTAssertLessThan(next, first.width)
        let middle = FilterViewport(offset: next, width: first.width, contentWidth: 650)
        XCTAssertTrue(middle.before && middle.after)
        XCTAssertEqual(middle.page(forward: false), 0)
        let last = FilterViewport(offset: 430, width: first.width, contentWidth: 650)
        XCTAssertFalse(last.after)
        XCTAssertTrue(last.before)
        XCTAssertEqual(last.page(forward: true), 430)
        XCTAssertLessThan(last.page(forward: false), 430)
        let wide = FilterViewport(offset: 0, width: 800, contentWidth: 650)
        XCTAssertFalse(wide.before || wide.after)
        XCTAssertEqual(wide.page(forward: true), 0)
    }

    func testMenuCommandsRespectVisibilityProtectionAndDrafts() {
        for request in [HistoryPanelRequest.focusSearch, .showViewOptions] {
            XCTAssertTrue(request.allowed(visible: true, locked: false, editing: false, masked: false))
            XCTAssertFalse(request.allowed(visible: false, locked: false, editing: false, masked: false))
            XCTAssertFalse(request.allowed(visible: true, locked: true, editing: false, masked: false))
            XCTAssertFalse(request.allowed(visible: true, locked: false, editing: true, masked: false))
            XCTAssertEqual(request.allowed(visible: true, locked: false, editing: false, masked: true),
                           request == .showViewOptions)
        }
        XCTAssertNotEqual(Notification.Name.copyNestShowViewOptions, .copyNestFocusSearch)
    }

    func testFocusedFilterOwnsActivationAndArrowsWhileFindStillWorks() {
        for key in [UInt16(36), 76, 49, 123, 124, 125, 126] {
            XCTAssertNil(PanelKeyCommand.resolve(key: key, characters: nil, flags: [], mode: .full,
                                                 editing: false, locked: false, filterFocused: true))
        }
        XCTAssertEqual(PanelKeyCommand.resolve(key: 3, characters: "f", flags: .command, mode: .full,
                                               editing: false, locked: false, filterFocused: true), .search)
        XCTAssertEqual(PanelKeyCommand.resolve(key: 49, characters: " ", flags: [], mode: .full,
                                               editing: false, locked: false), .peek)
        XCTAssertNil(PanelKeyCommand.resolve(key: 49, characters: " ", flags: [], mode: .full,
                                             editing: true, locked: false))
    }
}
#endif
