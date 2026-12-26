// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import XCTest
import CryptoKit
@testable import CopyFrostCore

private let fixtureScreenshotterBundleID = "com.example.screenshotter"

final class ScreenshotWatcherTests: XCTestCase {
    private var inlineSettings: AppSettings {
        var settings = AppSettings.default
        settings.proxyPolicy = ProxyPolicy(largeFilesEnabled: false, mediaTypes: [])
        return settings
    }

    func testViewChangeDuringStabilizationDoesNotLoseScreenshot() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let folder = WatchedFolder(displayName: "Shots", bookmarkData: Data())
        let store = FakeStore()
        let coordinator = CaptureCoordinator(settings: .default, store: store, classifier: Classifier(),
                                             crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: .default, directURL: tmp, folder: folder,
            stabilizationWait: {
                var settings = AppSettings.default
                settings.previewPaneEnabled.toggle()
                await coordinator.updateSettings(settings)
            }
        )
        try makeFakePNG().write(to: tmp.appendingPathComponent("shot.png"))
        await watcher.pumpForTesting(folderID: folder.id)
        let count = await store.captured.count
        XCTAssertEqual(count, 1)
    }

    func testImmediateCaptureRevocationStopsPendingFolderRead() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let folder = WatchedFolder(displayName: "Shots", bookmarkData: Data())
        let store = FakeStore()
        let settings = inlineSettings
        let coordinator = CaptureCoordinator(settings: settings, store: store, classifier: Classifier(),
                                             crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        let waits = ResolveRecorder()
        let reads = ResolveRecorder()
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: settings, directURL: tmp, folder: folder,
            readFile: { file, limit in
                reads.record()
                return try file.read(upToCount: limit)
            },
            stabilizationWait: {
                waits.record()
                if waits.resolves == 1 { coordinator.invalidatePendingCaptures() }
            }
        )
        try makeFakePNG().write(to: tmp.appendingPathComponent("first.png"))
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(waits.resolves, 1)
        XCTAssertEqual(reads.resolves, 0)
        await watcher.setPaused(true)
        await coordinator.setSuspended(false)
        try makeFakePNG(byteCount: 512).write(to: tmp.appendingPathComponent("paused.png"))
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(reads.resolves, 0)
        let paused = await store.captured
        XCTAssertTrue(paused.isEmpty)
        await watcher.setPaused(false)
        let second = makeFakePNG(byteCount: 1024)
        try second.write(to: tmp.appendingPathComponent("second.png"))
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(reads.resolves, 1)
        let captured = await store.captured
        XCTAssertEqual(captured.count, 1)
        XCTAssertTrue(captured.first?.contentRefs.first?.storage == .inline(second))
    }

    func testSlowWriterAndSameNameReplacementAreCapturedOnceEach() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let target = tmp.appendingPathComponent("shot.png")
        let folder = WatchedFolder(displayName: "Shots", bookmarkData: Data())
        let store = FakeStore()
        let settings = inlineSettings
        let coordinator = CaptureCoordinator(settings: settings, store: store, classifier: Classifier(),
                                             crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        let waits = ResolveRecorder()
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: settings, directURL: tmp, folder: folder,
            stabilizationWait: {
                waits.record()
                if waits.resolves == 1 { try makeFakePNG(byteCount: 512).write(to: target) }
            }
        )
        try Data().write(to: target)
        await watcher.pumpForTesting(folderID: folder.id)
        let first = await store.captured
        XCTAssertEqual(first.map(\.byteSize), [512])

        try makeFakePNG(byteCount: 1024).write(to: target, options: .atomic)
        await watcher.pumpForTesting(folderID: folder.id)
        await watcher.pumpForTesting(folderID: folder.id)
        let captured = await store.captured
        XCTAssertEqual(captured.map(\.byteSize), [512, 1024])
    }

    func testFailedStoreWriteLeavesScreenshotEligibleForRetry() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let folder = WatchedFolder(displayName: "Shots", bookmarkData: Data())
        let store = FakeStore()
        await store.failNextInsert()
        let failures = FailureRecorder()
        let coordinator = CaptureCoordinator(
            settings: .default, store: store, classifier: Classifier(),
            crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()),
            onFailure: { failure, _ in failures.record(failure) }
        )
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: .default, directURL: tmp, folder: folder, stabilizationWait: {}
        )
        try makeFakePNG().write(to: tmp.appendingPathComponent("shot.png"))
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(failures.failures, [.storeWriteFailed])
        await watcher.pumpForTesting(folderID: folder.id)
        let count = await store.captured.count
        XCTAssertEqual(count, 1)
    }

    func testLostWatchRebaselinesAndRejectsLinks() async throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let shots = tmp.appendingPathComponent("shots")
        let moved = tmp.appendingPathComponent("moved")
        try fm.createDirectory(at: shots, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }
        let folder = WatchedFolder(displayName: "Shots", bookmarkData: Data())
        let store = FakeStore()
        let settings = inlineSettings
        let coordinator = CaptureCoordinator(settings: settings, store: store, classifier: Classifier(),
                                             crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        let notices = NoticeRecorder()
        let resolves = FolderIDRecorder()
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: settings, directURL: shots, folder: folder,
            onNotice: { notices.record($0) }, onResolveNotice: { resolves.record($0) }, stabilizationWait: {}
        )
        try fm.moveItem(at: shots, to: moved)
        await watcher.pumpForTesting(folderID: folder.id)
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(notices.notices.map(\.kind), [.watchedFolderAccessLost])
        try makeFakePNG().write(to: moved.appendingPathComponent("old.png"))
        try fm.moveItem(at: moved, to: shots)
        await watcher.pumpForTesting(folderID: folder.id)
        XCTAssertEqual(resolves.ids, [folder.id])

        let outside = tmp.appendingPathComponent("outside.png")
        try makeFakePNG(byteCount: 1024).write(to: outside)
        try fm.createSymbolicLink(at: shots.appendingPathComponent("link.png"), withDestinationURL: outside)
        try Data("text".utf8).write(to: shots.appendingPathComponent("renamed.png"))
        try makeFakePNG(byteCount: 512).write(to: shots.appendingPathComponent("fresh.png"))
        await watcher.pumpForTesting(folderID: folder.id)
        let captured = await store.captured
        XCTAssertEqual(captured.map(\.byteSize), [512])
        XCTAssertTrue(captured.first?.contentRefs.first?.storage == .inline(makeFakePNG(byteCount: 512)))
    }

    func testUTIMapping() {
        XCTAssertEqual(ScreenshotWatcher.uti(forExtension: "png"), "public.png")
        XCTAssertEqual(ScreenshotWatcher.uti(forExtension: "PNG"), "public.png")
        XCTAssertEqual(ScreenshotWatcher.uti(forExtension: "jpg"), "public.jpeg")
        XCTAssertEqual(ScreenshotWatcher.uti(forExtension: "jpeg"), "public.jpeg")
        XCTAssertEqual(ScreenshotWatcher.uti(forExtension: "heic"), "public.heic")
        XCTAssertEqual(ScreenshotWatcher.uti(forExtension: "tiff"), "public.tiff")
        XCTAssertEqual(ScreenshotWatcher.uti(forExtension: "gif"), "com.compuserve.gif")
        XCTAssertEqual(ScreenshotWatcher.uti(forExtension: "bmp"), "public.image")
    }

    func testImageExtensionsCoverCommonScreenshotters() {
        XCTAssertTrue(ScreenshotWatcher.imageExtensions.contains("png"))
        XCTAssertTrue(ScreenshotWatcher.imageExtensions.contains("jpg"))
        XCTAssertTrue(ScreenshotWatcher.imageExtensions.contains("heic"))
        XCTAssertTrue(ScreenshotWatcher.imageExtensions.contains("tiff"))
    }

    func testInMemorySnapshotPresentsPayloadByUTI() {
        let bytes = Data([0x89, 0x50, 0x4E, 0x47]) // PNG magic prefix
        let snapshot = InMemoryPasteboardSnapshot(changeCount: 42, payload: ["public.png": bytes])
        XCTAssertEqual(snapshot.changeCount, 42)
        XCTAssertEqual(snapshot.types(), ["public.png"])
        XCTAssertEqual(snapshot.data(forType: "public.png"), bytes)
        XCTAssertNil(snapshot.data(forType: "public.jpeg"))
    }

    func testCoordinatorIngestsInMemorySnapshotAsImage() async {
        let pngBytes = makeFakePNG(byteCount: 4096)
        let snapshot = InMemoryPasteboardSnapshot(changeCount: 1, payload: ["public.png": pngBytes])

        let store = FakeStore()
        let coordinator = CaptureCoordinator(
            settings: .default,
            store: store,
            classifier: Classifier(),
            crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        )
        await coordinator.handle(
            snapshot: snapshot,
            sourceBundleID: fixtureScreenshotterBundleID,
            sourceAppName: "Screenshot"
        )
        let inserted = await store.captured
        XCTAssertEqual(inserted.count, 1)
        XCTAssertEqual(inserted.first?.primaryType, .image)
        XCTAssertEqual(inserted.first?.sourceBundleID, fixtureScreenshotterBundleID)
    }

    func testOversizedImageIsSkipped() async {
        let big = Data(repeating: 0xAB, count: 11 * 1024 * 1024) // 11 MB > 10 MB cap
        let snapshot = InMemoryPasteboardSnapshot(changeCount: 1, payload: ["public.png": big])

        let skipReason = SkipRecorder()
        let settings = inlineSettings
        let coordinator = CaptureCoordinator(
            settings: settings,
            store: FakeStore(),
            classifier: Classifier(),
            crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()),
            onSkip: { reason, _ in skipReason.record(reason) }
        )
        await coordinator.handle(
            snapshot: snapshot,
            sourceBundleID: fixtureScreenshotterBundleID,
            sourceAppName: "Screenshot"
        )
        XCTAssertEqual(skipReason.last, .oversizedImage)
    }

    func testSameBytesViaPasteboardThenDiskAreDedupedByHash() async {
        let png = makeFakePNG(byteCount: 2048)
        let pasteboard = InMemoryPasteboardSnapshot(changeCount: 1, payload: ["public.png": png])
        let disk = InMemoryPasteboardSnapshot(changeCount: 2, payload: ["public.png": png])

        let store = FakeStore()
        let skips = SkipRecorder()
        let coordinator = CaptureCoordinator(
            settings: .default,
            store: store,
            classifier: Classifier(),
            crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()),
            onSkip: { reason, _ in skips.record(reason) }
        )
        await coordinator.handle(snapshot: pasteboard, sourceBundleID: nil, sourceAppName: nil)
        await coordinator.handle(snapshot: disk, sourceBundleID: fixtureScreenshotterBundleID, sourceAppName: "Screenshot")

        let inserted = await store.captured
        XCTAssertEqual(inserted.count, 1, "second occurrence of identical bytes should be deduped")
        XCTAssertTrue(skips.reasons.contains(.duplicate))
    }

    func testWatcherIngestsNewlyWrittenFileFromTempDirectory() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("copyfrost-watcher-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var settings = AppSettings.default
        settings.ocrImageText = true
        let store = FakeStore()
        let ocr = FakeOCRExtractor(result: "unused")
        let coordinator = CaptureCoordinator(
            settings: settings,
            store: store,
            classifier: Classifier(),
            crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()),
            ocr: ocr
        )
        let folder = WatchedFolder(
            displayName: tmp.lastPathComponent,
            bookmarkData: Data()
        )
        let watcher = ScreenshotWatcher(
            coordinator: coordinator,
            settings: settings,
            directURL: tmp,
            folder: folder,
            readFile: { _, _ in XCTFail("Proxy capture must not read the image payload"); return nil },
            stabilizationWait: {}
        )

        let pngBytes = makeFakePNG(byteCount: 1024)
        let target = tmp.appendingPathComponent("shot-\(UUID().uuidString).png")
        try pngBytes.write(to: target, options: .atomic)

        await watcher.pumpForTesting(folderID: folder.id)

        let inserted = await store.captured
        XCTAssertEqual(inserted.count, 1)
        XCTAssertEqual(inserted.first?.primaryType, .image)
        XCTAssertEqual(inserted.first?.sourceBundleID, "file.watcher")
        XCTAssertEqual(inserted.first?.sourceAppName, "Screenshot watcher")
        XCTAssertNil(inserted.first?.fileName)
        XCTAssertEqual(inserted.first?.contentRefs.map(\.uti), [PasteboardUTI.fileReference])
        guard case .inline(let stored) = inserted.first?.contentRefs.first?.storage else {
            return XCTFail("Expected a proxy for the watched image")
        }
        let reference = try FileReference.decode(stored)
        XCTAssertTrue(reference.revision == (try FileResolver.inspect(target)).0)
        XCTAssertEqual(FileResolver().availability(of: reference), .available)
        await (await coordinator.ocrTask)?.value
        let calls = await ocr.calls
        let attaches = await store.ocrAttaches
        XCTAssertTrue(calls.isEmpty && attaches.isEmpty)
    }

    // ui-12: an oversized watched screenshot fires the same advisory notice as the clipboard
    // path, carrying only the cap and the folder name (no content), and is not ingested.
    func testWatcherOversizedFileFiresAdvisoryNotice() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("copyfrost-watcher-big-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var settings = inlineSettings
        settings.maxImageBytes = 4096
        let store = FakeStore()
        let coordinator = CaptureCoordinator(
            settings: settings,
            store: store,
            classifier: Classifier(),
            crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        )
        let folder = WatchedFolder(displayName: "Shots", bookmarkData: Data())
        let notices = NoticeRecorder()
        let watcher = ScreenshotWatcher(
            coordinator: coordinator,
            settings: settings,
            directURL: tmp,
            folder: folder,
            onNotice: { notices.record($0) },
            readFile: { _, _ in XCTFail("Oversized images must be rejected before reading bytes"); return nil },
            stabilizationWait: {}
        )

        let target = tmp.appendingPathComponent("big-\(UUID().uuidString).png")
        try makeFakePNG(byteCount: 8192).write(to: target, options: .atomic)  // > 4 KB cap

        await watcher.pumpForTesting(folderID: folder.id)

        XCTAssertEqual(notices.last?.kind, .oversizedImageSkipped)
        let folderWarning = try XCTUnwrap(notices.last)
        XCTAssertTrue(folderWarning.actions.map(\.id).contains(.disableFolderWatching))
        XCTAssertFalse(folderWarning.actions.map(\.id).contains(.disableCapture))
        XCTAssertNotEqual(folderWarning.id, UserNotice.oversizedImage(limitBytes: 4096).id)
        let inserted = await store.captured
        XCTAssertTrue(inserted.isEmpty, "an oversized watched file is not ingested")
    }

    // feature-09: a relayed screenshot funnels through the SAME CaptureCoordinator.handle
    // path as a pasteboard image, so OCR runs on it too with no second hook. Write a PNG to
    // the watched folder, pump, then await the coordinator's OCR task: the extractor was
    // called and the recognized text was attached to the inserted image row.
    func testRelayedScreenshotRunsOCRThroughCaptureGates() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("copyfrost-watcher-ocr-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var settings = inlineSettings
        settings.ocrImageText = true

        let store = FakeStore()
        let ocr = FakeOCRExtractor(result: "text inside the relayed screenshot")
        let coordinator = CaptureCoordinator(
            settings: settings,
            store: store,
            classifier: Classifier(),
            crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()),
            ocr: ocr
        )
        let folder = WatchedFolder(displayName: tmp.lastPathComponent, bookmarkData: Data())
        let watcher = ScreenshotWatcher(coordinator: coordinator, settings: settings, directURL: tmp, folder: folder)

        let target = tmp.appendingPathComponent("shot-\(UUID().uuidString).png")
        let png = makeFakePNG(byteCount: 1024)
        try png.write(to: target, options: .atomic)

        await watcher.pumpForTesting(folderID: folder.id)
        // fix-03 determinism seam: await the post-insert OCR task rather than sleeping.
        await (await coordinator.ocrTask)?.value

        let inserted = await store.captured
        XCTAssertEqual(inserted.count, 1, "the screenshot was captured through the relay")
        XCTAssertEqual(inserted.first?.primaryType, .image)
        XCTAssertTrue(inserted.first?.contentRefs.first?.storage == .inline(png))

        let calls = await ocr.calls
        XCTAssertEqual(calls.count, 1, "OCR ran on the relayed screenshot: no second hook needed")
        XCTAssertTrue(calls.first == png)
        let attaches = await store.ocrAttaches
        XCTAssertEqual(attaches.count, 1, "the recognized text was attached to the relayed image row")
        XCTAssertEqual(attaches.first?.id, inserted.first?.id, "the attach targets the inserted row")
        XCTAssertEqual(attaches.first?.text, "text inside the relayed screenshot")
    }

    // The watcher is the authority on folder access, so it must CLEAR a watchedFolderAccessLost
    // notice once the condition that raised it is gone, not just post it. Without this the notice
    // lingers after the user re-grants or stops watching.

    // Re-granting access (the bookmark now resolves to a readable folder) resolves the notice.
    func testLegacyDesktopRequiresItsOwnExplicitFolderGrant() async {
        var settings = AppSettings.default
        settings.screenshotAutoCaptureEnabled = true
        settings.watchedFolders = [WatchedFolder(displayName: "Desktop", bookmarkData: nil, isDefault: true)]
        let notices = NoticeRecorder()
        let watcher = makeWatcher(settings: settings, onNotice: { notices.record($0) })
        await watcher.start()
        XCTAssertEqual(notices.last?.kind, .watchedFolderAccessLost)
        await watcher.stop()
    }

    func testReGrantingFolderAccessResolvesTheNotice() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("copyfrost-regrant-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let folderID = UUID()
        var settings = AppSettings.default
        settings.screenshotAutoCaptureEnabled = true
        // A bookmark that can't resolve: startWatching fails the access check and posts the notice.
        settings.watchedFolders = [WatchedFolder(id: folderID, displayName: "Shots", bookmarkData: Data([0xDE, 0xAD, 0xBE, 0xEF]))]

        let notices = NoticeRecorder()
        let resolves = FolderIDRecorder()
        let watcher = makeWatcher(settings: settings, onNotice: { notices.record($0) }, onResolveNotice: { resolves.record($0) })
        await watcher.start()
        XCTAssertEqual(notices.last?.kind, .watchedFolderAccessLost, "a stale bookmark posts the access-lost notice")
        XCTAssertTrue(resolves.ids.isEmpty, "nothing resolved while access is still lost")

        // The user re-grants: same folder id, a real bookmark to a readable folder.
        let bookmark = try FolderAccess.makeBookmark(for: tmp)
        settings.watchedFolders = [WatchedFolder(id: folderID, displayName: tmp.lastPathComponent, bookmarkData: bookmark)]
        await watcher.updateSettings(settings)

        XCTAssertEqual(resolves.ids, [folderID], "once the folder is readable the notice is resolved")
    }

    // Removing the watched folder from settings (e.g. via the Settings list, which never went
    // through the notice's own "Stop watching" button) resolves its notice.
    func testRemovingWatchedFolderResolvesTheNotice() async throws {
        let folderID = UUID()
        var settings = AppSettings.default
        settings.screenshotAutoCaptureEnabled = true
        settings.watchedFolders = [WatchedFolder(id: folderID, displayName: "Shots", bookmarkData: Data([0xDE, 0xAD, 0xBE, 0xEF]))]

        let resolves = FolderIDRecorder()
        let watcher = makeWatcher(settings: settings, onResolveNotice: { resolves.record($0) })
        await watcher.start()

        settings.watchedFolders = []
        await watcher.updateSettings(settings)

        XCTAssertEqual(resolves.ids, [folderID], "dropping a watched folder clears its access-lost notice")
    }

    // Turning off screenshot auto-capture entirely resolves every outstanding folder notice.
    func testDisablingCaptureResolvesOutstandingFolderNotices() async throws {
        let folderID = UUID()
        var settings = AppSettings.default
        settings.screenshotAutoCaptureEnabled = true
        settings.watchedFolders = [WatchedFolder(id: folderID, displayName: "Shots", bookmarkData: Data([0xDE, 0xAD, 0xBE, 0xEF]))]

        let resolves = FolderIDRecorder()
        let watcher = makeWatcher(settings: settings, onResolveNotice: { resolves.record($0) })
        await watcher.start()

        settings.screenshotAutoCaptureEnabled = false
        await watcher.updateSettings(settings)

        XCTAssertEqual(resolves.ids, [folderID], "stopping the watcher clears outstanding folder notices")
    }

    private func makeWatcher(
        settings: AppSettings,
        onNotice: ScreenshotWatcher.NoticeHandler? = nil,
        onResolveNotice: ScreenshotWatcher.ResolveHandler? = nil
    ) -> ScreenshotWatcher {
        let coordinator = CaptureCoordinator(
            settings: settings,
            store: FakeStore(),
            classifier: Classifier(),
            crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        )
        return ScreenshotWatcher(coordinator: coordinator, settings: settings, onNotice: onNotice, onResolveNotice: onResolveNotice)
    }

    func testAppSettingsDecodesV0_1PayloadWithoutScreenshotFields() throws {
        // Legacy JSON written by v0.1: none of the screenshot fields are present.
        let legacy: [String: Any] = [
            "maxItems": 25,
            "maxImageBytes": 10485760,
            "maxInlineTextBytes": 4194304,
            "autoPasteEnabled": true,
            "requireTouchIDOnOpen": false,
            "requireTouchIDForCredentials": true,
            "maskWhileRecording": true,
            "idleLockSeconds": 300,
            // categoryTTLs has enum keys, so Codable serializes it as a JSON array
            // ([key, value, ...]), not an object — matching what v0.1 actually wrote.
            "categoryTTLs": [Any](),
            "deniedBundleIDs": [String](),
            "syncEnabled": false,
            "syncedCategories": [String](),
            "pollingIdleHz": 1.0,
            "pollingBoostHz": 4.0,
            "pollingBoostSeconds": 5.0
        ]
        let data = try JSONSerialization.data(withJSONObject: legacy)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertFalse(decoded.screenshotAutoCaptureEnabled)
        XCTAssertTrue(decoded.watchedFolders.isEmpty)
        XCTAssertEqual(decoded.maxItems, 25)
    }

    func testSettingsRoundTripsWatchedFolders() throws {
        var settings = AppSettings.default
        let folder = WatchedFolder(displayName: "Screenshots", bookmarkData: Data([0x1, 0x2, 0x3]))
        settings.screenshotAutoCaptureEnabled = true
        settings.watchedFolders = [folder]

        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: encoded)

        XCTAssertTrue(decoded.screenshotAutoCaptureEnabled)
        XCTAssertEqual(decoded.watchedFolders.count, 1)
        XCTAssertEqual(decoded.watchedFolders.first?.displayName, "Screenshots")
    }

    func testSettingsRoundTripsLaunchAtLogin() throws {
        var settings = AppSettings.default
        settings.launchAtLogin = true

        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: encoded)

        XCTAssertTrue(decoded.launchAtLogin)
    }

    func testAppSettingsDecodesPayloadWithoutLaunchAtLogin() throws {
        // JSON written before the launchAtLogin field existed: the key is absent, so
        // the decodeIfPresent ?? fallback path must fill in the default (false). This
        // guards the forward-compat pattern every future settings field relies on.
        let legacy: [String: Any] = [
            "maxItems": 25,
            "maxImageBytes": 10485760,
            "maxInlineTextBytes": 4194304,
            "autoPasteEnabled": true,
            "requireTouchIDOnOpen": false,
            "requireTouchIDForCredentials": true,
            "maskWhileRecording": true,
            "idleLockSeconds": 300,
            "categoryTTLs": [Any](),
            "deniedBundleIDs": [String](),
            "syncEnabled": false,
            "syncedCategories": [String](),
            "pollingIdleHz": 1.0,
            "pollingBoostHz": 4.0,
            "pollingBoostSeconds": 5.0,
            "screenshotAutoCaptureEnabled": false,
            "watchedFolders": [Any]()
        ]
        let data = try JSONSerialization.data(withJSONObject: legacy)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded.launchAtLogin, AppSettings.default.launchAtLogin)
        XCTAssertFalse(decoded.launchAtLogin)
    }

    func testCategoryTTLsRoundTripThroughJSON() throws {
        // PrimaryType is a String-backed enum, which does NOT qualify for
        // JSONEncoder's string-key fast path, so [PrimaryType: TTLOption] encodes
        // as a flat JSON array ([key, value, ...]), not an object. Round-trip the
        // populated default map to lock in that serialization shape — a future
        // change that breaks it (e.g. switching to a string-keyed object) would
        // fail here instead of silently dropping every category's TTL.
        let settings = AppSettings.default
        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: encoded)

        XCTAssertEqual(decoded.categoryTTLs, settings.categoryTTLs)
        XCTAssertEqual(decoded.categoryTTLs[.credential], .minutes(10))
        XCTAssertEqual(decoded.categoryTTLs[.color], .forever)
        XCTAssertFalse(decoded.categoryTTLs.isEmpty)
    }

}

private actor FakeStore: ClipStoring {
    private(set) var captured: [ClipItem] = []
    /// feature-09: records the recognized text attached to each row, so the relay test can
    /// prove a screenshot funneled through `handle` ran OCR and attached its text.
    private(set) var ocrAttaches: [(id: UUID, text: String)] = []
    /// content_hash twin table, so a same-fingerprint re-copy bumps instead of re-inserting --
    /// fix-16 moved dedupe from the coordinator into insertOrBump, so this fake must reproduce it
    /// for `testSameBytesViaPasteboardThenDiskAreDedupedByHash`. No expiry/pin tracking: nothing
    /// in this file exercises the expired-twin purge arm.
    private var rows: Set<Data> = []

    private var failInsert = false
    func failNextInsert() { failInsert = true }

    func insertOrBump(_ item: ClipItem, now: Date) async throws -> InsertOutcome {
        if failInsert {
            failInsert = false
            throw CaptureCoordinator.CaptureFailure.storeWriteFailed
        }
        guard rows.insert(item.contentHash).inserted else { return .bumped }
        captured.append(item)
        return .inserted(purgedExpiredTwin: nil)
    }
    func enforceCapacity(maxItems: Int) async throws -> [UUID] { [] }
    func purgeExpired(now: Date) async throws -> [UUID] { [] }
    func attachOCRText(itemID: UUID, text: String, now: Date) async throws -> Bool {
        ocrAttaches.append((itemID, text))
        return true
    }
}

/// feature-09 relay-test seam: an `OCRExtracting` recording the bytes it was handed and
/// returning a canned result. An actor so the recording reads back safely after the await.
private actor FakeOCRExtractor: OCRExtracting {
    private(set) var calls: [Data] = []
    private let result: String?
    init(result: String?) { self.result = result }
    func recognizeText(in imageData: Data) async throws -> String? {
        calls.append(imageData)
        return result
    }
}
#endif
