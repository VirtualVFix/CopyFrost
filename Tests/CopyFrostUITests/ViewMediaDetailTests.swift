// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import CoreGraphics
import ImageIO
import XCTest
@testable import CopyFrostUI

final class ViewMediaDetailTests: XCTestCase {
    private func imageData() throws -> Data {
        let context = try XCTUnwrap(CGContext(data: nil, width: 96, height: 48, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        let data = NSMutableData()
        let writer = try XCTUnwrap(CGImageDestinationCreateWithData(data as CFMutableData,
                                                                    PasteboardUTI.png as CFString, 1, nil))
        let properties: [CFString: Any] = [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 72]
        CGImageDestinationAddImage(writer, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        return data as Data
    }

    func testPreparedImageDetailsUseSourcePixelsAndPrintResolutionForAllStorageKinds() async throws {
        let bytes = try imageData()
        let file = try mediaFixture(bytes, ext: "png")
        let reference = try FileResolver().capture(file)
        let sources: [HistoryMedia] = [.inline(uti: PasteboardUTI.png, data: bytes),
                                       .original(reference), .proxy(reference)]
        for source in sources {
            let result = try await MediaPreviewSupport.thumbnail(for: source, type: .image, maxPixelSize: 24)
            let thumbnail = try XCTUnwrap(result)
            XCTAssertLessThanOrEqual(thumbnail.image.width, 24)
            let info = thumbnail.metadata
            XCTAssertEqual(info.byteCount, bytes.count)
            XCTAssertEqual(info.format, "PNG")
            XCTAssertEqual(try XCTUnwrap(info.dpiX), 144, accuracy: 1)
            XCTAssertEqual(try XCTUnwrap(info.dpiY), 72, accuracy: 1)
            let fields = info.detailFields
            XCTAssertTrue(fields.contains { $0.label == "Dimensions" && $0.value == "96 × 48 px" })
            XCTAssertTrue(fields.contains { $0.label == "Print resolution" && $0.value == "144 × 72 dpi" })
            let size = info.fileName == nil ? "Size" : "Original size"
            XCTAssertTrue(fields.contains { $0.label == size && $0.value.contains(bytes.count.formatted()) })
        }
    }

    @MainActor
    func testLivePreviewDropsMetadataWhenOriginalIsReplaced() async throws {
        let bytes = try imageData()
        let file = try mediaFixture(bytes, ext: "png")
        let reference = try FileResolver().capture(file)
        let model = MediaPreviewModel()
        let load = Task { await model.load(.proxy(reference), type: .image) }
        defer { load.cancel(); model.reset() }
        for _ in 0..<200 where model.preview == nil && model.error == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        let preview = try XCTUnwrap(model.preview)
        XCTAssertEqual(preview.metadata.width, 96)
        XCTAssertEqual(preview.metadata.byteCount, bytes.count)
        try Data([1, 2, 3]).write(to: file, options: .atomic)
        for _ in 0..<200 where model.error == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(model.error, .unavailable)
        XCTAssertNil(model.preview)
        XCTAssertThrowsError(try preview.source.verify())
    }

    func testLargeOriginalIncludesExactBytesAndOmitsUnknownMeasurements() {
        var image = MediaMetadata(fileName: "Sample.png", byteCount: 123_456, format: "PNG")
        image.dpiX = 72
        image.width = 800
        let fields = image.detailFields
        XCTAssertTrue(fields.contains { $0.label == "Original size" && $0.value.contains(123_456.formatted()) })
        XCTAssertFalse(fields.contains { ["Dimensions", "Resolution", "Print resolution", "Alpha"].contains($0.label) })
    }

    func testMovieAudioAndDocumentFieldsStaySpecificToTheSource() {
        var movie = MediaMetadata(fileName: nil, byteCount: 450, format: "MP4")
        movie.width = 640
        movie.height = 360
        movie.duration = 6
        movie.frameRate = 24
        movie.videoCodec = "H.264"
        movie.hasAudio = false
        XCTAssertTrue(movie.detailFields.contains { $0.label == "Resolution" && $0.value == "640 × 360 px" })
        XCTAssertTrue(movie.detailFields.contains { $0.label == "Frame rate" && $0.value.contains("24") })
        XCTAssertTrue(movie.detailFields.contains { $0.label == "Video" && $0.value == "H.264" })
        XCTAssertTrue(movie.detailFields.contains { $0.label == "Audio" && $0.value == "No audio" })
        var audio = MediaMetadata(fileName: nil, byteCount: 256, format: "WAV")
        audio.duration = 1
        audio.sampleRate = 8000
        audio.channels = 1
        XCTAssertTrue(audio.detailFields.contains { $0.label == "Channels" && $0.value == "Mono" })
        XCTAssertTrue(audio.detailFields.contains { $0.label == "Sample rate" && $0.value == "8000 Hz" })
        XCTAssertFalse(audio.detailFields.contains { $0.label == "Resolution" })
        var pdf = MediaMetadata(fileName: "Guide.pdf", byteCount: 384, format: "PDF")
        pdf.pageCount = 2
        XCTAssertTrue(pdf.detailFields.contains { $0.label == "Pages" && $0.value == "2 pages" })
        let file = MediaMetadata(fileName: "Sample.zip", byteCount: 384, format: "ZIP")
        XCTAssertEqual(file.detailFields.map(\.label), ["Format", "Original size"])
    }

    @MainActor
    func testMissingOriginalSummaryUsesOnlyAuthorizedRowFacts() {
        func summary(_ status: FileAvailability, name: String? = "Sample.mp4", protected: Bool = false,
                     unreadable: Bool = false, expired: Bool = false, recopy: Bool = false) -> String? {
            let row = HistoryRow(id: UUID(), primaryType: .video, sourceBundleID: nil, sourceAppName: nil,
                                 capturedAt: .distantPast, expiresAt: expired ? .distantPast : nil,
                                 pinned: false, redacted: protected, byteSize: 123, preview: "", labels: [],
                                 unreadable: unreadable, revision: UUID(), fileAvailability: status,
                                 requiresRecopy: recopy, referenceName: name)
            return PreviewMetadata(row: row, summary: nil, media: true, openProxy: {
                XCTFail("Displaying a summary must not request recovery")
            }).summary
        }
        XCTAssertNil(summary(.available))
        for status in [FileAvailability.inBin, .deleted, .unavailable] {
            XCTAssertEqual(summary(status), "Video · Sample.mp4 · 123 B")
            XCTAssertEqual(summary(status, name: nil), "Video")
            XCTAssertNil(summary(status, protected: true))
            XCTAssertNil(summary(status, unreadable: true))
            XCTAssertNil(summary(status, expired: true))
            XCTAssertNil(summary(status, recopy: true))
        }
    }
}
