// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore
import CoreGraphics
import ImageIO
import XCTest
@testable import CopyNestUI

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

    func testSyntheticPCMMetadataWithoutAnyPlayback() async throws {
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
