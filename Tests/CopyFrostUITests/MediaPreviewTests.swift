// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import CoreGraphics
import ImageIO
import SwiftUI
import XCTest
@testable import CopyFrostUI

final class MediaPreviewTests: XCTestCase {
    private func png() throws -> Data {
        let context = try XCTUnwrap(CGContext(data: nil, width: 96, height: 48, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0, green: 0.4, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 96, height: 48))
        let image = try XCTUnwrap(context.makeImage())
        let output = NSMutableData()
        let writer = try XCTUnwrap(CGImageDestinationCreateWithData(output as CFMutableData,
                                                                    PasteboardUTI.png as CFString, 1, nil))
        let properties: [CFString: Any] = [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144]
        CGImageDestinationAddImage(writer, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        return output as Data
    }

    private func pdf() throws -> Data {
        let output = NSMutableData()
        let consumer = try XCTUnwrap(CGDataConsumer(data: output as CFMutableData))
        var bounds = CGRect(x: 0, y: 0, width: 120, height: 160)
        let context = try XCTUnwrap(CGContext(consumer: consumer, mediaBox: &bounds, nil))
        for shade in [CGFloat(0.25), 0.75] {
            context.beginPDFPage(nil)
            context.setFillColor(gray: shade, alpha: 1)
            context.fill(bounds)
            context.endPDFPage()
        }
        context.closePDF()
        return output as Data
    }

    func testBoundedImageThumbnailAndMetadataForInlineAndProxy() async throws {
        let bytes = try png()
        let url = try mediaFixture(bytes, ext: "png")
        let reference = try FileResolver().capture(url)
        let cases: [HistoryMedia] = [.inline(uti: PasteboardUTI.png, data: bytes), .proxy(reference), .original(reference)]
        for media in cases {
            let result = try await MediaPreviewSupport.thumbnail(for: media, type: .image, maxPixelSize: 24)
            let thumbnail = try XCTUnwrap(result)
            XCTAssertLessThanOrEqual(max(thumbnail.image.width, thumbnail.image.height), 24)
            XCTAssertEqual(thumbnail.metadata.width, 96)
            XCTAssertEqual(thumbnail.metadata.height, 48)
            XCTAssertEqual(thumbnail.metadata.frames, 1)
            XCTAssertEqual(thumbnail.metadata.byteCount, bytes.count)
            XCTAssertEqual(try XCTUnwrap(thumbnail.metadata.dpiX), 144, accuracy: 1)
            XCTAssertNil(thumbnail.metadata.duration)
        }
    }

    func testPDFRendersOneBoundedPageAndRejectsOutOfRangePages() async throws {
        let media = HistoryMedia.inline(uti: PasteboardUTI.pdf, data: try pdf())
        let first = try await MediaPreviewSupport.prepare(media, type: .file, pixels: 100)
        defer { first.close() }
        XCTAssertEqual(first.metadata.pageCount, 2)
        XCTAssertEqual(first.image?.height, 100)
        let second = try await MediaPreviewSupport.page(first.source, index: 2)
        XCTAssertLessThanOrEqual(second.image.height, MediaPreviewSupport.maxDimension)
        do {
            _ = try await MediaPreviewSupport.page(first.source, index: 3)
            XCTFail("Out-of-range page was accepted")
        } catch { XCTAssertEqual(error as? MediaPreviewError, .unsupported) }
    }

    func testSmallPDFUsesItsFullCanvasAtPreviewScale() async throws {
        // Both sample pages are filled edge to edge. Sampling the outer eighth detects a page
        // rendered at natural size in a much larger white bitmap, even when dimensions match.
        let preview = try await MediaPreviewSupport.prepare(.inline(uti: PasteboardUTI.pdf, data: try pdf()),
                                                            type: .file, pixels: 800)
        defer { preview.close() }
        let first = try XCTUnwrap(preview.image)
        let second = try await MediaPreviewSupport.page(preview.source, index: 2)
        for image in [first, second.image] {
            let one = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                             bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
                                             bitmapInfo: CGImageAlphaInfo.none.rawValue))
            let sample = try XCTUnwrap(image.cropping(to: CGRect(x: image.width / 8, y: image.height / 8,
                                                                  width: 4, height: 4)))
            one.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            XCTAssertLessThan(try XCTUnwrap(one.data).load(as: UInt8.self), 240)
        }
    }

    @MainActor
    private func loadedPreview(_ media: HistoryMedia, type: PrimaryType) async throws -> LaidOutView {
        let model = MediaPreviewModel()
        let row = HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                             byteSize: 1, preview: "", labels: [])
        let view = MediaPreview(media: media, row: row, model: model) { _ in
            PreviewMetadata(row: row, summary: nil, media: true, openProxy: {})
        }
        // An opaque ground, since an empty window reads as black.
        let loading = LaidOutView(view.background(Color.white), size: CGSize(width: 400, height: 600))
        for _ in 0..<200 where model.preview == nil {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertNotNil(model.preview)
        // One more turn draws the loaded content.
        for _ in 0..<4 {
            try await Task.sleep(for: .milliseconds(50))
            loading.host.layoutSubtreeIfNeeded()
        }
        return loading
    }

    @MainActor
    func testPDFPageStandsOnItsOwnGround() async throws {
        let view = try await loadedPreview(.inline(uti: PasteboardUTI.pdf, data: try pdf()), type: .file)
        defer { view.close() }
        let ground = try view.bitmap().rgb(5, 40, width: 400)
        XCTAssertLessThan(ground[0], 250, "\(ground)")
    }

    @MainActor
    func testVideoStartsAtTheTopOfTheHistoryPreview() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let movie = try Data(contentsOf: root.appendingPathComponent("UITestHost/Samples/EveningSail.mp4"))
        let view = try await loadedPreview(.inline(uti: "public.mpeg-4", data: movie), type: .video)
        defer { view.close() }
        let bitmap = try view.bitmap()
        // The first row of the white ground that the player covers.
        let top = try XCTUnwrap(stride(from: 0, to: 600, by: 1).first { y in
            try bitmap.rgb(20, CGFloat(y), width: 400).contains { $0 < 240 }
        })
        XCTAssertLessThanOrEqual(top, 2)
    }

    func testClosedOrReplacedSourceCannotContinueReading() throws {
        let file = try mediaFixture(Data([1, 2, 3]), ext: "txt")
        let source = try MediaSource(.original(FileResolver().capture(file)))
        defer { source.close() }
        XCTAssertEqual(try source.read(offset: 1, count: 2).count, 2)
        XCTAssertThrowsError(try source.read(offset: Int.max, count: 1))
        XCTAssertThrowsError(try source.read(offset: 0, count: Int.max))
        XCTAssertThrowsError(try source.data(limit: 2))
        try Data([4, 5, 6]).write(to: file, options: .atomic)
        XCTAssertThrowsError(try source.read(offset: 0, count: 1))
        let inline = try MediaSource(.inline(uti: PasteboardUTI.png, data: Data([1])))
        inline.close()
        inline.close()
        XCTAssertThrowsError(try inline.verify())
        XCTAssertThrowsError(try inline.data(limit: 5))
    }

    func testInlineLocatorsCannotBecomeMediaSources() throws {
        let url = try mediaFixture(Data([1]), ext: "txt")
        let encoded = try FileResolver().capture(url).encoded()
        for uti in [PasteboardUTI.originalFile, PasteboardUTI.fileReference] {
            XCTAssertThrowsError(try MediaSource(.inline(uti: uti, data: encoded)))
        }
        XCTAssertThrowsError(try MediaSource(.inline(uti: PasteboardUTI.fileURL,
                                                     data: Data(url.absoluteString.utf8))))
    }

    func testRejectsPlaylistOrMarkupDisguisedAsMovie() async throws {
        for value in ["#EXTM3U\nhttps://example.invalid/a.ts", "<video src='https://example.invalid'/>"] {
            let bytes = Data(value.utf8)
            XCTAssertFalse(MediaAsset.recognizes(bytes))
            do {
                _ = try await MediaPreviewSupport.metadata(for: .inline(uti: "public.mpeg-4", data: bytes),
                                                           type: .video)
                XCTFail("External reference was accepted")
            } catch { XCTAssertEqual(error as? MediaPreviewError, .unsupported) }
        }
    }

    func testCancellationSuppressesPendingThumbnail() async throws {
        let bytes = try png()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await MediaPreviewSupport.thumbnail(for: .inline(uti: PasteboardUTI.png, data: bytes),
                                                           type: .image)
        }
        do {
            _ = try await task.value
            XCTFail("A cancelled request returned a thumbnail")
        } catch { XCTAssertTrue(error is CancellationError) }
    }

    @MainActor
    func testPreviewRemovalDropsTextAndRevokesLease() async throws {
        let file = try mediaFixture(Data("# Heading\n- body".utf8), ext: "md")
        let model = MediaPreviewModel()
        let reference = try FileResolver().capture(file)
        let task = Task { await model.load(.original(reference), type: .file) }
        defer { task.cancel(); model.reset() }
        for _ in 0..<200 where model.preview == nil && model.error == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        let preview = try XCTUnwrap(model.preview)
        XCTAssertTrue(preview.markdown)
        XCTAssertTrue(preview.text != nil)
        XCTAssertTrue(model.player == nil && !model.playing)
        model.reset()
        XCTAssertTrue(model.preview == nil && model.pageImage == nil)
        XCTAssertThrowsError(try preview.source.verify())
    }

    func testShortStereoWaveKeepsBothChannelsInTheSameTimeBucket() async throws {
        var samples = [Int16](repeating: 0, count: 80_000 * 2)
        // Frame 833 belongs in bucket zero. Counting interleaved samples puts its right channel in bucket one.
        samples[833 * 2] = 8_192
        samples[833 * 2 + 1] = .min
        samples[40_000 * 2] = -16_384
        samples[samples.count - 1] = 4_096
        let standard = wave(samples, channels: 2)
        // A valid extra RIFF chunk requires the regular decoder.
        var extended = standard
        extended.insert(contentsOf: Array("JUNK".utf8) + [4, 0, 0, 0, 1, 2, 3, 4], at: 36)
        var size = UInt32(extended.count - 8).littleEndian
        withUnsafeBytes(of: &size) { extended.replaceSubrange(4..<8, with: $0) }
        var expected = [Float](repeating: 0, count: 96)
        expected[0] = 1
        expected[48] = 0.5
        expected[95] = 0.125
        for (layout, data) in [("standard", standard), ("extra chunk", extended)] {
            let media = HistoryMedia.inline(uti: "com.microsoft.waveform-audio", data: data)
            let preview = try await MediaPreviewSupport.prepare(
                media, type: .music, pixels: MediaPreviewSupport.maxDimension
            )
            defer { preview.close() }
            XCTAssertEqual(preview.metadata.channels, 2, layout)
            XCTAssertEqual(try XCTUnwrap(preview.audioPeaks), expected, layout)
        }
    }

    func testQuietEightSecondWaveHasRealPeaksOnlyAtPreviewSize() async throws {
        let samples = (0..<64_000).map { index -> Int16 in
            let amplitude: Int16 = index < 32_000 ? 200 : 400
            return index % 4 == 1 ? amplitude : (index % 4 == 3 ? -amplitude : 0)
        }
        let media = HistoryMedia.inline(uti: "com.microsoft.waveform-audio", data: wave(samples))
        let details = try await MediaPreviewSupport.prepare(media, type: .music, pixels: nil)
        defer { details.close() }
        XCTAssertEqual(details.metadata.duration, 8)
        XCTAssertNil(details.audioPeaks)
        let preview = try await MediaPreviewSupport.prepare(media, type: .music, pixels: MediaPreviewSupport.maxDimension)
        defer { preview.close() }
        let expected = [Float](repeating: 0.5, count: 48) + [Float](repeating: 1, count: 48)
        XCTAssertEqual(try XCTUnwrap(preview.audioPeaks), expected)
    }

    func testPCM16WaveRequiresExactHeaderAndConfirmedMetadata() {
        let wav = wave([Int16](repeating: 0, count: 8_000))
        var metadata = MediaMetadata(fileName: nil, byteCount: wav.count, format: "WAV")
        metadata.channels = 1
        metadata.sampleRate = 8_000
        metadata.duration = 1
        let header = wav.prefix(44)
        XCTAssertEqual(MediaAsset.pcm16FrameCount(header, metadata: metadata), 8_000)
        XCTAssertNil(MediaAsset.pcm16FrameCount(header.dropLast(), metadata: metadata))
        var truncated = MediaMetadata(fileName: nil, byteCount: wav.count - 2, format: "WAV")
        truncated.channels = 1
        truncated.sampleRate = 8_000
        truncated.duration = 1
        XCTAssertNil(MediaAsset.pcm16FrameCount(header, metadata: truncated))

        // Change each signature, format field and length independently.
        for offset in [0, 4, 8, 12, 16, 20, 22, 24, 28, 32, 34, 36, 40] {
            var invalid = header
            invalid[offset] ^= 1
            XCTAssertNil(MediaAsset.pcm16FrameCount(invalid, metadata: metadata), "Offset \(offset)")
        }
        for offset in [4, 16, 24, 28, 40] {
            var oversized = header
            oversized.replaceSubrange(offset..<(offset + 4), with: [UInt8](repeating: 255, count: 4))
            XCTAssertNil(MediaAsset.pcm16FrameCount(oversized, metadata: metadata), "Offset \(offset)")
        }
        let partial = wave([Int16](repeating: 0, count: 8_001), channels: 2)
        var stereo = MediaMetadata(fileName: nil, byteCount: partial.count, format: "WAV")
        stereo.channels = 2
        stereo.sampleRate = 8_000
        stereo.duration = 0.5
        XCTAssertNil(MediaAsset.pcm16FrameCount(partial.prefix(44), metadata: stereo))

        metadata.channels = 2
        XCTAssertNil(MediaAsset.pcm16FrameCount(header, metadata: metadata))
        metadata.channels = 1
        metadata.sampleRate = 16_000
        XCTAssertNil(MediaAsset.pcm16FrameCount(header, metadata: metadata))
        metadata.sampleRate = 8_000
        metadata.duration = 0.99
        XCTAssertNil(MediaAsset.pcm16FrameCount(header, metadata: metadata))
    }

    private func wave(_ samples: [Int16], channels: UInt32 = 1) -> Data {
        var wav = Data("RIFF".utf8)
        func append(_ value: UInt32) {
            var word = value.littleEndian
            withUnsafeBytes(of: &word) { wav.append(contentsOf: $0) }
        }
        let length = UInt32(samples.count * 2)
        append(length + 36)
        wav.append(contentsOf: "WAVEfmt ".utf8)
        append(16)
        append((channels << 16) | 1)
        append(8000)
        append(16_000 * channels)
        append(0x0010_0000 | (2 * channels))
        wav.append(contentsOf: "data".utf8)
        append(length)
        samples.withUnsafeBytes { wav.append(contentsOf: $0) }
        return wav
    }

    func testSyntheticPCMMetadataWithoutAnyPlayback() async throws {
        var wav = wave([Int16](repeating: 0, count: 8_000))
        let metadata = try await MediaPreviewSupport.metadata(
            for: .inline(uti: "com.microsoft.waveform-audio", data: wav), type: .music
        )
        let full = try await MediaPreviewSupport.prepare(
            .inline(uti: "com.microsoft.waveform-audio", data: wav), type: .music,
            pixels: MediaPreviewSupport.maxDimension)
        defer { full.close() }
        let silence = try XCTUnwrap(full.audioPeaks)
        XCTAssertEqual(silence.count, 96)
        XCTAssertTrue(silence.allSatisfy { $0 == 0 })
        wav[44] = 0xff
        wav[45] = 0x7f
        let pulse = try await MediaPreviewSupport.prepare(
            .inline(uti: "com.microsoft.waveform-audio", data: wav), type: .music,
            pixels: MediaPreviewSupport.maxDimension)
        defer { pulse.close() }
        let signal = try XCTUnwrap(pulse.audioPeaks)
        XCTAssertEqual(signal.first, 1)
        XCTAssertTrue(signal.dropFirst().allSatisfy { $0 == 0 })
        let thumb = try await MediaPreviewSupport.prepare(
            .inline(uti: "com.microsoft.waveform-audio", data: wav), type: .music, pixels: 120)
        defer { thumb.close() }
        XCTAssertNil(thumb.audioPeaks)
        XCTAssertEqual(metadata.channels, 1)
        XCTAssertEqual(metadata.sampleRate, 8000)
        XCTAssertEqual(try XCTUnwrap(metadata.duration), 1, accuracy: 0.05)
        XCTAssertTrue(metadata.hasAudio == true)
        XCTAssertNil(metadata.frameRate)
    }
}
