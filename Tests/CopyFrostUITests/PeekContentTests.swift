// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class PeekContentTests: XCTestCase {
    func testAllTransformsIncludesEveryPinEvenWhenAllArePinned() {
        let menu = PreviewTransformChoices(media: [], text: [.builtin(.straightQuotes), .builtin(.trimWhitespace)],
                                           pinIDs: ["trim", "quotes"])
        XCTAssertEqual(menu.pins.map(\.id), ["trim", "quotes"])
        XCTAssertEqual(menu.all.map(\.id), ["quotes", "trim"])
    }

    func testMixedRoutesKeepVerifiedMediaOnceAndRespectPinOrder() {
        let menu = PreviewTransformChoices(media: [.dimensions, .fileName],
                                           text: [.builtin(.trimWhitespace), .builtin(.fileName)],
                                           pinIDs: ["fileName", "trim", "unavailable"])
        XCTAssertEqual(menu.pins.map(\.id), ["fileName", "trim"])
        XCTAssertEqual(menu.all.map(\.id), ["dimensions", "fileName", "trim"])
        XCTAssertEqual(menu.unpinned.map(\.id), ["dimensions"])
        guard case .media(.fileName) = menu.pins.first,
              case .media(.fileName) = menu.all.dropFirst().first else {
            return XCTFail("Expected verified media on both routes")
        }
    }

    func testBinaryMediaKeepsItsDirectChoicesWithoutTextPins() {
        let menu = PreviewTransformChoices(media: [.dimensions], text: [], pinIDs: ["trim"])
        XCTAssertTrue(menu.pins.isEmpty)
        XCTAssertEqual(menu.unpinned.map(\.id), ["dimensions"])
    }

    func testMeasuredPeekKeepsCardOverflowAndTopEdgeAcrossResize() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let layout = StripLayout(limit: 2, itemCount: 17, expanded: true, noticeHeight: 40, peekHeight: 80)
        let initial = CGRect(x: 0, y: 400, width: 984, height: 295 + 40 + 9 + 80)
        XCTAssertEqual(layout.size(fitting: visible.size, preferredWidth: 984), initial.size)
        let resize = StripResize(left: false, initial: initial, startX: 984)
        let narrowed = resize.frame(at: 983, visible: visible, layout: layout)
        XCTAssertEqual(narrowed.height, initial.height + 27)
        XCTAssertEqual(narrowed.maxY, initial.maxY)
        XCTAssertEqual(layout.size(fitting: CGSize(width: 983, height: 400)).height, 174 + 40 + 9 + 80)
    }

    func testFailedInlineImageStillLaysOutItsIndependentCaption() async {
        let row = HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                             byteSize: 1, preview: "", labels: [], hasPlainText: true, revision: UUID())
        let media = HistoryMedia.inline(uti: PasteboardUTI.png, data: Data([0]))
        let model = MediaPreviewModel()
        defer { model.reset() }
        await model.load(media, type: .image)
        XCTAssertNotNil(model.error)
        XCTAssertNil(model.preview)
        func height(_ caption: String?) -> CGFloat {
            let peek = PeekImagePreview(model: model, media: media, row: row, caption: caption,
                                        search: "caption", openProxy: {})
            return NSHostingView(rootView: peek.frame(width: 460).fixedSize()).fittingSize.height
        }
        let failureOnly = height(nil)
        XCTAssertGreaterThan(failureOnly, 0)
        XCTAssertEqual(height(""), failureOnly, accuracy: 1)
        XCTAssertEqual(height("Synthetic caption") - failureOnly, 18, accuracy: 3)
        XCTAssertEqual(height(String(repeating: "Synthetic caption\n", count: 40)) - failureOnly, 90, accuracy: 1)
    }

    func testCaptionAddsOneLineBetweenPosterAndDimensions() {
        let row = HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: .distantPast, expiresAt: nil, pinned: true, redacted: false,
                             byteSize: 64, preview: "", labels: [], hasPlainText: true, revision: UUID())
        func height(_ caption: String?) -> CGFloat {
            let photo = PeekPhoto(image: Image(systemName: "photo"), caption: caption, width: 960, height: 540,
                                  row: row, openProxy: {})
            return NSHostingView(rootView: photo.frame(width: 460).fixedSize()).fittingSize.height
        }
        let posterAndDimensions = height(nil)
        XCTAssertEqual(posterAndDimensions, 218 + 6 + 16, accuracy: 3)
        let captioned = height("Synthetic caption")
        XCTAssertEqual(captioned - posterAndDimensions, 18, accuracy: 3)
        XCTAssertLessThanOrEqual(captioned + 12 + 11 + 28 + 11, 325)
        let long = height(String(repeating: "Synthetic caption\n", count: 40))
        XCTAssertEqual(long - posterAndDimensions, 90, accuracy: 1)
    }

    private func picture(_ width: Int, _ height: Int) throws -> Image {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        return Image(decorative: try XCTUnwrap(context.makeImage()), scale: 1)
    }

    func testStripPosterKeepsThePictureShapeAndNeverEnlargesIt() throws {
        let row = HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                             byteSize: 64, preview: "", labels: [], revision: UUID())
        func height(_ width: Int, _ height: Int) throws -> CGFloat {
            let photo = PeekPhoto(image: try picture(width, height), caption: nil, width: width, height: height,
                                  row: row, openProxy: {}, poster: StripLayout.poster)
            // Without a caption the size line sits 6 points under the picture.
            return NSHostingController(rootView: photo).sizeThatFits(in: CGSize(width: 900, height: 2_000)).height - 6 - 16
        }
        XCTAssertEqual(try height(960, 540), 218, accuracy: 2)
        XCTAssertEqual(try height(300, 1_200), 218, accuracy: 2)
        XCTAssertEqual(try height(120, 90), 90, accuracy: 2)
    }

    /// The History list asks a Peek for its own height, so nothing else limits a tall picture.
    func testATallPictureStaysInsideItsFrameInTheHistoryList() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 300, height: 1_200, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 300, height: 1_200))
        let row = HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                             byteSize: 64, preview: "", labels: [], revision: UUID())
        let photo = PeekPhoto(image: Image(decorative: try XCTUnwrap(context.makeImage()), scale: 1), caption: nil,
                              width: 300, height: 1_200, row: row, openProxy: {})
            .frame(width: 460).fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 600).background(.white)
        let renderer = ImageRenderer(content: photo)
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        let red = (0..<bitmap.pixelsHigh).filter { y in
            guard let color = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: y) else { return false }
            return color.redComponent > 0.8 && color.greenComponent < 0.3
        }
        XCTAssertEqual(red.first ?? 0, 600, accuracy: 1)
        XCTAssertEqual(red.count, Int(StripLayout.poster), accuracy: 2)
    }

    func testStripMakesRoomForTheWholeAudioPlayer() async throws {
        var samples = [Int16](repeating: 0, count: 8_000)
        samples[4_000] = .max
        var wave = Data("RIFF".utf8)
        func append(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { wave.append(contentsOf: $0) } }
        append(UInt32(samples.count * 2 + 36))
        wave.append(contentsOf: "WAVEfmt ".utf8)
        for value in [16, 0x0001_0001, 8_000, 16_000, 0x0010_0002] as [UInt32] { append(value) }
        wave.append(contentsOf: "data".utf8)
        append(UInt32(samples.count * 2))
        samples.withUnsafeBytes { wave.append(contentsOf: $0) }

        let media = HistoryMedia.inline(uti: "com.microsoft.waveform-audio", data: wave)
        let row = HistoryRow(id: UUID(), primaryType: .music, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                             byteSize: wave.count, preview: "", labels: [], revision: UUID())
        let model = MediaPreviewModel()
        let task = Task { await model.load(media, type: .music) }
        defer { task.cancel(); model.reset() }
        for _ in 0..<200 where model.preview == nil && model.error == nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotNil(model.preview)
        let player = MediaPreview(media: media, row: row, model: model, growing: true) { _ in
            PreviewMetadata(row: row, summary: "0:01", media: true, openProxy: {})
        }
        let host = NSHostingView(rootView: player.frame(width: 900).fixedSize())
        // Cover and title, waveform, scrubber, times and the buttons.
        XCTAssertGreaterThan(host.fittingSize.height, 230)
        XCTAssertLessThan(host.fittingSize.height, 300)
    }
}
#endif
