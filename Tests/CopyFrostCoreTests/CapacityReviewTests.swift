// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyFrostCore

final class CapacityReviewTests: ClipStoreTestCase {
    private let base = Date(timeIntervalSince1970: 1_750_000_000)

    private func at(_ offset: Double) -> Date { base.addingTimeInterval(offset) }

    private func count() async throws -> Int {
        try await query.count(now: base)
    }

    private func capture(_ text: String, settings: AppSettings) async throws -> UUID {
        let before = Set(try await query.recent(limit: 500).map(\.id))
        let coordinator = CaptureCoordinator(settings: settings, store: store, classifier: Classifier(), crypto: crypto)
        await coordinator.handle(
            snapshot: InMemoryPasteboardSnapshot(changeCount: 1, payload: [PasteboardUTI.utf8PlainText: Data(text.utf8)]),
            sourceBundleID: nil, sourceAppName: nil
        )
        let added = Set(try await query.recent(limit: 500).map(\.id)).subtracting(before)
        XCTAssertLessThanOrEqual(added.count, 1)
        return try XCTUnwrap(added.first, "the copy just made is in History")
    }

    func testACopyAfterADamagedLimitRemovesNoMoreThanAFullHistoryWould() async throws {
        let suite = "test.copyfrost.limit.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(Data("damaged".utf8), forKey: "settings")
        let settingsStore = SettingsStore(defaults: defaults, key: "settings")
        var ids: [UUID] = []
        for offset in 0..<40 { ids.append(try await insertTextItem("note \(offset)", capturedAt: at(Double(offset)))) }

        let load = settingsStore.loadReporting()
        let settings = try settingsStore.restoringLimit(load.settings, after: load.report, unpinned: store.unpinnedCount())
        let added = try await capture("one more copy", settings: settings)
        let remaining = Set(try await query.recent(limit: 500).map(\.id))
        XCTAssertEqual(remaining, Set(ids.dropFirst() + [added]))
    }

    func testACopyMadeWithTheClockSetBackIsNotTheOneRemoved() async throws {
        let pin = try await insertTextItem("pinned", capturedAt: Date().addingTimeInterval(1_000), pinned: true)
        var ids: [UUID] = []
        for offset in 1...5 {
            ids.append(try await insertTextItem("note \(offset)", capturedAt: Date().addingTimeInterval(86_400 + Double(offset))))
        }
        var settings = AppSettings.default
        settings.maxItems = 5
        let added = try await capture("copied earlier than everything", settings: settings)
        let remaining = Set(try await query.recent(limit: 500).map(\.id))
        XCTAssertEqual(remaining, Set(ids.dropFirst() + [added, pin]))
    }

    private func expectRejected(_ plan: ClipStore.CapacityPlan, remaining: Int,
                                file: StaticString = #filePath, line: UInt = #line) async throws {
        do {
            _ = try await store.enforceCapacity(confirming: plan)
            XCTFail("A stale review must not remove anything", file: file, line: line)
        } catch ClipStore.ClearFailure.historyChanged {}
        let after = try await count()
        XCTAssertEqual(after, remaining, file: file, line: line)
    }

    func testVictimsFollowLastSeenThenIDAndIgnoreTheManualOrder() async throws {
        let tied = [try await insertTextItem("alpha", capturedAt: at(-30)),
                    try await insertTextItem("beta", capturedAt: at(-30))]
        let middle = try await insertTextItem("gamma", capturedAt: at(-20))
        let newest = try await insertTextItem("delta", capturedAt: at(-10))
        let oldest = tied.sorted { $0.uuidString < $1.uuidString }

        let display = try await query.recent(now: base).map(\.id)
        let last = try XCTUnwrap(display.last)
        let moved = try await store.move(id: last, to: newest, visibleIDs: display, now: base)
        XCTAssertTrue(moved)
        let reordered = try await query.recent(now: base).map(\.id)
        XCTAssertEqual(reordered.first, last, "positive control: the manual order changed")

        let plan = try await store.planCapacity(maxItems: 1)
        XCTAssertEqual(plan.victims.map(\.id), oldest + [middle])
        XCTAssertEqual(plan.victims.map(\.capturedAt), [at(-30), at(-30), at(-20)])
        let removed = try await store.enforceCapacity(confirming: plan)
        XCTAssertEqual(removed, oldest + [middle])
        let remaining = try await query.recent(now: base)
        XCTAssertEqual(remaining.map(\.id), [newest])
    }

    func testAPastedRecordIsSeenAgainButKeepsItsCaptureDate() async throws {
        let first = try await insertTextItem("alpha", capturedAt: at(-30))
        let second = try await insertTextItem("beta", capturedAt: at(-20))
        try await insertTextItem("gamma", capturedAt: at(-10))
        let row = try await query.deliveryRow(for: first, now: base)
        let revision = try XCTUnwrap(row?.revision)
        let used = try await store.recordSuccessfulPaste(id: first, revision: revision, now: base)
        XCTAssertTrue(used)

        let plan = try await store.planCapacity(maxItems: 2)
        XCTAssertEqual(plan.victims.map(\.id), [second])
        let wider = try await store.planCapacity(maxItems: 1)
        XCTAssertEqual(wider.victims.count, 2)
        XCTAssertFalse(wider.victims.contains { $0.id == first })
    }

    func testPinsAreNeverVictimsAndCountsDescribeTheRemainder() async throws {
        let pin = try await insertTextItem("alpha", primaryType: .credential, capturedAt: at(-50), pinned: true)
        let otherPin = try await insertTextItem("beta", capturedAt: at(-40), pinned: true)
        let first = try await insertTextItem("gamma", primaryType: .code, capturedAt: at(-30))
        let second = try await insertTextItem("delta", capturedAt: at(-20))
        try await insertTextItem("epsilon", capturedAt: at(-10))

        let plan = try await store.planCapacity(maxItems: 1)
        XCTAssertEqual(plan.limit, 1)
        XCTAssertEqual(plan.unpinnedCount, 3)
        XCTAssertEqual(plan.pinnedCount, 2)
        XCTAssertEqual(plan.removalCount, 2)
        XCTAssertEqual(plan.protectedCount, 0)
        XCTAssertFalse(plan.includesProtected)
        XCTAssertEqual(plan.victims.map(\.id), [first, second])
        XCTAssertEqual(plan.victims.map(\.type), [.code, .text])
        XCTAssertEqual(plan.victims.map(\.isProtected), [false, false])
        XCTAssertFalse(plan.victims.contains { $0.id == pin || $0.id == otherPin })
    }

    func testProtectedVictimsCarryNoKindSourceOrContent() async throws {
        let text = "Synthetic-Vault-Value"
        var ids: [UUID] = []
        let shapes: [(PrimaryType, Bool, Set<ClassifierLabel>)] = [
            (.credential, false, []), (.personalInfo, false, []), (.text, true, []),
            (.text, false, [.apiKey]), (.text, false, [.email]), (.text, false, [.ssn]), (.text, false, [.iban])
        ]
        for (offset, shape) in shapes.enumerated() {
            ids.append(try await insertTextItem(
                text, primaryType: shape.0, redacted: shape.1, labels: shape.2,
                sourceAppName: "VaultApp", capturedAt: at(Double(offset) - 100)
            ))
        }
        let manual = try await insertTextItem(text, sourceAppName: "VaultApp", capturedAt: at(-90))
        let reclassified = try await store.reclassifyAsCredential(id: manual, now: base)
        XCTAssertTrue(reclassified)
        let ordinary = try await insertTextItem("plain", primaryType: .link, capturedAt: at(-80))
        try await insertTextItem("kept", capturedAt: base)

        let plan = try await store.planCapacity(maxItems: 1)
        XCTAssertEqual(plan.victims.map(\.id), ids + [manual, ordinary])
        XCTAssertEqual(plan.protectedCount, 8)
        XCTAssertTrue(plan.includesProtected)
        for victim in plan.victims.dropLast() {
            XCTAssertNil(victim.type)
            XCTAssertTrue(victim.isProtected)
        }
        XCTAssertEqual(plan.victims.last?.type, .link)
        var dumped = ""
        dump(plan, to: &dumped)
        for secret in [text, "VaultApp", "credential", "personalInfo"] {
            XCTAssertFalse(dumped.contains(secret), "the plan holds metadata only")
        }
    }

    func testALimitThatRemovesNothingHasNoVictims() async throws {
        try await insertTextItem("alpha", primaryType: .credential)
        try await insertTextItem("beta")
        try await insertTextItem("gamma", pinned: true)
        for limit in [2, 3, 500] {
            let plan = try await store.planCapacity(maxItems: limit)
            XCTAssertTrue(plan.victims.isEmpty)
            XCTAssertEqual(plan.removalCount, 0)
            XCTAssertEqual(plan.protectedCount, 0)
            XCTAssertFalse(plan.includesProtected)
            XCTAssertEqual(plan.unpinnedCount, 2)
            XCTAssertEqual(plan.pinnedCount, 1)
            let removed = try await store.enforceCapacity(confirming: plan)
            XCTAssertTrue(removed.isEmpty)
        }
        for limit in [0, -1] {
            do {
                _ = try await store.planCapacity(maxItems: limit)
                XCTFail("An invalid limit must not plan a removal")
            } catch ClipStore.ClearFailure.historyChanged {}
        }
        let remaining = try await count()
        XCTAssertEqual(remaining, 3)
    }

    func testANewCaptureAPinOrAReclassificationMakesTheReviewStale() async throws {
        let oldest = try await insertTextItem("alpha", capturedAt: at(-30))
        let middle = try await insertTextItem("beta", capturedAt: at(-20))
        try await insertTextItem("gamma", capturedAt: at(-10))

        let beforeCapture = try await store.planCapacity(maxItems: 2)
        try await insertTextItem("delta", capturedAt: base)
        try await expectRejected(beforeCapture, remaining: 4)

        let beforePin = try await store.planCapacity(maxItems: 2)
        XCTAssertEqual(beforePin.victims.map(\.id), [oldest, middle])
        let pinned = try await store.setPinned(true, id: oldest, now: base)
        XCTAssertTrue(pinned)
        try await expectRejected(beforePin, remaining: 4)

        let beforeSecret = try await store.planCapacity(maxItems: 2)
        XCTAssertFalse(beforeSecret.includesProtected)
        let reclassified = try await store.reclassifyAsCredential(id: middle, now: base)
        XCTAssertTrue(reclassified)
        try await expectRejected(beforeSecret, remaining: 4)
        let fresh = try await store.planCapacity(maxItems: 2)
        XCTAssertEqual(fresh.victims.map(\.id), [middle])
        XCTAssertNil(fresh.victims.first?.type)
    }
}
