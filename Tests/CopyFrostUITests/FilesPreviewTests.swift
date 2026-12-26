// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import CryptoKit
import GRDB
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// How the preview draws files, pictures, links and conversion results.
@MainActor
final class FilesPreviewTests: XCTestCase {
    private let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())

    private struct Shown {
        let vm: HistoryPanelViewModel
        let controller: PreviewController
        let query: HistoryQuery
        let row: HistoryRow
    }

    func testAPlainTextFileReadsAsADocument() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("MMMM synthetic first line that runs well across\nSecond synthetic line.\n".utf8).write(to: file)
        let reference = try FileResolver().capture(file)
        let bytes = try reference.encoded()
        let item = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.fileReference, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: reference.primaryType, capturedAt: Date(), byteSize: bytes.count,
            contentHash: reference.fingerprint(using: crypto),
            encryption: EncryptionMetadata(keyID: crypto.keyID), fileName: file.lastPathComponent)

        for peek in [false, true] {
            let shown = try await select(item, peek: peek)
            let query = shown.query
            shown.controller.loadMedia = { row in
                guard let revision = row.revision else { return nil }
                return try? await query.mediaPreview(for: row.id, revision: revision)
            }
            XCTAssertFalse(shown.row.hasPlainText, "A file record offers no text delivery")
            // A Peek has no header above the text.
            let top: CGFloat = peek ? 4 : 75
            // Until the file is read the header stands mid-pane, and a loading note is far shorter than the text.
            let bitmap = try await draw(shown) {
                try (peek || self.line(in: $0, below: 4, above: 60) != nil)
                    && (self.line(in: $0, below: top).map { $0.left < 40 && $0.right > 250 } ?? false)
            }
            // A source block insets its text by another 13 points.
            let first = try XCTUnwrap(line(in: bitmap, below: top))
            XCTAssertLessThan(first.left, 24, "peek: \(peek)")
        }
    }

    func testACaptionStandsUnderItsPicture() async throws {
        let shown = try await select(try picture(caption: true))
        shown.controller.loadAttachedText = { _ in "Synthetic caption that runs well across the preview" }
        let bitmap = try await draw(shown) { try self.lastRed($0) != nil }
        let under = try XCTUnwrap(lastRed(bitmap))
        let first = try XCTUnwrap(line(in: bitmap, below: under + 2))
        // The pixel size is a short line.
        XCTAssertGreaterThan(first.right, 200)
    }

    func testThePreviewHeaderKeepsItsPictureWithoutRowThumbnails() async throws {
        let shown = try await select(try picture(caption: false))
        let bitmap = try await draw(shown) { try self.lastRed($0) != nil }
        var header = false
        for y in stride(from: CGFloat(4), to: 56, by: 2) {
            for x in stride(from: CGFloat(8), to: 56, by: 2) where try isRed(bitmap, x, y) { header = true }
        }
        XCTAssertTrue(header)
    }

    func testLocateOriginalIsAPlainButton() async throws {
        let shown = try await select(try picture(caption: false), availability: .deleted)
        XCTAssertTrue(shown.row.originalUnavailable)
        let bitmap = try await draw(shown) { try self.line(in: $0, below: 75) != nil }
        var blue: [CGFloat] = []
        for y in stride(from: CGFloat(90), to: 420, by: 2) {
            for x in stride(from: CGFloat(140), to: 280, by: 4) {
                let color = try bitmap.rgb(x, y, width: 420)
                if color[2] > color[0] + 50 { blue.append(y) }
            }
        }
        XCTAssertEqual(blue, [])
    }

    func testAnOpenableLinkStandsInItsOwnBox() throws {
        let view = PreviewTextView(source: "https://example.org/review/42", syntax: nil, markdown: false, openLink: {})
        let hosted = LaidOutView(view.frame(width: 320, height: 80, alignment: .top).background(Color.white),
                                 size: CGSize(width: 320, height: 80))
        defer { hosted.close() }
        let beside = try hosted.bitmap().rgb(310, 14, width: 320)
        XCTAssertLessThan(beside[0], 245, "\(beside)")
    }

    func testOnlyTheCMYKRowSaysItIsApproximate() {
        let note = "CMYK is approximate. No printer profile applied."
        XCTAssertEqual(TransformColorFormat.cmyk.previewHelp(enabled: true), note)
        XCTAssertEqual(TransformColorFormat.cmyk.previewHelp(enabled: false), note)
        XCTAssertEqual(TransformColorFormat.rgb.previewHelp(enabled: true), "Review RGB conversion")
        XCTAssertEqual(TransformColorFormat.hex.previewHelp(enabled: false), "Enable Color format in Transforms")
    }

    func testEveryFailureNamesTheProblemAndNeverQuotesTheText() async {
        let script = Transform.userScript(UserScript(name: "Inactive", source: "", enabled: true))
        for (transform, message) in [(Transform.builtin(.jsonPretty), "This text isn’t valid JSON."),
                                     (.builtin(.jsonMinify), "This text isn’t valid JSON."),
                                     (.builtin(.base64Decode), "This isn’t valid Base64 text."),
                                     (.builtin(.urlDecode), "This text isn’t valid URL encoding."),
                                     (script, "This transform isn’t available.")] {
            do {
                _ = try await TransformEngine().apply(transform, to: "{synthetic%")
                XCTFail("\(transform.displayTitle) accepted a broken sample")
            } catch {
                XCTAssertEqual(transformFailureMessage(error, for: transform), message)
            }
        }
        let limit = TransformFailure("Text exceeds 64 KiB.")
        XCTAssertEqual(transformFailureMessage(limit, for: .builtin(.jsonPretty)), "Text exceeds 64 KiB.")
    }

    private func select(_ item: ClipItem, peek: Bool = false,
                        availability: FileAvailability? = nil) async throws -> Shown {
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        try await store.insert(item)
        if let availability {
            try await store.dbQueue.write { [crypto] db in
                try db.execute(sql: "UPDATE items SET file_availability = ?", arguments: [availability.rawValue])
                try StoredPolicy.sign(db, id: item.id.uuidString, crypto: crypto)
            }
        }
        var settings = AppSettings.default
        settings.previewPaneEnabled = !peek
        settings.showImageThumbnails = false
        settings.idleLockSeconds = 0
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let vm = HistoryPanelViewModel(query: query, settings: settings, onPaste: { _, _, _ in })
        await vm.reload()
        vm.select(item.id)
        if peek { vm.togglePeek() }
        await vm.detailTask?.value
        let controller = PreviewController()
        controller.bind(to: vm)
        return Shown(vm: vm, controller: controller, query: query, row: try XCTUnwrap(vm.rows.first))
    }

    private func picture(caption: Bool) throws -> ClipItem {
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 400, pixelsHigh: 100, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 400, height: 100).fill()
        NSGraphicsContext.restoreGraphicsState()
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        var refs = [ContentRef(uti: PasteboardUTI.png, storage: .inline(data), byteSize: data.count)]
        if caption {
            let text = Data("Synthetic caption".utf8)
            refs.append(ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(text), byteSize: text.count))
        }
        return ClipItem(contentRefs: refs, primaryType: .image, capturedAt: Date(), byteSize: data.count,
                        contentHash: crypto.mac(data), encryption: EncryptionMetadata(keyID: crypto.keyID))
    }

    /// Hosts the preview and waits until the loaded content draws what the check looks for.
    private func draw(_ shown: Shown, until ready: (NSBitmapImageRep) throws -> Bool) async throws -> NSBitmapImageRep {
        let view = DetailPaneView(detail: shown.vm.detail, row: shown.row, isMaskedForRecording: false,
                                  fixedPaneWidth: false, viewModel: shown.vm, controller: shown.controller)
            .frame(width: 420, height: 480, alignment: .top).background(Color.white)
        let hosted = LaidOutView(view, size: CGSize(width: 420, height: 480))
        defer { hosted.close() }
        var bitmap = try hosted.bitmap()
        for _ in 0..<100 {
            if try ready(bitmap) { break }
            try await Task.sleep(for: .milliseconds(50))
            hosted.host.layoutSubtreeIfNeeded()
            bitmap = try hosted.bitmap()
        }
        XCTAssertTrue(try ready(bitmap), "The preview never drew its content")
        return bitmap
    }

    /// The ends of the first band of ink in the preview's body at or below `top`, in points. The action bar is lower.
    private func line(in bitmap: NSBitmapImageRep, below top: CGFloat,
                      above bottom: CGFloat = 330) throws -> (left: CGFloat, right: CGFloat)? {
        func ink(_ y: CGFloat) throws -> [CGFloat] {
            try stride(from: CGFloat(2), to: 418, by: 1).filter {
                try bitmap.rgb($0, y, width: 420).contains { $0 < 170 }
            }
        }
        for y in stride(from: top, to: bottom, by: 1) where try !ink(y).isEmpty {
            let band = try stride(from: y, to: y + 12, by: 1).flatMap { try ink($0) }
            return (band.min() ?? 0, band.max() ?? 0)
        }
        return nil
    }

    private func isRed(_ bitmap: NSBitmapImageRep, _ x: CGFloat, _ y: CGFloat) throws -> Bool {
        let color = try bitmap.rgb(x, y, width: 420)
        return color[0] > 200 && color[1] < 90 && color[2] < 90
    }

    /// The bottom of the large picture, which crosses the middle of the preview.
    private func lastRed(_ bitmap: NSBitmapImageRep) throws -> CGFloat? {
        var last: CGFloat?
        for y in stride(from: CGFloat(60), to: 470, by: 1) where try isRed(bitmap, 210, y) { last = y }
        return last
    }
}
#endif
