// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import CryptoKit
import XCTest
@testable import CopyFrostUI

@MainActor
final class CN91ActivityExpiryTests: XCTestCase {
    func testTemporaryLastHourDropsRecordBeforeRetentionExpires() async throws {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = HistoryPanelExpiryReloadTests.MutableClock(start)
        let timer = HistoryPanelExpiryReloadTests.ExpirySchedulerSpy()
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let data = Data("Synthetic record".utf8)
        let part = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)
        let expiry = start.addingTimeInterval(600)
        let item = ClipItem(contentRefs: [part], primaryType: .text, capturedAt: start.addingTimeInterval(-59 * 60),
                            expiresAt: expiry, byteSize: data.count, contentHash: crypto.mac(data),
                            encryption: EncryptionMetadata(keyID: crypto.keyID))
        try await store.insert(item)
        var settings = AppSettings.default
        settings.activitySelections.filters = "basic"
        settings.allowMultipleFilterMatches = true
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                       settings: settings, now: { clock.now },
                                       scheduleReload: { timer.schedule($0, $1) })
        let slack = HistoryPanelViewModel.expiryReloadSlack
        await vm.reload()
        XCTAssertEqual(timer.scheduledDates, [expiry.addingTimeInterval(slack)])
        let choice = try XCTUnwrap(settings.historyCatalog.filters.first { $0.name == "Last hour" })
        let recent = try XCTUnwrap(vm.filter(for: choice.id))
        XCTAssertFalse(vm.chosenFilters.contains(recent))
        vm.activeFilter = recent
        await vm.searchTask?.value
        XCTAssertEqual(vm.rows.map(\.id), [item.id])
        XCTAssertEqual(timer.scheduledDates.last, start.addingTimeInterval(60 + slack))

        vm.activeFilter = .all
        XCTAssertEqual(timer.scheduledDates.last, expiry.addingTimeInterval(slack))
        vm.activeFilter = recent
        await vm.searchTask?.value
        XCTAssertEqual(timer.scheduledDates.last, start.addingTimeInterval(60 + slack))
        clock.now = start.addingTimeInterval(61)
        await timer.fire()
        await vm.searchTask?.value
        XCTAssertTrue(vm.rows.isEmpty)
        XCTAssertNil(vm.selectedID)
        XCTAssertEqual(timer.scheduledDates.last, expiry.addingTimeInterval(slack))
        vm.activeFilter = .all
        XCTAssertEqual(vm.rows.map(\.id), [item.id])
        clock.now = expiry.addingTimeInterval(1)
        await timer.fire()
        XCTAssertTrue(vm.rows.isEmpty)
        XCTAssertFalse(timer.hasPending)
    }
}
