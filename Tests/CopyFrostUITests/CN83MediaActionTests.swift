// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import CoreGraphics
import CoreMedia
import Foundation
import ImageIO
import XCTest
@testable import CopyFrostUI

final class CN83MediaActionTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    private func sample(_ ext: String, uti: String) throws -> HistoryMedia {
        let url = root.appendingPathComponent("UITestHost/Samples/EveningSail.\(ext)")
        return .inline(uti: uti, data: try Data(contentsOf: url))
    }

    private func silentAudio() -> HistoryMedia {
        var wav = Data("RIFF".utf8)
        func append(_ value: UInt32) {
            var word = value.littleEndian
            withUnsafeBytes(of: &word) { wav.append(contentsOf: $0) }
        }
        append(16_036)
        wav.append(contentsOf: "WAVEfmt ".utf8)
        append(16)
        append(0x0001_0001)
        append(8000)
        append(16_000)
        append(0x0010_0002)
        wav.append(contentsOf: "data".utf8)
        append(16_000)
        wav.append(Data(count: 16_000))
        return .inline(uti: "com.microsoft.waveform-audio", data: wav)
    }

    private func assertRejected<Value>(
        _ expected: MediaPreviewError, file: StaticString = #filePath, line: UInt = #line,
        _ operation: () async throws -> Value
    ) async {
        do {
            _ = try await operation()
            XCTFail("Expected media action to fail", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? MediaPreviewError, expected, file: file, line: line)
        }
    }

    // The existing preview API exposes metadata and a poster at zero, with no action dispatch seam.
    private func actionSource() throws -> String {
        let directory = root.appendingPathComponent("Sources/CopyFrostUI/Media")
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("ActivityMedia") && $0.pathExtension == "swift" }
        return try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
    }

    private func declares(_ signature: String, in source: String) -> Bool {
        source.filter { !$0.isWhitespace }.contains(signature.filter { !$0.isWhitespace })
    }

    func testMediaActionsOfferDerivedTextFromVerifiedHistoryMedia() throws {
        let source = try actionSource()
        XCTAssertTrue(declares("public static func dimensions(for media: HistoryMedia) async throws -> String", in: source),
                      "Image dimensions must be available as independent text")
        XCTAssertTrue(declares("public static func mediaInfo(for media: HistoryMedia, type: PrimaryType) async throws -> String", in: source),
                      "Audio and video need a metadata-only text action")
    }

    func testFrameActionAcceptsAChosenTimeAndReturnsInMemoryPNG() throws {
        let source = try actionSource()
        XCTAssertTrue(declares("public static func framePNG(for media: HistoryMedia, at seconds: Double) async throws -> Data", in: source),
                      "A video poster cannot supply a PNG at the selected time")
        XCTAssertTrue(source.contains("AVAssetImageGenerator(") && source.contains("CGImageDestinationCreateWithData("),
                      "Generate a frame from the verified asset and encode it in memory")
        XCTAssertFalse(source.contains(".permitPlayback("), "Frame extraction must retain the bounded reader")
    }

    func testImageMetadataUsesOriginalPixelsAndTheLeaseCanBeRevoked() async throws {
        let media = try sample("jpg", uti: "public.jpeg")
        let prepared = try await MediaPreviewSupport.prepare(media, type: .image, pixels: 24)
        defer { prepared.close() }
        let preview = try XCTUnwrap(prepared.image)
        XCTAssertLessThanOrEqual(max(preview.width, preview.height), 24)
        XCTAssertGreaterThan(try XCTUnwrap(prepared.metadata.width), preview.width)
        XCTAssertGreaterThan(try XCTUnwrap(prepared.metadata.height), preview.height)
        XCTAssertNil(prepared.metadata.fileName)
        try prepared.source.verify()
        prepared.close()
        XCTAssertThrowsError(try prepared.source.verify())
    }

    func testMovieMetadataProvidesABoundedAssetWithoutPlaybackOrPoster() async throws {
        let media = try sample("mp4", uti: "public.mpeg-4")
        let prepared = try await MediaPreviewSupport.prepare(media, type: .video, pixels: nil)
        defer { prepared.close() }
        XCTAssertNotNil(prepared.asset)
        XCTAssertNil(prepared.image)
        XCTAssertNil(prepared.audioPeaks)
        let duration = try XCTUnwrap(prepared.metadata.duration)
        XCTAssertTrue(duration.isFinite && duration > 0)
        XCTAssertGreaterThan(try XCTUnwrap(prepared.metadata.width), 0)
        XCTAssertGreaterThan(try XCTUnwrap(prepared.metadata.height), 0)
        try prepared.source.verify()
    }

    func testInlineLocatorAndDisguisedPlaylistAreRejectedBeforeDecoding() throws {
        let bytes = Data("#EXTM3U\nhttps://example.invalid/segment".utf8)
        XCTAssertThrowsError(try MediaSource(.inline(uti: PasteboardUTI.fileURL, data: bytes)))
        let source = try MediaSource(.inline(uti: "public.mpeg-4", data: bytes))
        defer { source.close() }
        XCTAssertThrowsError(try MediaAsset(source: source)) { error in
            XCTAssertEqual(error as? MediaPreviewError, .unsupported)
        }
    }

    func testDimensionsReturnTheFullImagePixelPairOnly() async throws {
        let media = try sample("jpg", uti: "public.jpeg")
        let metadata = try await MediaPreviewSupport.metadata(for: media, type: .image)
        let width = try XCTUnwrap(metadata.width)
        let height = try XCTUnwrap(metadata.height)
        let dimensions = try await ActivityMediaActions.dimensions(for: media)
        XCTAssertEqual(dimensions, "\(width) × \(height)")
        await assertRejected(.unsupported) { try await ActivityMediaActions.mediaInfo(for: media, type: .image) }
        await assertRejected(.unsupported) { try await ActivityMediaActions.framePNG(for: media, at: 0) }
    }

    func testSummaryUsesMovieAndAudioMetadataWithoutOpeningPlayback() async throws {
        let video = try sample("mp4", uti: "public.mpeg-4")
        let metadata = try await MediaPreviewSupport.metadata(for: video, type: .video)
        let width = try XCTUnwrap(metadata.width)
        let height = try XCTUnwrap(metadata.height)
        let movie = try await ActivityMediaActions.mediaInfo(for: video, type: .video)
        XCTAssertTrue(movie.contains("\(width) × \(height)"))
        XCTAssertTrue(movie.contains(" fps · "))
        let audio = silentAudio()
        let summary = try await ActivityMediaActions.mediaInfo(for: audio, type: .music)
        XCTAssertTrue(summary.hasSuffix(" · Mono · 8000 Hz · 00:01"))
        await assertRejected(.unsupported) { try await ActivityMediaActions.mediaInfo(for: audio, type: .video) }
        await assertRejected(.unsupported) { try await ActivityMediaActions.dimensions(for: video) }
        await assertRejected(.unsupported) { try await ActivityMediaActions.framePNG(for: audio, at: 0) }
    }

    func testSummaryUsesOnlyWhitelistedFieldsAndBoundedNumbers() throws {
        var metadata = MediaMetadata(fileName: "Hidden title.mov", byteCount: 111, format: "MP4")
        metadata.videoCodec = "Title"
        metadata.audioCodec = "Artist"
        metadata.colorSpace = "Location"
        metadata.duration = 134
        metadata.width = 3840
        metadata.height = 2160
        metadata.frameRate = 30
        XCTAssertEqual(try ActivityMediaActions.summary(metadata, type: .video),
                       "MP4 · 3840 × 2160 · 30 fps · 02:14")
        metadata.format = "MOV\nHidden title"
        metadata.frameRate = .infinity
        metadata.duration = 3601.125
        XCTAssertEqual(try ActivityMediaActions.summary(metadata, type: .video),
                       "Video · 3840 × 2160 · 01:00:01.125")
        metadata.channels = .max
        metadata.sampleRate = .nan
        XCTAssertEqual(try ActivityMediaActions.summary(metadata, type: .music), "Audio · 01:00:01.125")
        metadata.duration = .nan
        XCTAssertThrowsError(try ActivityMediaActions.summary(metadata, type: .music))
    }

    func testChosenMovieTimeProducesOneDecodablePNGAtDisplaySize() async throws {
        let video = try sample("mp4", uti: "public.mpeg-4")
        let metadata = try await MediaPreviewSupport.metadata(for: video, type: .video)
        let duration = try XCTUnwrap(metadata.duration)
        let png = try await ActivityMediaActions.framePNG(for: video, at: duration / 2)
        XCTAssertLessThanOrEqual(png.count, MediaSource.maxImage)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, PasteboardUTI.png)
        XCTAssertEqual(CGImageSourceGetCount(source), 1)
        let frame = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(frame.width, metadata.width)
        XCTAssertEqual(frame.height, metadata.height)
        let fields = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        XCTAssertNil(fields[kCGImagePropertyGPSDictionary])
        // ImageIO can supply fresh geometry and an sRGB tag even for a new bitmap.
        if let exif = fields[kCGImagePropertyExifDictionary] {
            let entries = try XCTUnwrap(exif as? [String: NSNumber])
            let generated = ["ColorSpace": 1, "PixelXDimension": frame.width, "PixelYDimension": frame.height]
            for (name, value) in entries {
                XCTAssertEqual(try XCTUnwrap(generated[name], "No source EXIF fields may be copied"), value.intValue)
            }
        }
        XCTAssertNil(fields[kCGImagePropertyIPTCDictionary])
        await assertRejected(.unsupported) { try await ActivityMediaActions.framePNG(for: video, at: duration) }
    }

    func testFrameTimeMustBeFiniteBeforeTheEndAndWithinPixelLimits() throws {
        var metadata = MediaMetadata(fileName: nil, byteCount: 1024, format: "MOV")
        metadata.duration = 10
        metadata.width = 3840
        metadata.height = 2160
        for seconds in [0.0, 3.125, 9.99] {
            XCTAssertEqual(try ActivityMediaActions.frameTime(seconds, metadata: metadata).seconds,
                           seconds, accuracy: 0.000001)
        }
        let invalid: [Double] = [-1, .nan, .infinity, -.infinity, 10, 11]
        for seconds in invalid {
            XCTAssertThrowsError(try ActivityMediaActions.frameTime(seconds, metadata: metadata))
        }
        for (width, height) in [(4097, 1), (4096, 4096), (Int.max, Int.max)] {
            metadata.width = width
            metadata.height = height
            XCTAssertThrowsError(try ActivityMediaActions.frameTime(1, metadata: metadata)) { error in
                XCTAssertEqual(error as? MediaPreviewError, .tooLarge)
            }
        }
    }

    func testActionRejectsUnsupportedLocatorsAndExternalReferences() async {
        let locator = HistoryMedia.inline(uti: PasteboardUTI.fileURL, data: Data("file:///sample.jpg".utf8))
        await assertRejected(.unsupported) { try await ActivityMediaActions.dimensions(for: locator) }
        let playlist = HistoryMedia.inline(uti: "public.mpeg-4", data: Data("#EXTM3U\nhttps://example.invalid".utf8))
        await assertRejected(.unsupported) { try await ActivityMediaActions.framePNG(for: playlist, at: 0) }
        await assertRejected(.unsupported) { try await ActivityMediaActions.mediaInfo(for: playlist, type: .video) }
    }

    func testCompletedAndRevokedActionsCannotKeepAReadableSource() async throws {
        let image = try sample("jpg", uti: "public.jpeg")
        let source = try await ActivityMediaActions.withPrepared(image, type: .image) { prepared in
            try prepared.source.verify()
            return prepared.source
        }
        XCTAssertThrowsError(try source.verify())
        await assertRejected(.unavailable) {
            try await ActivityMediaActions.withPrepared(image, type: .image) { prepared in
                prepared.source.close()
                return "Discard this result"
            }
        }
        await assertRejected(.unavailable) {
            try await ActivityMediaActions.withPrepared(image, type: .image) { _ -> Bool in
                throw NSError(domain: "synthetic.decoder", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "Private file name"])
            }
        }
    }

    func testCancellationAfterPreparationClosesTheActiveReader() async throws {
        let movie = try sample("mp4", uti: "public.mpeg-4")
        let (opened, signal) = AsyncStream<MediaSource>.makeStream()
        let task = Task {
            defer { signal.finish() }
            return try await ActivityMediaActions.withPrepared(movie, type: .video) { prepared in
                signal.yield(prepared.source)
                try await Task.sleep(for: .seconds(20))
                return true
            }
        }
        defer { task.cancel() }
        var iterator = opened.makeAsyncIterator()
        let first = await iterator.next()
        let source = try XCTUnwrap(first)
        try source.verify()
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("An interrupted action delivered a result")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertThrowsError(try source.verify())
    }

    func testCancelledFrameRequestReturnsNoBytes() async throws {
        let video = try sample("mp4", uti: "public.mpeg-4")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await ActivityMediaActions.framePNG(for: video, at: 0)
        }
        do {
            _ = try await task.value
            XCTFail("A cancelled request produced a frame")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }
}
