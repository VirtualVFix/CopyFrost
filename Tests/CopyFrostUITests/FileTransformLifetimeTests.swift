// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Combine
import CopyFrostCore
import XCTest
@testable import CopyFrostUI

@MainActor
final class FileTransformLifetimeTests: XCTestCase {
    private func file(id: UUID = UUID(), revision: UUID = UUID(), availability: FileAvailability? = nil,
                      expires: Date? = nil) -> HistoryRow {
        HistoryRow(id: id, primaryType: .file, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: .distantPast, expiresAt: expires, pinned: false, redacted: false,
                   byteSize: 1, preview: "", labels: [], revision: revision,
                   fileAvailability: availability, hasFileURL: availability == nil)
    }

    private func panel(_ row: HistoryRow, strip: Bool = false, side: Bool = true) throws -> HistoryPanelViewModel {
        let vm = try CN91DeliveryFixture().model
        vm.settings.previewPaneEnabled = side
        vm.displayMode = strip ? .strip : .full
        vm.rows = [row]
        vm.select(row.id)
        if vm.allowsPeek { vm.togglePeek() }
        return vm
    }

    private func request(_ row: HistoryRow, in vm: HistoryPanelViewModel) throws -> @Sendable () -> Bool {
        var ticket: (@Sendable () -> Bool)?
        let trim = BuiltinTransform.trimWhitespace.id
        vm.onFileTransform = { selected, transform in
            XCTAssertEqual(selected, row)
            XCTAssertEqual(transform, trim)
            XCTAssertTrue(FileTransformSource.isSelected(selected, in: vm))
            ticket = vm.mediaReviewTicket()
        }
        defer { vm.onFileTransform = nil }
        vm.requestFileTransform(row.id, transform: trim)
        return try XCTUnwrap(ticket)
    }

    func testUnchangedPreviewSurvivesPreparationAndUnrelatedRowUpdates() async throws {
        let row = file()
        let vm = try panel(row)
        defer { vm.panelDidHide() }
        let current = try request(row, in: vm)
        vm.rows = [file(), row]
        vm.select(row.id)
        await Task.yield()
        XCTAssertTrue(current())
        XCTAssertTrue(FileTransformSource.isSelected(row, in: vm))
    }

    func testReopeningSamePeekBeforePreparationReturnsRevokesOldRequest() async throws {
        for strip in [false, true] {
            let row = file()
            let vm = try panel(row, strip: strip, side: false)
            defer { vm.panelDidHide() }
            let current = try request(row, in: vm)
            let completion = Task { @MainActor in current() && FileTransformSource.isSelected(row, in: vm) }
            vm.togglePeek()
            XCTAssertFalse(FileTransformSource.isSelected(row, in: vm))
            vm.togglePeek()
            XCTAssertTrue(FileTransformSource.isSelected(row, in: vm))
            let accepted = await completion.value
            XCTAssertFalse(accepted)
            let fresh = try request(row, in: vm)
            XCTAssertTrue(fresh())
        }
    }

    func testStripPeekAndSidePreviewNeverInheritEachOthersReview() throws {
        let row = file(availability: .available)
        let vm = try panel(row, strip: true)
        defer { vm.panelDidHide() }
        let strip = try request(row, in: vm)
        vm.expandToFull()
        XCTAssertTrue(FileTransformSource.isSelected(row, in: vm))
        XCTAssertFalse(strip())
        let side = try request(row, in: vm)
        vm.settings.previewPaneEnabled = false
        vm.settings.previewPaneEnabled = true
        XCTAssertTrue(FileTransformSource.isSelected(row, in: vm))
        XCTAssertFalse(side())
        let reopened = try request(row, in: vm)
        vm.displayMode = .strip
        vm.togglePeek()
        XCTAssertTrue(FileTransformSource.isSelected(row, in: vm))
        XCTAssertFalse(reopened())
        XCTAssertFalse(strip())
    }

    func testRestoringChangedOrExpiredFileBeforeDeliveryCannotReviveTicket() throws {
        let id = UUID()
        let revision = UUID()
        let row = file(id: id, revision: revision, availability: .available)
        let vm = try panel(row)
        defer { vm.panelDidHide() }
        for replacement in [
            file(id: id, availability: .available),
            file(id: id, revision: revision, availability: .deleted),
            file(id: id, revision: revision, availability: .available, expires: .distantPast)
        ] {
            let current = try request(row, in: vm)
            XCTAssertTrue(current())
            vm.rows = [replacement]
            XCTAssertFalse(FileTransformSource.isSelected(row, in: vm))
            vm.rows = [row]
            XCTAssertTrue(FileTransformSource.isSelected(row, in: vm))
            XCTAssertFalse(current())
        }
    }

    func testOnlyAnUninterruptedPreviewHasALiveTicketAtThePreKeystrokeHide() throws {
        for interrupted in [false, true] {
            let row = file()
            let vm = try panel(row, strip: true)
            let current = try request(row, in: vm)
            var liveAtHide: Bool?
            let observation = vm.$isPanelHidden.dropFirst().sink { hidden in
                if hidden { liveAtHide = current() }
            }
            if interrupted {
                vm.togglePeek()
                vm.togglePeek()
            }
            vm.panelDidHide()
            observation.cancel()
            XCTAssertEqual(liveAtHide, !interrupted)
            XCTAssertFalse(current())
            let hidden = vm.mediaReviewTicket()
            XCTAssertTrue(hidden())
            vm.requestOpen()
            vm.panelDidHide()
            XCTAssertFalse(hidden())
        }
    }

    func testSelectionRoundTripMaskLockAndDismissalRevokeReview() throws {
        let row = file()
        let other = file()
        let vm = try panel(row)
        defer { vm.panelDidHide() }
        vm.rows = [row, other]
        let current = try request(row, in: vm)
        vm.select(other.id)
        vm.select(row.id)
        XCTAssertFalse(current())
        let revocations: [@MainActor (HistoryPanelViewModel) -> Void] = [
            { $0.isMaskedForRecording = true }, { $0.setLocked(true) }, { $0.panelDidHide() }
        ]
        for revoke in revocations {
            let model = try panel(row)
            defer { model.panelDidHide() }
            let ticket = try request(row, in: model)
            revoke(model)
            XCTAssertFalse(ticket())
        }
    }
}
