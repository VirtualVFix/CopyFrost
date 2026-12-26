// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class HistoryLimitReviewTests: XCTestCase {
    private func plan(removing count: Int, protected: Bool = false) async throws -> ClipStore.CapacityPlan {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        for index in 0..<(5 + count) {
            let bytes = Data("synthetic \(index)".utf8)
            try await store.insert(ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: protected ? .credential : .text, byteSize: bytes.count, contentHash: crypto.mac(bytes),
                encryption: .init(keyID: crypto.keyID)
            ))
        }
        return try await store.planCapacity(maxItems: 5)
    }

    private static func openReview() -> NSWindow? {
        NSApplication.shared.windows.first { $0.accessibilityIdentifier() == "limit.review" && $0.contentViewController != nil }
    }

    private func reviewWindow() -> NSWindow? { Self.openReview() }

    func testAPlanThatRemovesNothingIsNeverConfirmed() async throws {
        let review = HistoryLimitReview()
        let nothing = try await plan(removing: 0)
        let answer = await review.ask(nothing, saved: 25, needsAuthentication: false, on: nil)
        XCTAssertFalse(answer)
        XCTAssertNil(reviewWindow())
    }

    func testDismissingAnswersNoAndDropsTheWindow() async throws {
        _ = NSApplication.shared
        let review = HistoryLimitReview()
        let two = try await plan(removing: 2)
        let asking = Task { await review.ask(two, saved: 25, needsAuthentication: true, on: nil) }
        _ = await reachedTestGate { self.reviewWindow() != nil }
        XCTAssertNotNil(reviewWindow())
        // A second request cannot replace the question that is already open.
        let second = await review.ask(two, saved: 25, needsAuthentication: true, on: nil)
        XCTAssertFalse(second)
        XCTAssertNotNil(reviewWindow())
        review.dismiss()
        let answer = await asking.value
        XCTAssertFalse(answer)
        XCTAssertNil(reviewWindow())
        review.dismiss()
    }

    @MainActor private final class Probe {
        var current = true
        var prompts = 0
        var openWhilePrompting = false
        var listedWhilePrompting = false
        var result: HistoryLimitReview.Answer?
    }

    private struct Gate: AuthGating {
        let reply: @Sendable () async -> Bool
        func authenticate(reason: String) async -> Bool { await reply() }
    }

    private enum Policy { case none, protectedRecords, openingHistory }

    private func start(_ review: HistoryLimitReview, probe: Probe, gate: Gate, policy: Policy) async throws -> Task<Void, Never> {
        _ = NSApplication.shared
        var settings = AppSettings.default
        settings.requireTouchIDOnOpen = policy == .openingHistory
        settings.requireTouchIDForCredentials = policy != .none
        let plan = try await plan(removing: 2, protected: policy != .none)
        return Task { [settings] in
            probe.result = await review.confirm(plan, saved: 25, settings: settings, gate: gate, on: nil) { probe.current }
        }
    }

    /// Opens the review, runs `whileOpen`, then answers it.
    private func answer(_ apply: Bool, review: HistoryLimitReview = .init(), probe: Probe = .init(),
                        gate: Gate = .init { true }, policy: Policy = .none,
                        whileOpen: (HistoryLimitSummary) -> Void = { _ in }) async throws -> HistoryLimitReview.Answer? {
        let asking = try await start(review, probe: probe, gate: gate, policy: policy)
        _ = await reachedTestGate { self.reviewWindow() != nil }
        let window = try XCTUnwrap(reviewWindow())
        let host = try XCTUnwrap(window.contentViewController as? NSHostingController<HistoryLimitReviewView>)
        whileOpen(host.rootView.summary)
        host.rootView.answer(apply)
        await asking.value
        return probe.result
    }

    private func counting(_ probe: Probe, _ review: HistoryLimitReview) -> Gate {
        Gate {
            await MainActor.run {
                probe.prompts += 1
                probe.openWhilePrompting = review.isOpen
                probe.listedWhilePrompting = Self.openReview() != nil
            }
            return true
        }
    }

    private func asksForVerification(_ summary: HistoryLimitSummary) -> Bool {
        summary.facts.contains { $0.value.contains("Verification required") }
    }

    func testAChangeBehindTheReviewIsReportedOnlyAfterApply() async throws {
        let kept = try await answer(true)
        XCTAssertEqual(kept, .confirmed)
        for apply in [true, false] {
            let probe = Probe()
            let changed = try await answer(apply, probe: probe) { _ in probe.current = false }
            XCTAssertEqual(changed, apply ? .stale : .cancelled)
        }
    }

    func testAChangeDuringAuthenticationIsStaleAndARefusalIsNot() async throws {
        let refused = try await answer(true, gate: .init { false }, policy: .protectedRecords)
        XCTAssertEqual(refused, .cancelled)
        let probe = Probe()
        let changed = try await answer(true, probe: probe, gate: .init {
            await MainActor.run { probe.current = false }
            return true
        }, policy: .protectedRecords)
        XCTAssertEqual(changed, .stale)
    }

    func testHistoryThatOpensLockedAuthenticatesOnceBeforeTheList() async throws {
        let review = HistoryLimitReview()
        let probe = Probe()
        let answered = try await answer(true, review: review, probe: probe, gate: counting(probe, review),
                                        policy: .openingHistory) { summary in
            XCTAssertEqual(probe.prompts, 1, "The list appears only after authentication")
            XCTAssertFalse(self.asksForVerification(summary))
        }
        XCTAssertEqual(answered, .confirmed)
        XCTAssertEqual(probe.prompts, 1, "Apply does not ask again")
        XCTAssertTrue(probe.openWhilePrompting)
        XCTAssertFalse(probe.listedWhilePrompting)
        XCTAssertFalse(review.isOpen)
    }

    func testTheListStaysHiddenWithoutAuthentication() async throws {
        for refused in [true, false] {
            let review = HistoryLimitReview()
            let probe = Probe()
            let asking = try await start(review, probe: probe, gate: .init {
                await MainActor.run { if !refused { probe.current = false } }
                return !refused
            }, policy: .openingHistory)
            _ = await reachedTestGate { probe.result != nil || self.reviewWindow() != nil }
            XCTAssertNil(reviewWindow())
            review.dismiss()
            await asking.value
            XCTAssertEqual(probe.result, refused ? .cancelled : .stale)
            XCTAssertFalse(review.isOpen)
        }
    }

    func testQuitAndHistoryCanActUntilTheReviewIsSettled() async throws {
        let review = HistoryLimitReview()
        let probe = Probe()
        XCTAssertFalse(review.isOpen)
        let answered = try await answer(true, review: review, probe: probe, gate: counting(probe, review),
                                        policy: .protectedRecords) { summary in
            XCTAssertTrue(review.isOpen)
            XCTAssertEqual(probe.prompts, 0)
            XCTAssertTrue(self.asksForVerification(summary))
            // AppKit refuses Quit behind a sheet that keeps the default, without asking the app.
            XCTAssertEqual(self.reviewWindow()?.preventsApplicationTerminationWhenModal, false)
        }
        XCTAssertEqual(answered, .confirmed)
        XCTAssertEqual(probe.prompts, 1)
        XCTAssertTrue(probe.openWhilePrompting)
        XCTAssertFalse(review.isOpen)
        // Quit answers with Cancel, which wins over an Apply that comes too late.
        let quit = try await answer(true, review: review) { _ in review.dismiss() }
        XCTAssertEqual(quit, .cancelled)
        XCTAssertFalse(review.isOpen)
    }

    func testARecordDeletedBehindTheReviewRefusesTheOldPlan() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        for index in 0..<8 {
            let bytes = Data("synthetic \(index)".utf8)
            try await store.insert(ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: .text, byteSize: bytes.count, contentHash: crypto.mac(bytes),
                encryption: .init(keyID: crypto.keyID)
            ))
        }
        let plan = try await store.planCapacity(maxItems: 5)
        let rows = try await HistoryQuery(dbQueue: store.dbQueue, crypto: crypto).recent(limit: 10)
        let survivor = try XCTUnwrap(rows.first)
        let revision = try XCTUnwrap(survivor.revision)
        let deleted = try await store.delete(id: survivor.id, expectedRevision: revision)
        XCTAssertTrue(deleted)
        do {
            _ = try await store.enforceCapacity(confirming: plan)
            XCTFail("The confirmed plan no longer describes History")
        } catch ClipStore.ClearFailure.historyChanged {}
        let left = try await store.planCapacity(maxItems: 1)
        XCTAssertEqual(left.unpinnedCount, 7)
    }

    func testOnlyAnotherLimitEndsTheReceipt() {
        let fifty = { () -> AppSettings in var next = AppSettings.default; next.maxItems = 50; return next }()
        var other = fifty
        other.quickStripShowsIcons.toggle()
        XCTAssertEqual(historyLimitReceipt("Receipt", from: fifty, to: other), "Receipt")
        other.maxItems = 100
        XCTAssertNil(historyLimitReceipt("Receipt", from: fifty, to: other))
        XCTAssertNil(historyLimitReceipt(nil, from: fifty, to: fifty))
    }

    func testTheAppUsesTheReviewAndLockStateForQuitHistoryAndSettings() throws {
        let app = try appSource("AppDelegate")
        let quit = try XCTUnwrap(app.range(of: "func applicationShouldTerminate("))
        let quitBody = app[quit.upperBound...].prefix(700)
        XCTAssertTrue(quitBody.contains("!applyingLimit"))
        XCTAssertTrue(quitBody.contains("limitReview.dismiss()"))
        let mutate = try XCTUnwrap(app.range(of: "func mutate("))
        XCTAssertTrue(app[mutate.upperBound...].prefix(500).contains("!applyingLimit"))
        let refresh = try XCTUnwrap(app.range(of: "func refreshMenuBarCount("))
        let refreshBody = app[refresh.upperBound...].prefix(2_000)
        XCTAssertTrue(refreshBody.contains("if locked && historyCounts != nil { historyCounts = nil }"))
        XCTAssertTrue(refreshBody.contains("if self?.popoverIsLocked != false { counts = nil }"))
        XCTAssertTrue(app.contains("limitReceipt = historyLimitReceipt(limitReceipt, from: previous, to: settings)"))
    }

    func testADamagedLimitIsReplacedBeforeAnythingCanCapture() throws {
        let app = try appSource("AppDelegate")
        let restore = try XCTUnwrap(app.range(of: """
                settings = try settingsStore.restoringLimit(settings, after: settingsLoad.report, unpinned: store.unpinnedCount())
        """))
        let fresh = try XCTUnwrap(app.range(of: "if firstLaunch { settings = .fresh }"))
        XCTAssertLessThan(fresh.upperBound, restore.lowerBound)
        for reader in ["let coordinator = CaptureCoordinator(", "PasteboardPoller(settings: settings)", "ScreenshotWatcher("] {
            let use = try XCTUnwrap(app.range(of: reader), reader)
            XCTAssertLessThan(restore.upperBound, use.lowerBound, reader)
        }
    }

    private func appSource(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appending(path: "Sources/CopyFrostApp/\(name).swift"), encoding: .utf8)
    }
}
