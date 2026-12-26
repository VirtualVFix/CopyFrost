// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import ImageIO
import XCTest
import os
@testable import CopyFrostCore

final class HistoryExportWriterTests: ClipStoreTestCase {
    private func access(
        ticket: @escaping @Sendable () -> Bool = { true },
        selected: @escaping @MainActor @Sendable (UUID, UUID) -> Bool = { _, _ in true },
        reveal: @escaping @MainActor @Sendable (UUID, UUID) async -> Bool = { _, _ in
            XCTFail("Unexpected reveal")
            return false
        },
        revealed: @escaping @MainActor @Sendable (UUID, UUID) -> Bool = { _, _ in false },
        commit: @escaping @MainActor @Sendable (URL) -> Bool = { _ in true }
    ) -> HistoryExportAccess {
        HistoryExportAccess(ifCurrent: ticket, isCurrent: selected, authorizeReveal: reveal,
                            isRevealed: revealed, willCommit: commit)
    }

    private func prepare(_ id: UUID, using policy: HistoryExportAccess? = nil) async throws -> HistoryExportSource {
        let row = try await query.deliveryRow(for: id)
        return try await HistoryExportSource.prepare(row: XCTUnwrap(row), query: query, access: policy ?? access())
    }

    private func write(
        _ source: HistoryExportSource, to url: URL, format: HistoryExportFormat? = nil,
        collision: HistoryExportCollision = .cancel,
        confirm: @escaping @MainActor @Sendable () -> Bool = { XCTFail("Unexpected warning"); return false },
        progress: @escaping @MainActor @Sendable (Double) -> Void = { _ in }
    ) async throws {
        try await HistoryExportWriter.write(source, format: format ?? source.preferredFormat(.matchContent),
                                            to: url, collision: { collision }, confirmUnprotected: confirm,
                                            progress: progress)
    }

    private func expectFailure(
        _ expected: HistoryExportError, _ operation: () async throws -> Void,
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            try await operation()
            XCTFail("Expected export refusal", file: file, line: line)
        } catch {
            XCTAssertTrue(error as? HistoryExportError == expected, "Unexpected refusal", file: file, line: line)
        }
    }

    private func fileItem(_ url: URL, proxy: Bool) async throws -> UUID {
        let ref = try FileResolver().capture(url)
        let bytes = try ref.encoded()
        let uti = proxy ? PasteboardUTI.fileReference : PasteboardUTI.originalFile
        let item = ClipItem(
            contentRefs: [ContentRef(uti: uti, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: ref.primaryType, byteSize: bytes.count,
            contentHash: proxy ? ref.fingerprint(using: crypto) : ref.originalFingerprint(using: crypto),
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        try await store.insert(item)
        return item.id
    }

    private func imageBytes(width: Int = 3, uti: String = PasteboardUTI.png) throws -> Data {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: 2, bitsPerComponent: 8,
                                             bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        let buffer = NSMutableData()
        let encoder = try XCTUnwrap(CGImageDestinationCreateWithData(buffer, uti as CFString, 1, nil))
        CGImageDestinationAddImage(encoder, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(encoder))
        return buffer as Data
    }

    private func videoRow(redacted: Bool = false) async throws -> HistoryRow {
        let bytes = Data([0, 0, 0, 8, 102, 116, 121, 112])
        let item = ClipItem(contentRefs: [
            ContentRef(uti: "public.mpeg-4", storage: .inline(bytes), byteSize: bytes.count)
        ], primaryType: .video, redacted: redacted, byteSize: bytes.count,
           contentHash: Self.randomHash(), encryption: EncryptionMetadata(keyID: crypto.keyID),
           fileName: "Synthetic movie.mp4")
        try await store.insert(item)
        let row = try await query.deliveryRow(for: item.id)
        return try XCTUnwrap(row)
    }

    private func frameSource(
        _ row: HistoryRow, png: Data, using policy: HistoryExportAccess? = nil
    ) async throws -> HistoryExportSource {
        let content = HistoryExportContent.videoFrame(id: row.id, revision: try XCTUnwrap(row.revision), png: png)
        return try await HistoryExportSource.prepare(row: row, query: query, access: policy ?? access(), content: content)
    }

    func testFrameExportsOnlyTheConfirmedPNGAndLeavesOrdinaryVideoExportAvailable() async throws {
        let row = try await videoRow()
        let png = try imageBytes()
        let frame = try await frameSource(row, png: png)
        XCTAssertTrue(frame.isVideoFrame)
        XCTAssertEqual(frame.formats.map(\.kind), [.png])
        let format = frame.preferredFormat(.markdown)
        XCTAssertTrue(try format.filename(base: frame.suggestedBase) == "Video frame.png")
        let folder = try makeSyntheticDirectory()
        let target = folder.appendingPathComponent("Still.png")
        let movie = folder.appendingPathComponent("Movie.mp4")
        let original = try await prepare(row.id)
        XCTAssertFalse(original.isVideoFrame)
        await expectFailure(.unsupported) {
            try await self.write(frame, to: target, format: original.preferredFormat(.matchContent))
        }
        await expectFailure(.invalidName) { try await self.write(frame, to: movie) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: movie.path))
        try await write(frame, to: target)
        XCTAssertTrue(try Data(contentsOf: target) == png)
        try await write(original, to: movie)
        XCTAssertTrue(try Data(contentsOf: movie) == Data([0, 0, 0, 8, 102, 116, 121, 112]))
        let unchanged = try await query.deliveryRow(for: row.id)
        XCTAssertTrue(unchanged == row)
    }

    func testFrameRejectsWrongTypeTruncatedTrailingAndOversizedImages() async throws {
        let row = try await videoRow()
        let png = try imageBytes()
        let jpeg = try imageBytes(uti: "public.jpeg")
        await expectFailure(.unsupported) { _ = try await self.frameSource(row, png: jpeg) }
        XCTAssertTrue(HistoryExportContent.fitsFrame(width: 4000, height: 2500))
        XCTAssertFalse(HistoryExportContent.fitsFrame(width: 4000, height: 2501))
        XCTAssertFalse(HistoryExportContent.fitsFrame(width: 1, height: 4097))
        for invalid in [Data(png.dropLast()), png + Data([1]), png + png, try imageBytes(width: 4097)] {
            await expectFailure(.unsupported) { _ = try await self.frameSource(row, png: invalid) }
        }
        var oversized = Data(count: AppSettings.maximumImageBytes + 1)
        oversized.replaceSubrange(0..<8, with: png.prefix(8))
        await expectFailure(.unavailable) { _ = try await self.frameSource(row, png: oversized) }
    }

    func testFrameRequiresExactUnprotectedVideoAndAuthenticatedMediaType() async throws {
        let row = try await videoRow()
        let png = try imageBytes()
        let revision = try XCTUnwrap(row.revision)
        for content in [HistoryExportContent.videoFrame(id: UUID(), revision: revision, png: png),
                        .videoFrame(id: row.id, revision: UUID(), png: png)] {
            await expectFailure(.unavailable) {
                _ = try await HistoryExportSource.prepare(row: row, query: self.query,
                                                          access: self.access(), content: content)
            }
        }
        let hidden = try await videoRow(redacted: true)
        await expectFailure(.unavailable) { _ = try await self.frameSource(hidden, png: png) }
        for type in [PrimaryType.text, .video] {
            let id = try await insertTextItem("Synthetic text", primaryType: type)
            let result = try await query.deliveryRow(for: id)
            let text = try XCTUnwrap(result)
            await expectFailure(.unavailable) { _ = try await self.frameSource(text, png: png) }
        }
    }

    func testFrameCancellationAndProtectionChangesPreserveExistingOutput() async throws {
        let row = try await videoRow()
        let png = try imageBytes()
        let destination = try makeSyntheticDirectory().appendingPathComponent("Image.png")
        let before = Data([8, 6])
        try before.write(to: destination)
        let selected = OSAllocatedUnfairLock(initialState: true)
        let ticket = OSAllocatedUnfairLock(initialState: true)
        let policy = access(ticket: { ticket.withLock { $0 } }, commit: { _ in
            ticket.withLock { $0 = false }
            return true
        })
        let frame = try await frameSource(row, png: png, using: policy)
        await expectFailure(.cancelled) { try await self.write(frame, to: destination, collision: .replace) }
        XCTAssertTrue(try Data(contentsOf: destination) == before)
        let visible = try await frameSource(row, png: png, using: access(selected: { _, _ in selected.withLock { $0 } }))
        selected.withLock { $0 = false }
        await expectFailure(.cancelled) { try await self.write(visible, to: destination, collision: .replace) }
        let fresh = try await frameSource(row, png: png)
        let changed = try await store.reclassifyAsCredential(id: row.id)
        XCTAssertTrue(changed)
        await expectFailure(.unavailable) { try await self.write(fresh, to: destination, collision: .replace) }
        XCTAssertTrue(try Data(contentsOf: destination) == before)
    }

    func testFrameKeepsReferencedMoviesIntactAndRechecksSourceAtCommit() async throws {
        let png = try imageBytes()
        for proxy in [false, true] {
            let folder = try makeSyntheticDirectory()
            let movie = folder.appendingPathComponent("Source.mp4")
            let alias = folder.appendingPathComponent("Alias.png")
            let output = folder.appendingPathComponent("Frame.png")
            let bytes = Data([0, 1, 2, 3])
            try bytes.write(to: movie)
            let id = try await fileItem(movie, proxy: proxy)
            let result = try await query.deliveryRow(for: id)
            let row = try XCTUnwrap(result)
            let frame = try await frameSource(row, png: png)
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: movie)
            await expectFailure(.sourceDestination) { try await self.write(frame, to: alias, collision: .replace) }
            try await write(frame, to: output)
            XCTAssertTrue(try Data(contentsOf: output) == png)
            XCTAssertTrue(try Data(contentsOf: movie) == bytes)

            let prior = Data([9])
            try prior.write(to: output)
            let changed = try await frameSource(row, png: png, using: access(commit: { _ in
                do { try bytes.write(to: movie, options: .atomic) }
                catch { XCTFail("Could not simulate replacement of the original") }
                return true
            }))
            await expectFailure(.originalUnavailable) {
                try await self.write(changed, to: output, collision: .replace)
            }
            XCTAssertTrue(try Data(contentsOf: output) == prior)
        }
    }

    func testPinnedPastDeadlineExportsExactTextWithoutMutatingHistory() async throws {
        let value = "Synthetic\n  text ⌘\r\n"
        let id = try await insertTextItem(value, capturedAt: Date(timeIntervalSince1970: 100),
                                          expiresAt: Date(timeIntervalSince1970: 200), pinned: true)
        let before = try await query.deliveryRow(for: id)
        let revision = try XCTUnwrap(before?.revision)
        let source = try await prepare(id, using: access(selected: { $0 == id && $1 == revision }))
        let format = source.preferredFormat(.markdown)
        XCTAssertEqual(format.kind, .markdown)
        XCTAssertEqual(source.preferredFormat(.plainText).kind, .plainText)
        let url = try makeSyntheticDirectory().appendingPathComponent("Note.md")
        try await write(source, to: url, format: format)
        XCTAssertTrue(try Data(contentsOf: url) == Data(value.utf8))
        let after = try await query.deliveryRow(for: id)
        XCTAssertTrue(before == after)
    }

    func testStaleSelectionAndChangedRevisionCannotWrite() async throws {
        let id = try await insertTextItem("Synthetic text")
        let destination = try makeSyntheticDirectory().appendingPathComponent("Item.txt")
        await expectFailure(.cancelled) {
            _ = try await self.prepare(id, using: self.access(selected: { _, _ in false }))
        }
        let source = try await prepare(id)
        let changed = try await store.reclassifyAsCredential(id: id)
        XCTAssertTrue(changed)
        await expectFailure(.unavailable) { try await self.write(source, to: destination) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }

    func testExpiredUnpinnedSelectionIsRefusedEvenWithACurrentTicket() async throws {
        let start = Date(timeIntervalSince1970: 100)
        let id = try await insertTextItem("Synthetic text", capturedAt: start, expiresAt: start.addingTimeInterval(10))
        let before = try await query.deliveryRow(for: id, now: start)
        let snapshot = try XCTUnwrap(before)
        await expectFailure(.unavailable) {
            _ = try await HistoryExportSource.prepare(row: snapshot, query: self.query, access: self.access())
        }
    }

    func testPersonalNameAndCommitVetoNeverExposeTheContentsOrLeaveAFile() async throws {
        let id = try await insertTextItem("Synthetic person", primaryType: .personalInfo)
        let target = try makeSyntheticDirectory().appendingPathComponent("Copy.txt")
        let source = try await prepare(id, using: access(commit: { _ in false }))
        XCTAssertTrue(source.suggestedBase == "Personal item")
        await expectFailure(.cancelled) { try await self.write(source, to: target) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
    }

    func testProtectedExportRequiresLiveRevealAndNewConfirmationEveryTime() async throws {
        let text = "Private synthetic fixture"
        let id = try await insertTextItem(text, primaryType: .credential)
        let directory = try makeSyntheticDirectory()
        let destination = directory.appendingPathComponent("Copy.txt")
        let second = directory.appendingPathComponent("Second.txt")
        await expectFailure(.cancelled) {
            _ = try await self.prepare(id, using: self.access(reveal: { _, _ in false }))
        }
        let visible = OSAllocatedUnfairLock(initialState: true)
        let policy = access(reveal: { key, _ in key == id }, revealed: { key, _ in
            key == id && visible.withLock { $0 }
        })
        let source = try await prepare(id, using: policy)
        XCTAssertTrue(source.suggestedBase == "Protected item")
        try await write(source, to: destination, confirm: { true })
        XCTAssertTrue(try Data(contentsOf: destination) == Data(text.utf8))
        await expectFailure(.cancelled) {
            try await self.write(source, to: second, confirm: { false })
        }
        await expectFailure(.cancelled) {
            try await self.write(source, to: second, confirm: {
                visible.withLock { $0 = false }
                return true
            })
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: second.path))
    }

    func testProtectedOriginalUsesANeutralNameAndCannotExportOnRevealLoss() async throws {
        let directory = try makeSyntheticDirectory()
        let url = directory.appendingPathComponent("Synthetic private filename.zip")
        let bytes = Data([1, 2, 3])
        try bytes.write(to: url)
        let id = try await fileItem(url, proxy: false)
        let secured = try await store.reclassifyAsCredential(id: id)
        XCTAssertTrue(secured)
        let visible = OSAllocatedUnfairLock(initialState: true)
        let source = try await prepare(id, using: access(reveal: { key, _ in key == id },
                                                        revealed: { _, _ in visible.withLock { $0 } }))
        let name = try source.preferredFormat(.matchContent).filename(base: source.suggestedBase)
        XCTAssertTrue(name == "Protected item.zip")
        let destination = directory.appendingPathComponent(name)
        visible.withLock { $0 = false }
        await expectFailure(.cancelled) { try await self.write(source, to: destination) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
        XCTAssertTrue(try Data(contentsOf: url) == bytes)
    }

    func testMixedRecordOutputsOnlyTheChosenRepresentationWithoutOCR() async throws {
        let image = Data([0x89, 0x50, 0x4e, 0x47])
        let caption = Data("Synthetic caption".utf8)
        let item = ClipItem(contentRefs: [
            ContentRef(uti: PasteboardUTI.png, storage: .inline(image), byteSize: image.count),
            ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(caption), byteSize: caption.count)
        ], primaryType: .image, byteSize: image.count + caption.count, contentHash: Self.randomHash(),
           encryption: EncryptionMetadata(keyID: crypto.keyID))
        try await store.insert(item)
        let attached = try await store.attachOCRText(itemID: item.id, text: "Derivative")
        XCTAssertTrue(attached)
        let source = try await prepare(item.id)
        XCTAssertEqual(source.preferredFormat(.plainText).kind, .original)
        XCTAssertEqual(source.formats.map(\.kind), [.original, .jpeg, .caption])
        let directory = try makeSyntheticDirectory()
        let png = directory.appendingPathComponent("Image.png")
        let txt = directory.appendingPathComponent("Caption.txt")
        try await write(source, to: png)
        try await write(source, to: txt, format: XCTUnwrap(source.formats.first { $0.kind == .caption }))
        XCTAssertTrue(try Data(contentsOf: png) == image)
        XCTAssertTrue(try Data(contentsOf: txt) == caption)
    }

    func testProxyAndOriginalAreIndependentCopiesAndRefuseAlternatePathsToSelf() async throws {
        for proxy in [true, false] {
            let directory = try makeSyntheticDirectory()
            let folder = directory.appendingPathComponent("Files", isDirectory: true)
            let alias = directory.appendingPathComponent("Alias", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: folder)
            let url = folder.appendingPathComponent("Item.zip")
            let destination = directory.appendingPathComponent("Saved.zip")
            let data = Data(repeating: 0x51, count: 1_048_593)
            try data.write(to: url)
            let id = try await fileItem(url, proxy: proxy)
            let source = try await prepare(id)
            let original = try FileResolver().capture(url)
            for path in [url, alias.appendingPathComponent("Item.zip")] {
                await expectFailure(.sourceDestination) {
                    try await self.write(source, to: path, collision: .replace)
                }
            }
            try await write(source, to: destination)
            XCTAssertTrue(try Data(contentsOf: destination) == data)
            try Data([0]).write(to: destination)
            XCTAssertTrue(try Data(contentsOf: url) == data)
            XCTAssertEqual(FileResolver().availability(of: original), .available)
        }
    }

    func testChangedOriginalAndRevokedTicketDuringCopyPreserveTheDestination() async throws {
        for revoke in [true, false] {
            let directory = try makeSyntheticDirectory()
            let original = directory.appendingPathComponent("Original.zip")
            let destination = directory.appendingPathComponent("Prior.zip")
            let prior = Data([8, 9])
            try Data(repeating: 0x05, count: 2_000_000).write(to: original)
            try prior.write(to: destination)
            let ticket = OSAllocatedUnfairLock(initialState: true)
            let id = try await fileItem(original, proxy: true)
            let source = try await prepare(id, using: access(ticket: { ticket.withLock { $0 } }))
            await expectFailure(revoke ? .cancelled : .originalUnavailable) {
                try await self.write(source, to: destination, collision: .replace, progress: { fraction in
                    guard fraction < 1 else { return }
                    if revoke {
                        ticket.withLock { $0 = false }
                    } else {
                        do { try Data([6]).write(to: original, options: .atomic) }
                        catch { XCTFail("Could not replace the synthetic original") }
                    }
                })
            }
            XCTAssertTrue(try Data(contentsOf: destination) == prior)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).count, 2)
        }
    }

    func testDestinationCollisionRequiresAnExplicitChoiceAndAnUnchangedTarget() async throws {
        let id = try await insertTextItem("Synthetic")
        let source = try await prepare(id)
        let target = try makeSyntheticDirectory().appendingPathComponent("Copy.txt")
        let prior = Data([8])
        try prior.write(to: target)
        await expectFailure(.cancelled) { try await self.write(source, to: target) }
        await expectFailure(.collision) { try await self.write(source, to: target, collision: .keepBoth) }
        XCTAssertTrue(try Data(contentsOf: target) == prior)
        let replacement = Data([9])
        let changed = try await prepare(id, using: access(commit: { url in
            do { try replacement.write(to: url, options: .atomic) }
            catch { XCTFail("Could not change the synthetic destination") }
            return true
        }))
        await expectFailure(.destinationChanged) { try await self.write(changed, to: target, collision: .replace) }
        XCTAssertTrue(try Data(contentsOf: target) == replacement)
        try await write(source, to: target, collision: .replace)
        XCTAssertTrue(try Data(contentsOf: target) == Data("Synthetic".utf8))
    }
}
