// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import CryptoKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class WatchedMoviePreviewTests: XCTestCase {
    func testWatchedMovieSupportsThumbnailAndDetailsWhenClipboardMediaIsOff() async throws {
        try await checkMoviePreview(settings: .default, expectProxy: true)
    }

    func testWatchedMovieKeepsOriginalReferenceWhenProxiesAreDisabled() async throws {
        var settings = AppSettings.default
        settings.proxyPolicy = ProxyPolicy(largeFilesEnabled: false, mediaTypes: [])
        try await checkMoviePreview(settings: settings, expectProxy: false)
    }

    private func checkMoviePreview(settings: AppSettings, expectProxy: Bool) async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let sample = root.appendingPathComponent("UITestHost/Samples/EveningSail.mp4")
        // No digits: a random name that passes the card number check would make the movie a credential.
        let name = "movies-" + UUID().uuidString.filter(\.isLetter)
        let folderURL = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folderURL) }
        let folder = WatchedFolder(displayName: "Example", bookmarkData: Data())
        var settings = settings
        settings.watchedVideoFolders = [folder]
        settings.watchFolderVideos = true
        settings.captureClipboardImages = false
        settings.captureVideo = false
        let key = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: key)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: key)
        let coordinator = CaptureCoordinator(settings: settings, store: store,
            classifier: Classifier(minHighEntropyLength: .max), crypto: key)
        let watcher = ScreenshotWatcher(
            coordinator: coordinator, settings: settings, directURL: folderURL, folder: folder,
            readFile: { _, _ in XCTFail("Folder capture must store a file reference for video"); return nil },
            stabilizationWait: {}
        )
        let movie = folderURL.appendingPathComponent("sailing.mp4")
        // The deterministic guest archive sets sample creation times to the Unix
        // epoch. Reproduce a new export with a real, verifiable creation date.
        try Data(contentsOf: sample).write(to: movie)
        let inspection = try FileResolver.inspect(movie)
        XCTAssertEqual(inspection.1, .available)
        await watcher.pumpForTesting(folderID: folder.id)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.primaryType), [.video])
        let first = try XCTUnwrap(rows.first)
        XCTAssertEqual(first.isProxy, expectProxy)
        XCTAssertEqual(first.hasFileURL, !expectProxy)
        XCTAssertNil(first.fileName)
        let preview = try await query.mediaPreview(for: first.id, revision: try XCTUnwrap(first.revision))
        let media = try XCTUnwrap(preview)
        let reference: FileReference
        switch media {
        case .proxy(let ref) where expectProxy: reference = ref
        case .original(let ref) where !expectProxy: reference = ref
        default: return XCTFail("Expected the configured reference kind for the watched movie")
        }
        XCTAssertTrue(reference.revision == inspection.0)
        XCTAssertEqual(FileResolver().availability(of: reference), .available)
        let result = try await MediaPreviewSupport.thumbnail(for: media, type: .video, maxPixelSize: 96)
        let poster = try XCTUnwrap(result)
        XCTAssertLessThanOrEqual(max(poster.image.width, poster.image.height), 96)
        XCTAssertGreaterThan(try XCTUnwrap(poster.metadata.width), 0)
        XCTAssertGreaterThan(try XCTUnwrap(poster.metadata.height), 0)
        XCTAssertGreaterThan(try XCTUnwrap(poster.metadata.duration), 0)
        XCTAssertGreaterThan(try XCTUnwrap(poster.metadata.frameRate), 0)
        XCTAssertEqual(poster.metadata.byteCount, try sample.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        await watcher.stop()
    }
}
#endif
