// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

/// One input turns bad at a time. Everything else stays as approved, so each rule has to refuse by itself.
final class DeliveryCheckTests: XCTestCase {
    private let approved = DeliveryCheck.Context(history: 7, transforms: .empty, autoPaste: true,
                                                 requiresAuthentication: true)

    private func refuses(after change: (inout DeliveryCheck.Context) -> Void) -> Bool {
        var now = approved
        change(&now)
        return !DeliveryCheck(approved: approved).allows(now, blocks: [])
    }

    func testUnchangedApprovalIsAllowed() {
        XCTAssertTrue(DeliveryCheck(approved: approved).allows(approved, blocks: []))
    }

    func testEveryBlockRefusesByItself() {
        for block in DeliveryCheck.Block.allCases {
            XCTAssertFalse(DeliveryCheck(approved: approved).allows(approved, blocks: [block]), "\(block)")
        }
    }

    func testAnyChangeInHistoryRefuses() { XCTAssertTrue(refuses { $0.history += 1 }) }

    func testAChangedTransformSetupRefuses() {
        XCTAssertTrue(refuses { $0.transforms.disabledBuiltins = [BuiltinTransform.terminalLayout.id] })
    }

    func testAChangedDeliveryChoiceRefuses() { XCTAssertTrue(refuses { $0.autoPaste = false }) }

    func testAChangedAuthenticationRuleRefuses() { XCTAssertTrue(refuses { $0.requiresAuthentication = false }) }

    // MARK: - The stored row

    private let revision = UUID()
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func allows(type: PrimaryType = .text, expires: TimeInterval? = 60, pinned: Bool = false,
                        unreadable: Bool = false, needsRecopy: Bool = false, proxy: FileAvailability? = nil,
                        storedRevision: UUID? = nil, approvedAsProtected: Bool = false) -> Bool {
        let row = HistoryRow(
            id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil, capturedAt: now,
            expiresAt: expires.map(now.addingTimeInterval), pinned: pinned, redacted: false, byteSize: 1,
            preview: "", labels: [], unreadable: unreadable, revision: storedRevision ?? revision,
            isProxy: proxy != nil, fileAvailability: proxy, requiresRecopy: needsRecopy
        )
        return DeliveryCheck.allows(row, revision: revision, protected: approvedAsProtected, at: now)
    }

    func testTheChosenRowIsAllowed() {
        XCTAssertTrue(allows())
        XCTAssertTrue(allows(expires: nil))
        XCTAssertTrue(allows(type: .credential, approvedAsProtected: true))
        XCTAssertTrue(allows(proxy: .available))
    }

    func testAnotherRevisionIsRefused() { XCTAssertFalse(allows(storedRevision: UUID())) }

    func testAnExpiredRowIsRefusedUnlessPinned() {
        XCTAssertFalse(allows(expires: -1))
        XCTAssertTrue(allows(expires: -1, pinned: true))
    }

    func testAnUnavailableRowIsRefused() {
        XCTAssertFalse(allows(unreadable: true))
        XCTAssertFalse(allows(needsRecopy: true))
        XCTAssertFalse(allows(proxy: .inBin))
    }

    func testAChangedProtectionIsRefusedInBothDirections() {
        XCTAssertFalse(allows(type: .credential))
        XCTAssertFalse(allows(approvedAsProtected: true))
    }
}
