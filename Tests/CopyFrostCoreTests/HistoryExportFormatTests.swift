// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import ImageIO
import XCTest
@testable import CopyFrostCore

final class HistoryExportFormatTests: XCTestCase {
    private func choices(
        _ type: PrimaryType, _ payloads: [(String, Data)], name: String? = nil
    ) -> (PasteRequest, [HistoryExportFormat]) {
        let text = payloads.first { $0.0 == PasteboardUTI.utf8PlainText }.flatMap { String(data: $0.1, encoding: .utf8) }
        let row = HistoryRow(
            id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
            capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
            byteSize: 0, preview: "", labels: [], fileName: name, hasPlainText: text != nil, revision: UUID()
        )
        let request = PasteRequest(formats: payloads.map { .init(uti: $0.0, data: $0.1) },
                                   plainText: text, concealed: row.isProtected, sourceBundleID: nil)
        return (request, HistoryExportFormat.choices(for: request, row: row))
    }

    func testStoredRTFAndPlainTextRemainSeparateAndNamesHaveOneExtension() throws {
        let text = Data("Synthetic text".utf8)
        let rich = Data(#"{\rtf1 Synthetic text}"#.utf8)
        let (request, formats) = choices(.text, [(PasteboardUTI.utf8PlainText, text), (PasteboardUTI.rtf, rich)])
        XCTAssertEqual(formats.map(\.kind), [.formattedText, .plainText, .markdown])
        let first = try XCTUnwrap(formats.first)
        XCTAssertTrue(try first.output(request) == rich)
        let plain = try XCTUnwrap(formats.first { $0.kind == .plainText })
        XCTAssertTrue(try plain.output(request) == text)
        XCTAssertEqual(try first.filename(base: "Note.RTF.rtf"), "Note.rtf")
        for invalid in ["", "  ", ".", "..", "Bad/Name", "Bad:Name", "Bad\u{0}Name"] {
            XCTAssertThrowsError(try first.filename(base: invalid))
        }
    }

    func testInternetLocationContainsOnlyTheURLAndRejectsNonWebSchemes() throws {
        let bytes = Data("https://example.invalid/path".utf8)
        let (request, formats) = choices(.link, [(PasteboardUTI.url, bytes)])
        let web = try XCTUnwrap(formats.first { $0.kind == .internetLocation })
        let plist = try PropertyListSerialization.propertyList(from: web.output(request), format: nil)
        let fields = try XCTUnwrap(plist as? [String: String])
        XCTAssertTrue(fields == ["URL": "https://example.invalid/path"])
        let (_, other) = choices(.link, [(PasteboardUTI.url, Data("file:///sample".utf8))])
        XCTAssertFalse(other.contains { $0.kind == .internetLocation })
    }

    func testInternalPayloadsAndExclusionMarkersNeverBecomeFileFormats() {
        let types = [PasteboardUTI.fileReference, PasteboardUTI.originalFile, PasteboardUTI.fileURL,
                     PasteboardUTI.ocrText] + PasteboardMarker.allCases.map(\.rawValue)
        let (_, formats) = choices(.other, types.map { ($0, Data([1])) })
        XCTAssertTrue(formats.isEmpty)
    }

    func testImageConversionProducesTheChosenFormatAndPreservesDimensions() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 3, height: 2, bitsPerComponent: 8,
                                             bytesPerRow: 12, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        let bytes = NSMutableData()
        let encoder = try XCTUnwrap(CGImageDestinationCreateWithData(bytes, PasteboardUTI.png as CFString, 1, nil))
        CGImageDestinationAddImage(encoder, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(encoder))
        var data = bytes as Data
        for (input, choice, output) in [(PasteboardUTI.png, HistoryExportFormat.Kind.jpeg, "public.jpeg"),
                                       ("public.jpeg", .png, PasteboardUTI.png)] {
            let (request, formats) = choices(.image, [(input, data)])
            let conversion = try XCTUnwrap(formats.first { $0.kind == choice })
            data = try conversion.output(request)
            let result = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            XCTAssertTrue(CGImageSourceGetType(result) as String? == output)
            let decoded = try XCTUnwrap(CGImageSourceCreateImageAtIndex(result, 0, nil))
            XCTAssertEqual(decoded.width, 3)
            XCTAssertEqual(decoded.height, 2)
        }
    }

    func testOriginalMediaAndPDFKeepTheExactPayload() throws {
        let data = Data([0, 1, 2, 255])
        for uti in [PasteboardUTI.pdf, "public.mpeg-4", "public.mp3", "public.jpeg"] {
            let (request, formats) = choices(.file, [(uti, data)])
            let original = try XCTUnwrap(formats.first)
            XCTAssertEqual(original.kind, .original)
            XCTAssertTrue(try original.output(request) == data)
        }
    }

    func testSourceAndColorExtensionsHavePlainTextFallback() {
        let payload = [(PasteboardUTI.utf8PlainText, Data("Synthetic".utf8))]
        for ext in ["swift", "json", "srt", "md"] {
            let (_, formats) = choices(.text, payload, name: "Sample." + ext)
            XCTAssertEqual(formats.first?.fileExtension, ext)
            XCTAssertTrue(formats.contains { $0.kind == .plainText })
        }
        let (_, formats) = choices(.color, payload)
        XCTAssertEqual(formats.map(\.fileExtension), ["txt", "css"])
    }
}
