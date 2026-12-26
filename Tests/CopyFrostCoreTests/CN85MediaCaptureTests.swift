// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import XCTest
@testable import CopyFrostCore

final class CN85MediaCaptureTests: ClipStoreTestCase {
    private func coordinator(_ settings: AppSettings) -> CaptureCoordinator {
        CaptureCoordinator(settings: settings, store: store, classifier: FixtureClassifier(), crypto: crypto)
    }

    func testFreshAndPrePolicySettingsProxyAllMediaButKeepExplicitOptOuts() throws {
        let decoder = JSONDecoder()
        let legacy = try decoder.decode(AppSettings.self, from: Data("{}".utf8))
        for policy in [AppSettings.default.proxyPolicy, legacy.proxyPolicy] {
            XCTAssertTrue(policy.largeFilesEnabled)
            XCTAssertEqual(policy.mediaTypes, [.image, .video, .music])
        }

        let choices: [Set<PrimaryType>] = [[], [.music]]
        for types in choices {
            let json = try JSONSerialization.data(withJSONObject: ["proxyPolicy": [
                "mediaTypes": types.map(\.rawValue), "largeFilesEnabled": false, "thresholdBytes": 10_000_000,
                "removeOnBin": false, "removeOnDelete": false
            ] as [String: Any]])
            let saved = try decoder.decode(AppSettings.self, from: json)
            let restored = try decoder.decode(AppSettings.self, from: JSONEncoder().encode(saved))
            XCTAssertEqual(restored.proxyPolicy.mediaTypes, types)
            XCTAssertFalse(restored.proxyPolicy.largeFilesEnabled)
        }
    }

    func testOlderPartialProxySelectionsSurviveMissingCleanupFields() throws {
        let json = #"{"proxyPolicy":{"largeFilesEnabled":false,"mediaTypes":[]}}"#
        let loaded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(loaded.proxyPolicy, ProxyPolicy(largeFilesEnabled: false, mediaTypes: []))
        XCTAssertTrue(loaded.captureMediaEnabled)
    }

    func testVerifiedFileKindOwnsTheProxyChoiceEvenWithAPreviewSibling() async throws {
        var settings = AppSettings.default
        settings.proxyPolicy.mediaTypes = [.image]
        let capture = coordinator(settings)
        let movie = try makeSyntheticDirectory().appendingPathComponent("sample.mov")
        try Data([1, 2, 3]).write(to: movie)
        let board = InMemoryPasteboardSnapshot(changeCount: 1, payload: [
            PasteboardUTI.fileURL: Data(movie.absoluteString.utf8), PasteboardUTI.png: makeFakePNG()
        ])
        await capture.handle(snapshot: board, sourceBundleID: nil, sourceAppName: nil)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.primaryType), [.video])
        XCTAssertEqual(rows.map(\.isProxy), [false])
        XCTAssertEqual(rows.map(\.hasFileURL), [true])
    }

    func testSmallFileOnlyOffersProxyVerifiedMediaAndKeepOrdinaryDocuments() async throws {
        let directory = try makeSyntheticDirectory()
        let capture = coordinator(.default)
        let cases: [(String, PrimaryType)] = [("txt", .file), ("png", .image), ("mov", .video), ("mp3", .music)]
        for (index, sample) in cases.enumerated() {
            let (ext, type) = sample
            let url = directory.appendingPathComponent("sample." + ext)
            try Data([1, 2, 3]).write(to: url)
            let board = InMemoryPasteboardSnapshot(changeCount: index + 1, payload: [
                PasteboardUTI.fileURL: Data(url.absoluteString.utf8)
            ])
            await capture.handle(snapshot: board, sourceBundleID: nil, sourceAppName: nil)
            let rows = try await query.recent(filter: type)
            let row = try XCTUnwrap(rows.first)
            let preview = try await query.mediaPreview(for: row.id, revision: XCTUnwrap(row.revision))
            let reference: FileReference
            switch preview {
            case .original(let file), .proxy(let file): reference = file
            default: return XCTFail("Expected a verified file reference for \(ext)")
            }
            XCTAssertTrue(reference.revision == (try FileResolver.inspect(url)).0)
            XCTAssertEqual(row.isProxy, type != .file, ext)
        }
    }

    func testSmallClipboardMediaWithoutAnOriginalStaysInlineByDefault() async throws {
        let capture = coordinator(.default)
        let cases: [(String, PrimaryType, Data)] = [
            (PasteboardUTI.png, .image, makeFakePNG()), ("public.mpeg-4", .video, Data([1, 2])),
            ("public.mp3", .music, Data([3, 4]))
        ]
        for (uti, type, bytes) in cases {
            let board = InMemoryPasteboardSnapshot(changeCount: 1, payload: [uti: bytes])
            await capture.handle(snapshot: board, sourceBundleID: nil, sourceAppName: nil)
            let rows = try await query.recent(filter: type)
            let row = try XCTUnwrap(rows.first)
            XCTAssertFalse(row.isProxy || row.hasFileURL)
            let preview = try await query.mediaPreview(for: row.id, revision: XCTUnwrap(row.revision))
            guard case .inline(let format, let data) = preview else { return XCTFail("Expected inline media") }
            XCTAssertEqual(format, uti)
            XCTAssertTrue(data == bytes)
        }
    }

    func testPersistedMasterOffRevokesPendingCaptureAndSkipsMediaBeforeReadingSiblings() async throws {
        let off = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"captureMediaEnabled":false}"#.utf8))
        let restored = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(off))
        XCTAssertTrue(restored.captureClipboardImages && restored.captureVideo && restored.captureAudio)
        let capture = coordinator(.default)
        let epoch = try XCTUnwrap(capture.activeEpoch)
        await capture.updateSettings(restored)
        XCTAssertFalse(capture.isCurrent(epoch))
        for type in [PasteboardUTI.png, "public.mpeg-4", "public.mp3"] {
            let board = MediaOffer(type: type)
            await capture.handle(snapshot: board, sourceBundleID: nil, sourceAppName: nil)
            XCTAssertEqual(board.reads.resolves, 0, type)
        }
        let text = InMemoryPasteboardSnapshot(changeCount: 2, payload: [PasteboardUTI.utf8PlainText: Data([65])])
        await capture.handle(snapshot: text, sourceBundleID: nil, sourceAppName: nil)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.primaryType), [.text])
    }

    func testItemOnlyMediaCannotExposeTextWhenMasterIsOff() async throws {
        var settings = AppSettings.default
        settings.captureMediaEnabled = false
        let capture = coordinator(settings)
        let board = MediaOffer(type: "public.mp3", itemOnly: true)
        await capture.handle(snapshot: board, sourceBundleID: nil, sourceAppName: nil)
        XCTAssertEqual(board.reads.resolves, 0)
        let rows = try await query.recent()
        XCTAssertTrue(rows.isEmpty)
    }

    func testResumingMasterKeepsIndependentClipboardAndFolderChoices() async throws {
        var settings = AppSettings.default
        settings.captureMediaEnabled = false
        settings.captureClipboardImages = false
        settings.captureVideo = false
        settings.captureAudio = true
        settings.screenshotAutoCaptureEnabled = true
        settings.watchFolderVideos = false
        let capture = coordinator(settings)
        let originalEpoch = try XCTUnwrap(capture.activeEpoch)
        let blocked = await capture.watchedMediaAdmission(source: nil, size: 12, isVideo: false, epoch: originalEpoch)
        guard case .skip = blocked else { return XCTFail("Disabled master admitted a watched image") }
        settings.captureMediaEnabled = true
        await capture.updateSettings(settings)
        let epoch = try XCTUnwrap(capture.activeEpoch)
        XCTAssertNotEqual(epoch, originalEpoch)
        let still = await capture.watchedMediaAdmission(source: nil, size: 12, isVideo: false, epoch: epoch)
        let movie = await capture.watchedMediaAdmission(source: nil, size: 12, isVideo: true, epoch: epoch)
        guard case .reference = still, case .skip = movie else { return XCTFail("Folder choices changed") }
        for type in [PasteboardUTI.png, "public.mpeg-4", "public.mp3"] {
            let board = InMemoryPasteboardSnapshot(changeCount: 1, payload: [type: Data([1, 2, 3])])
            await capture.handle(snapshot: board, sourceBundleID: nil, sourceAppName: nil)
        }
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.primaryType), [.music])
    }

    func testEachFolderSwitchAndClipboardChoiceGatesWatchedVideoAloneForVideo() async throws {
        for imageOn in [false, true] {
            for videoOn in [false, true] {
                var settings = AppSettings.default
                settings.captureVideo = !videoOn
                settings.screenshotAutoCaptureEnabled = imageOn
                settings.watchFolderVideos = videoOn
                let capture = coordinator(settings)
                let epoch = try XCTUnwrap(capture.activeEpoch)
                let movie = await capture.watchedMediaAdmission(source: nil, size: 12, isVideo: true, epoch: epoch)
                switch movie {
                case .reference: XCTAssertTrue(videoOn, "A watched video was admitted with its switch off")
                case .skip: XCTAssertFalse(videoOn, "The image switch must not block watched video")
                default: XCTFail("Unexpected admission")
                }
            }
        }
    }

    func testMasterOffCannotBeBypassedByFileURLsOrWatchedFolderAdmission() async throws {
        let json = #"{"captureMediaEnabled":false,"screenshotAutoCaptureEnabled":true,"watchFolderVideos":true}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertTrue(settings.screenshotAutoCaptureEnabled && settings.watchFolderVideos && settings.captureFiles)
        let capture = coordinator(settings)
        let directory = try makeSyntheticDirectory()
        for ext in ["txt", "png", "mov", "mp3"] {
            let url = directory.appendingPathComponent("sample." + ext)
            try Data([1, 2, 3]).write(to: url)
            let board = InMemoryPasteboardSnapshot(changeCount: 1, payload: [
                PasteboardUTI.fileURL: Data(url.absoluteString.utf8)
            ])
            await capture.handle(snapshot: board, sourceBundleID: nil, sourceAppName: nil)
        }
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.primaryType), [.file])
        let epoch = try XCTUnwrap(capture.activeEpoch)
        for video in [false, true] {
            let admission = await capture.watchedMediaAdmission(source: nil, size: 3, isVideo: video, epoch: epoch)
            if case .skip = admission { continue }
            XCTFail("Disabled watched media reached file admission")
        }
    }
}

private struct FixtureClassifier: ClassifierProtocol {
    func classify(text: String?, types: [String]) -> ClassificationOutcome { .none }
}

private struct MediaOffer: PasteboardSnapshotting {
    let type: String
    var itemOnly = false
    let changeCount = 1
    let reads = ResolveRecorder()

    var itemTypes: [[String]]? { [[PasteboardUTI.utf8PlainText, type]] }
    func types() -> [String] { itemOnly ? [PasteboardUTI.utf8PlainText] : [PasteboardUTI.utf8PlainText, type] }
    func declaredSource() -> String? {
        reads.record()
        return nil
    }
    func data(forType type: String) -> Data? {
        reads.record()
        return nil
    }
    func string(forType type: String) -> String? {
        reads.record()
        return nil
    }
}
#endif
