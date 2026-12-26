// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import XCTest
import os
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class CN91MenuExportAuthorizationTests: XCTestCase {
    func testOnlyNormalDismissalTransfersTheOriginalTicketUntilReopen() {
        let id = UUID()
        let revision = UUID()
        let generation = OSAllocatedUnfairLock(initialState: 0)
        let approval = MenuExportAuthorization(id: id, revision: revision) { generation.withLock { $0 == 0 } }
        XCTAssertFalse(approval.permitsDismissedExport)
        XCTAssertTrue(approval.dismiss(selection: id, revision: revision, policyAllows: true) {
            generation.withLock { $0 += 1 }
            return { generation.withLock { $0 == 1 } }
        })
        XCTAssertTrue(approval.permitsDismissedExport)
        generation.withLock { $0 += 1 }
        XCTAssertFalse(approval.permitsDismissedExport)
        XCTAssertFalse(approval.dismiss(selection: id, revision: revision, policyAllows: true) {
            XCTFail("Reopening cannot renew a consumed approval")
            return { true }
        })
    }

    func testChangedOrRestoredSelectionCannotTransferRevokedApproval() {
        let id = UUID()
        let revision = UUID()
        func refused(_ selection: UUID?, _ version: UUID?, current: Bool = true, allowed: Bool = true) {
            let approval = MenuExportAuthorization(id: id, revision: revision) { current }
            XCTAssertFalse(approval.dismiss(selection: selection, revision: version, policyAllows: allowed) {
                XCTFail("A stale command requested a fresh ticket")
                return { true }
            })
            XCTAssertFalse(approval.permitsDismissedExport)
        }
        refused(nil, nil)
        refused(UUID(), revision)
        refused(id, UUID())
        refused(id, revision, current: false)
        refused(id, revision, allowed: false)
    }

    private struct Approve: AuthGating {
        func authenticate(reason: String) async -> Bool { true }
    }

    func testFreshSessionPermissionCannotReviveAnApprovedExportOfTheSameRevision() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CN91-\(UUID().uuidString)"))
        let session = HistorySession(defaults: defaults)
        let id = UUID()
        let revision = UUID()
        let access = HistoryExportAccess.requiringAuthentication(
            id: id, revision: revision, gate: Approve(), ifCurrent: session.commitPermission(),
            isSelected: { true }, willCommit: { _ in true }
        )
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("Synthetic.txt")
        let approved = await access.authorizeReveal(id, revision)
        XCTAssertTrue(approved && access.isRevealed(id, revision))
        XCTAssertTrue(access.willCommit(destination))

        session.invalidate()
        XCTAssertTrue(session.commitPermission()())
        XCTAssertFalse(access.isCurrent(id, revision))
        XCTAssertFalse(access.isRevealed(id, revision))
        XCTAssertFalse(access.willCommit(destination))
    }

    func testProtectedSaveTargetRequiresTheSameRevealedSelectionAndRevision() throws {
        let now = Date()
        func protectedRow(_ id: UUID) -> HistoryRow {
            HistoryRow(id: id, primaryType: .credential, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: now, expiresAt: nil, pinned: false, redacted: true,
                       byteSize: 1, preview: "", labels: [], hasPlainText: true, revision: UUID())
        }
        let first = protectedRow(UUID())
        let other = protectedRow(UUID())
        let rows = [first, other]
        let menu = MenuBarPopoverModel(recentClips: rows, selectedClipID: first.id, revealedClipID: first.id)
        let target = menu.actionTarget(for: first)
        let save = try XCTUnwrap(menu.saveAction(for: first, at: now))
        XCTAssertEqual(save, .saveToFile(first.id))
        XCTAssertTrue(menu.permits(save, target: target, at: now))

        let switched = MenuBarPopoverModel(recentClips: rows, selectedClipID: other.id, revealedClipID: first.id)
        let revised = MenuBarPopoverModel(recentClips: [protectedRow(first.id)],
                                          selectedClipID: first.id, revealedClipID: first.id)
        let reopened = MenuBarPopoverModel(recentClips: rows, selectedClipID: first.id)
        let masked = MenuBarPopoverModel(recentClips: rows, isMaskedForRecording: true,
                                         selectedClipID: first.id, revealedClipID: first.id)
        for stale in [switched, revised, reopened, masked] {
            XCTAssertFalse(stale.permits(save, target: target, at: now))
        }
    }

    // The executable's private delegate cannot be linked into the UI test target.
    func testSelectionPollingCannotIssueANewTicketAfterMenuStateWasCleared() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Sources/CopyFrostApp/AppDelegate+Export.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        let start = try XCTUnwrap(source.range(of: "func exportSelectionIsCurrent(")).upperBound
        let end = try XCTUnwrap(source[start...].range(of: "\n    }")).lowerBound
        let check = source[start..<end]
        XCTAssertTrue(check.contains("menuSelection == id"))
        XCTAssertTrue(check.contains("menuFeed[id] == attempt.revision"))
        XCTAssertFalse(check.contains("menuValidity.ticket()"),
                       "Only normal dismissal can transfer the original authorization before selection is cleared")
    }
}
#endif
