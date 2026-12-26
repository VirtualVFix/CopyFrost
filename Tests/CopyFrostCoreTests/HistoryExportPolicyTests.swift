// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import XCTest
import os
@testable import CopyFrostCore

final class HistoryExportPolicyTests: XCTestCase {
    private struct Gate: AuthGating {
        let decide: @Sendable () -> Bool

        func authenticate(reason: String) async -> Bool { decide() }
    }

    @MainActor
    func testFreshAuthenticationIsBoundToOneExportAndOneRevision() async {
        let id = UUID()
        let revision = UUID()
        let count = OSAllocatedUnfairLock(initialState: 0)
        let gate = Gate {
            count.withLock { $0 += 1 }
            return true
        }
        let ticket = OSAllocatedUnfairLock(initialState: true)
        let makeAccess = { @MainActor in
            HistoryExportAccess.requiringAuthentication(
                id: id, revision: revision, gate: gate, ifCurrent: { ticket.withLock { $0 } },
                isSelected: { true }, willCommit: { _ in true }
            )
        }
        let first = makeAccess()
        XCTAssertFalse(first.isRevealed(id, revision))
        let wrongItem = await first.authorizeReveal(UUID(), revision)
        let wrongRevision = await first.authorizeReveal(id, UUID())
        XCTAssertFalse(wrongItem || wrongRevision)
        XCTAssertEqual(count.withLock { $0 }, 0)
        let authorized = await first.authorizeReveal(id, revision)
        XCTAssertTrue(authorized && first.isRevealed(id, revision))
        XCTAssertFalse(first.isRevealed(UUID(), revision))
        XCTAssertFalse(first.isRevealed(id, UUID()))
        let next = makeAccess()
        XCTAssertFalse(next.isRevealed(id, revision))
        let authorizedAgain = await next.authorizeReveal(id, revision)
        XCTAssertTrue(authorizedAgain)
        XCTAssertEqual(count.withLock { $0 }, 2)
        ticket.withLock { $0 = false }
        XCTAssertFalse(first.isRevealed(id, revision))
        XCTAssertFalse(next.isRevealed(id, revision))
    }

    @MainActor
    func testFailedAuthenticationAndHiddenSelectionNeverGrantReveal() async {
        let id = UUID()
        let revision = UUID()
        let denied = HistoryExportAccess.requiringAuthentication(
            id: id, revision: revision, gate: Gate { false }, ifCurrent: { true },
            isSelected: { true }, willCommit: { _ in true }
        )
        let failed = await denied.authorizeReveal(id, revision)
        XCTAssertFalse(failed || denied.isRevealed(id, revision))
        let hidden = HistoryExportAccess.requiringAuthentication(
            id: id, revision: revision, gate: Gate { XCTFail("Unexpected authentication"); return true },
            ifCurrent: { true }, isSelected: { false }, willCommit: { _ in true }
        )
        let stale = await hidden.authorizeReveal(id, revision)
        XCTAssertFalse(stale || hidden.isRevealed(id, revision))
    }

    @MainActor
    func testRevocationDuringAuthenticationPreventsRevealAndDestinationCheck() async throws {
        let ticket = OSAllocatedUnfairLock(initialState: true)
        let id = UUID()
        let revision = UUID()
        let access = HistoryExportAccess.requiringAuthentication(
            id: id, revision: revision, gate: Gate {
                ticket.withLock { $0 = false }
                return true
            }, ifCurrent: { ticket.withLock { $0 } }, isSelected: { true },
            willCommit: { _ in XCTFail("No destination access after revocation"); return true }
        )
        let approved = await access.authorizeReveal(id, revision)
        XCTAssertFalse(approved)
        XCTAssertFalse(access.isRevealed(id, revision))
        let destination = try makeSyntheticDirectory().appendingPathComponent("Synthetic.png")
        XCTAssertFalse(access.willCommit(destination))
    }

    func testDestinationCheckRecognizesDirectoryAliasesAndAllowsDifferentFolders() throws {
        let root = try makeSyntheticDirectory()
        let watched = root.appendingPathComponent("Watched", isDirectory: true)
        let other = root.appendingPathComponent("Watched again", isDirectory: true)
        let alias = root.appendingPathComponent("Alias", isDirectory: true)
        try FileManager.default.createDirectory(at: watched, withIntermediateDirectories: false)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: watched)
        for folder in [watched, alias] {
            let url = folder.appendingPathComponent("Synthetic.png")
            XCTAssertEqual(HistoryExportDestinationPolicy.compare(url, watchedFolder: watched), .watched)
        }
        let allowed = other.appendingPathComponent("Synthetic.png")
        XCTAssertEqual(HistoryExportDestinationPolicy.compare(allowed, watchedFolder: watched), .allowed)
        let missing = root.appendingPathComponent("Absent", isDirectory: true)
        XCTAssertEqual(HistoryExportDestinationPolicy.compare(allowed, watchedFolder: missing), .unverified)
    }

    func testInactiveWatcherDoesNotResolveFolderGrantsAndUnverifiedActiveGrantFailsClosed() throws {
        let file = try makeSyntheticDirectory().appendingPathComponent("Synthetic.png")
        let folder = WatchedFolder(displayName: "Synthetic", bookmarkData: Data([1, 2, 3]))
        XCTAssertEqual(HistoryExportDestinationPolicy.check(file, watching: false, folders: [folder]), .allowed)
        XCTAssertEqual(HistoryExportDestinationPolicy.check(file, watching: true, folders: [folder]), .unverified)
        XCTAssertEqual(HistoryExportDestinationPolicy.check(file, watching: true, folders: []), .allowed)
    }

    func testInvalidFolderGrantBlocksOnlyEffectiveFolderCapture() async throws {
        let file = try makeSyntheticDirectory().appendingPathComponent("Synthetic.png")
        var settings = AppSettings.default
        settings.watchedFolders = [WatchedFolder(displayName: "Synthetic", bookmarkData: Data([1, 2, 3]))]
        settings.screenshotAutoCaptureEnabled = true
        settings.watchFolderVideos = false
        settings.captureClipboardImages = false
        settings.captureVideo = true
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let coordinator = CaptureCoordinator(settings: settings, store: store, classifier: Classifier(), crypto: crypto)

        func check(canCapture: Bool = true, full: Bool = false) -> HistoryExportDestinationPolicy {
            let watching = settings.shouldWatchFolders(
                canCapture: canCapture, historyFull: full, suspended: coordinator.isCaptureSuspended
            )
            return HistoryExportDestinationPolicy.check(file, watching: watching, folders: settings.activeWatchedFolders)
        }

        XCTAssertEqual(check(), .unverified)
        XCTAssertEqual(check(canCapture: false), .allowed)
        XCTAssertEqual(check(full: true), .allowed)
        let transition = coordinator.invalidatePendingCaptures()
        XCTAssertEqual(check(), .allowed)
        await coordinator.setSuspended(false, transition: transition)
        XCTAssertEqual(check(), .unverified)
        settings.captureMediaEnabled = false
        XCTAssertEqual(check(), .allowed)
        settings.captureMediaEnabled = true
        XCTAssertEqual(check(), .unverified)
        XCTAssertTrue(settings.screenshotAutoCaptureEnabled && settings.captureVideo)
        XCTAssertFalse(settings.watchFolderVideos || settings.captureClipboardImages)
        settings.screenshotAutoCaptureEnabled = false
        settings.watchFolderVideos = true
        XCTAssertEqual(check(), .allowed, "An image folder is not watched by the video switch")
        settings.watchedVideoFolders = settings.watchedFolders
        XCTAssertEqual(check(), .unverified)
        settings.watchFolderVideos = false
        XCTAssertEqual(check(), .allowed)
    }

    func testAFolderWatchedOnlyForVideosIsAWatchedExportDestinationUntilItsSwitchIsOff() throws {
        let root = try makeSyntheticDirectory()
        let folder = WatchedFolder(displayName: "Synthetic", bookmarkData: try FolderAccess.makeBookmark(for: root))
        var settings = AppSettings.default
        settings.watchedVideoFolders = [folder]
        let file = root.appendingPathComponent("Synthetic.png")

        func check() -> HistoryExportDestinationPolicy {
            let watching = settings.shouldWatchFolders(canCapture: true, historyFull: false, suspended: false)
            return HistoryExportDestinationPolicy.check(file, watching: watching, folders: settings.activeWatchedFolders)
        }

        settings.watchFolderVideos = true
        XCTAssertEqual(check(), .watched)
        settings.watchFolderVideos = false
        XCTAssertEqual(check(), .allowed)
        // Watching images elsewhere does not bring the switched-off video list back.
        settings.screenshotAutoCaptureEnabled = true
        XCTAssertEqual(check(), .allowed)
    }
}
