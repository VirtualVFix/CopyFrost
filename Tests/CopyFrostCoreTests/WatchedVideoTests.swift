// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import XCTest
@testable import CopyFrostCore

final class WatchedVideoTests: ClipStoreTestCase {
    private let folder = WatchedFolder(displayName: "Fixture", bookmarkData: Data())

    private var shared: AppSettings {
        var settings = AppSettings.default
        settings.screenshotAutoCaptureEnabled = true
        settings.watchFolderVideos = true
        settings.watchedFolders = [folder]
        settings.watchedVideoFolders = [folder]
        settings.captureClipboardImages = false
        settings.captureVideo = false
        settings.captureFiles = false
        return settings
    }

    func testSharedFolderCapturesNewImageAndVideoOnceWithClipboardOff() async throws {
        let directory = try makeSyntheticDirectory()
        try Data(count: 12).write(to: directory.appendingPathComponent("existing.mov"))
        let captures = CaptureRecorder()
        // Keep the random temporary path from masking the row needed for the preview check.
        let coordinator = CaptureCoordinator(
            settings: shared, store: store, classifier: Classifier(minHighEntropyLength: .max), crypto: crypto,
            onCapture: { captures.record($0) }
        )
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: shared, directURL: directory, folder: folder,
            stabilizationWait: {}
        )
        let movie = directory.appendingPathComponent("new.MOV")
        try Data(count: 16).write(to: movie)
        try makeFakePNG().write(to: directory.appendingPathComponent("new.png"))
        for name in ["audio.mp3", "audio.m4a", "note.txt", ".hidden.mp4"] {
            try Data(count: 16).write(to: directory.appendingPathComponent(name))
        }
        let outside = try makeSyntheticDirectory().appendingPathComponent("outside.mp4")
        try Data(count: 16).write(to: outside)
        try FileManager.default.createSymbolicLink(at: directory.appendingPathComponent("link.mp4"),
                                                   withDestinationURL: outside)
        try FileManager.default.linkItem(at: outside, to: directory.appendingPathComponent("hardlink.mp4"))
        await watcher.pumpForTesting(folderID: folder.id)
        await watcher.pumpForTesting(folderID: folder.id)

        let rows = try await query.recent()
        XCTAssertEqual(rows.filter { $0.primaryType == .image }.count, 1)
        XCTAssertEqual(captures.commits, 2)
        XCTAssertEqual(rows.count, 2)
        let row = try XCTUnwrap(rows.first { $0.primaryType == .video })
        XCTAssertTrue(rows.allSatisfy { $0.isProxy && $0.isAvailable && !$0.hasFileURL })
        XCTAssertTrue(row.fileName == nil && row.preview.isEmpty && !row.hasPlainText)
        let revision = try XCTUnwrap(row.revision)
        let media = try await query.mediaPreview(for: row.id, revision: revision)
        guard case .proxy(let reference) = media else { return XCTFail("Missing video proxy") }
        XCTAssertEqual(reference.revision, try FileResolver.inspect(movie).0)
        try Data(count: 24).write(to: movie, options: .atomic)
        let stale = try await query.mediaPreview(for: row.id, revision: revision)
        XCTAssertNil(stale)
    }

    func testWatchConsentDoesNotEnableUnverifiedVideoOffers() async throws {
        var settings = shared
        settings.captureFiles = true
        let skips = SkipRecorder()
        let coordinator = CaptureCoordinator(
            settings: settings, store: store, classifier: Classifier(), crypto: crypto,
            onSkip: { reason, _ in skips.record(reason) }
        )
        let movie = try makeSyntheticDirectory().appendingPathComponent("sample.mp4")
        try Data(count: 16).write(to: movie)
        let offer = InMemoryPasteboardSnapshot(
            changeCount: 1, payload: [PasteboardUTI.fileURL: Data(movie.absoluteString.utf8)]
        )
        for gate in [true, false] {
            await coordinator.handle(snapshot: offer, sourceBundleID: nil, sourceAppName: nil, gateClipboardImages: gate)
        }
        XCTAssertEqual(skips.reasons, [.captureTypeDisabled, .captureTypeDisabled])
        let rows = try await query.recent()
        XCTAssertTrue(rows.isEmpty)
    }

    func testVideoSizeAndMediaProxyRulesNeverReadPayloads() async throws {
        let directory = try makeSyntheticDirectory()
        var settings = shared
        settings.maxImageBytes = 4
        settings.proxyPolicy = ProxyPolicy(thresholdBytes: 16, mediaTypes: [])
        let coordinator = CaptureCoordinator(settings: settings, store: store, classifier: Classifier(), crypto: crypto)
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: settings, directURL: directory, folder: folder,
            readFile: { _, _ in XCTFail("Video payload read"); return nil }, stabilizationWait: {}
        )
        try Data(count: 15).write(to: directory.appendingPathComponent("small.mp4"))
        await watcher.pumpForTesting(folderID: folder.id)
        let ordinary = try await query.recent()
        XCTAssertEqual(ordinary.map(\.isProxy), [false])
        try Data(count: 16).write(to: directory.appendingPathComponent("equal.m4v"))
        await watcher.pumpForTesting(folderID: folder.id)
        let threshold = try await query.recent()
        XCTAssertEqual(threshold.filter(\.isProxy).count, 1)

        settings.proxyPolicy = ProxyPolicy(largeFilesEnabled: false, mediaTypes: [.video])
        await coordinator.updateSettings(settings)
        await watcher.updateSettings(settings)
        try Data(count: 12).write(to: directory.appendingPathComponent("small.mpeg"))
        await watcher.pumpForTesting(folderID: folder.id)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.primaryType), [.video, .video, .video])
        XCTAssertEqual(rows.filter(\.isProxy).count, 2)
    }

    func testOptInAndResumeBaselineExistingVideos() async throws {
        let directory = try makeSyntheticDirectory()
        var settings = shared
        settings.watchFolderVideos = false
        settings.captureVideo = true
        let waits = ResolveRecorder()
        let coordinator = CaptureCoordinator(settings: settings, store: store, classifier: Classifier(), crypto: crypto)
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: settings, directURL: directory, folder: folder,
            stabilizationWait: { waits.record() }
        )
        try Data(count: 8).write(to: directory.appendingPathComponent("before.mp4"))
        await watcher.pumpForTesting(folderID: folder.id)
        try Data(count: 8).write(to: directory.appendingPathComponent("unseen.mov"))
        settings.watchFolderVideos = true
        await coordinator.updateSettings(settings)
        await watcher.updateSettings(settings)
        await watcher.pumpForTesting(folderID: folder.id)
        await watcher.setPaused(true)
        try Data(count: 8).write(to: directory.appendingPathComponent("paused.mov"))
        await watcher.setPaused(false)
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(waits.resolves, 0)
        try Data(count: 8).write(to: directory.appendingPathComponent("after.mp4"))
        await watcher.pumpForTesting(folderID: folder.id)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.primaryType), [.video])
    }

    func testMasterOffSkipsVideoEvenWithClipboardEnabled() async throws {
        let directory = try makeSyntheticDirectory()
        var settings = shared
        settings.captureMediaEnabled = false
        settings.captureVideo = true
        settings.captureFiles = true
        let coordinator = CaptureCoordinator(settings: settings, store: store, classifier: Classifier(), crypto: crypto)
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: settings, directURL: directory, folder: folder,
            stabilizationWait: { XCTFail("Disabled video reached stabilization") }
        )
        try Data(count: 12).write(to: directory.appendingPathComponent("disabled.mov"))
        await watcher.pumpForTesting(folderID: folder.id)
        let rows = try await query.recent()
        XCTAssertTrue(rows.isEmpty)
    }

    /// Every pair of switches and list memberships delivers exactly the kinds that a switched-on list allows.
    func testAFolderDeliversOnlyTheKindsItsSwitchedOnListsAllow() async throws {
        for mask in 0..<16 {
            var settings = shared
            settings.screenshotAutoCaptureEnabled = mask & 1 != 0
            settings.watchFolderVideos = mask & 2 != 0
            settings.watchedFolders = mask & 4 != 0 ? [folder] : []
            settings.watchedVideoFolders = mask & 8 != 0 ? [folder] : []
            guard mask & 12 != 0 else { continue }
            let directory = try makeSyntheticDirectory()
            let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
            let coordinator = CaptureCoordinator(
                settings: settings, store: store, classifier: Classifier(minHighEntropyLength: .max), crypto: crypto
            )
            let watcher = ScreenshotWatcher(
                coordinator: coordinator, settings: settings, directURL: directory, folder: folder,
                stabilizationWait: {}
            )
            try Data(count: 16).write(to: directory.appendingPathComponent("new.mov"))
            try makeFakePNG().write(to: directory.appendingPathComponent("new.png"))
            await watcher.pumpForTesting(folderID: folder.id)
            var expected: Set<PrimaryType> = []
            if mask & 5 == 5 { expected.insert(.image) }
            if mask & 10 == 10 { expected.insert(.video) }
            let rows = try await HistoryQuery(dbQueue: store.dbQueue, crypto: crypto).recent()
            XCTAssertEqual(Set(rows.map(\.primaryType)), expected, "\(mask)")
            XCTAssertEqual(rows.count, expected.count, "\(mask)")
        }
    }

    func testAddingEitherKindToAWatchedFolderSkipsTheFilesAlreadyThere() async throws {
        for added in WatchedMedia.allCases {
            let directory = try makeSyntheticDirectory()
            var settings = shared
            if added == .images { settings.watchedFolders = [] } else { settings.watchedVideoFolders = [] }
            let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
            let coordinator = CaptureCoordinator(settings: settings, store: store, classifier: Classifier(), crypto: crypto)
            let watcher = ScreenshotWatcher(
                coordinator: coordinator, settings: settings, directURL: directory, folder: folder,
                stabilizationWait: {}
            )
            func write(_ name: String) throws {
                let file = directory.appendingPathComponent(name)
                try (added == .images ? makeFakePNG() : Data(count: 16))
                    .write(to: file.appendingPathExtension(added == .images ? "png" : "mov"))
            }
            try write("before")
            await watcher.pumpForTesting(folderID: folder.id)
            settings.addWatchedFolder(folder, for: added)
            await coordinator.updateSettings(settings)
            await watcher.updateSettings(settings)
            await watcher.pumpForTesting(folderID: folder.id)
            let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
            let existing = try await query.recent()
            XCTAssertTrue(existing.isEmpty, "\(added): files from before the choice must stay out")
            try write("after")
            await watcher.pumpForTesting(folderID: folder.id)
            let rows = try await query.recent()
            XCTAssertEqual(rows.map(\.primaryType), [added == .images ? .image : .video])
        }
    }

    func testRemovingOneKindWhileItsFileSettlesKeepsTheOtherKindWorking() async throws {
        for removed in WatchedMedia.allCases {
            let directory = try makeSyntheticDirectory()
            let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
            let coordinator = CaptureCoordinator(settings: shared, store: store, classifier: Classifier(), crypto: crypto)
            let waiting = expectation(description: "\(removed) file is settling")
            waiting.assertForOverFulfill = false
            let gate = AsyncStream<Void>.makeStream()
            let watcher = ScreenshotWatcher(
                coordinator: coordinator, settings: shared, directURL: directory, folder: folder,
                stabilizationWait: { waiting.fulfill(); for await _ in gate.stream {} }
            )
            let image = makeFakePNG(), movie = Data(count: 16)
            try (removed == .images ? image : movie)
                .write(to: directory.appendingPathComponent(removed == .images ? "pending.png" : "pending.mov"))
            let folderID = folder.id
            let pump = Task { await watcher.pumpForTesting(folderID: folderID) }
            await fulfillment(of: [waiting], timeout: 5)
            var settings = shared
            settings.removeWatchedFolder(id: folder.id, from: removed)
            await coordinator.updateSettings(settings)
            await watcher.updateSettings(settings)
            gate.continuation.finish()
            await pump.value
            let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
            let none = try await query.recent()
            XCTAssertTrue(none.isEmpty, "\(removed): the pending file belongs to the removed kind")
            try image.write(to: directory.appendingPathComponent("later.png"))
            try movie.write(to: directory.appendingPathComponent("later.mov"))
            await watcher.pumpForTesting(folderID: folder.id)
            let rows = try await query.recent()
            XCTAssertEqual(rows.map(\.primaryType), [removed == .images ? .video : .image])
        }
    }

    func testRevocationDuringStabilizationAndDeniedSourceCannotReplay() async throws {
        let directory = try makeSyntheticDirectory()
        let skips = SkipRecorder()
        let coordinator = CaptureCoordinator(
            settings: shared, store: store, classifier: Classifier(), crypto: crypto,
            onSkip: { reason, _ in skips.record(reason) }
        )
        let waits = ResolveRecorder()
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: shared, directURL: directory, folder: folder,
            stabilizationWait: {
                waits.record()
                if waits.resolves == 1 { coordinator.invalidatePendingCaptures() }
            }
        )
        try Data(count: 8).write(to: directory.appendingPathComponent("revoked.mov"))
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(waits.resolves, 1)
        await watcher.setPaused(true)
        await coordinator.setSuspended(false)
        await watcher.setPaused(false)
        var denied = shared
        denied.deniedBundleIDs.insert("file.watcher")
        await coordinator.updateSettings(denied)
        try Data(count: 8).write(to: directory.appendingPathComponent("excluded.mov"))
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(skips.reasons, [.deniedSource])
        await coordinator.updateSettings(shared)
        try Data(count: 8).write(to: directory.appendingPathComponent("allowed.mov"))
        await watcher.pumpForTesting(folderID: folder.id)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.primaryType), [.video])
    }

    func testWatchedVideoCanGrowForLongerThanEightSamplesWithoutASecondEvent() async throws {
        let directory = try makeSyntheticDirectory()
        let movie = directory.appendingPathComponent("recording.mov")
        let coordinator = CaptureCoordinator(settings: shared, store: store,
            classifier: Classifier(minHighEntropyLength: .max), crypto: crypto)
        let waits = ResolveRecorder()
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: shared, directURL: directory, folder: folder,
            readFile: { _, _ in XCTFail("Video payload read"); return nil },
            stabilizationWait: {
                waits.record()
                let step = waits.resolves
                if step <= 14, step != 10 { try Data(count: 12 + step).write(to: movie) }
            }
        )
        try Data(count: 12).write(to: movie)
        await watcher.pumpForTesting(folderID: folder.id)
        let initial = try await query.recent()
        XCTAssertEqual(initial.map(\.primaryType), [.video])
        let first = try XCTUnwrap(initial.first)
        let revision = try XCTUnwrap(first.revision)
        let preview = try await query.mediaPreview(for: first.id, revision: revision)
        guard case .proxy(let reference) = preview else { return XCTFail("Missing final movie proxy") }
        XCTAssertEqual(reference.revision, try FileResolver.inspect(movie).0)
        await watcher.pumpForTesting(folderID: folder.id)
        let repeated = try await query.recent()
        XCTAssertEqual(repeated.map(\.id), [first.id])
    }

    func testAnOngoingMovieDoesNotBlockAnImageOrSurviveRevocation() async throws {
        let directory = try makeSyntheticDirectory()
        let movie = directory.appendingPathComponent("recording.mov")
        let coordinator = CaptureCoordinator(settings: shared, store: store, classifier: Classifier(), crypto: crypto)
        let waits = ResolveRecorder()
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: shared, directURL: directory, folder: folder,
            stabilizationWait: {
                waits.record()
                try Data(count: 12 + waits.resolves).write(to: movie)
                if waits.resolves == 14 { coordinator.invalidatePendingCaptures() }
            }
        )
        try Data(count: 12).write(to: movie)
        try makeFakePNG().write(to: directory.appendingPathComponent("still.png"))
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(waits.resolves, 14)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.primaryType), [.image])
        await watcher.setPaused(true)
        await coordinator.setSuspended(false)
        await watcher.setPaused(false)
        await watcher.pumpForTesting(folderID: folder.id)
        let resumed = try await query.recent()
        XCTAssertEqual(resumed.map(\.id), rows.map(\.id))
    }

    func testFolderMediaNeverResolvesOrResetsAClipboardAccessRequest() async throws {
        let directory = try makeSyntheticDirectory()
        let resolved = ResolveRecorder(), skipped = SkipRecorder()
        let coordinator = CaptureCoordinator(
            settings: shared, store: store, classifier: Classifier(), crypto: crypto,
            onSkip: { reason, _ in skipped.record(reason) },
            onClipboardAccessResolved: { resolved.record() }
        )
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: shared, directURL: directory, folder: folder,
            stabilizationWait: {}
        )
        let ask = InMemoryPasteboardSnapshot(changeCount: 7, payload: [:], pasteboardAccess: .ask)
        await coordinator.handle(snapshot: ask, sourceBundleID: nil, sourceAppName: nil)
        try Data(count: 12).write(to: directory.appendingPathComponent("movie.mp4"))
        try makeFakePNG().write(to: directory.appendingPathComponent("still.png"))
        await watcher.pumpForTesting(folderID: folder.id)
        await coordinator.handle(snapshot: ask, sourceBundleID: nil, sourceAppName: nil)
        XCTAssertEqual(resolved.resolves, 0)
        XCTAssertEqual(skipped.reasons.filter { $0 == .accessUndecided }.count, 1)
        let allowed = InMemoryPasteboardSnapshot(changeCount: 8, payload: [:], pasteboardAccess: .allow)
        await coordinator.handle(snapshot: allowed, sourceBundleID: nil, sourceAppName: nil)
        XCTAssertEqual(resolved.resolves, 1)
        let rows = try await query.recent()
        XCTAssertEqual(Set(rows.map(\.primaryType)), [.video, .image])
    }
}
#endif
