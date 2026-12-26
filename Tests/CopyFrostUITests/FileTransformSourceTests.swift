// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import CopyFrostCore
import CryptoKit
import XCTest
@testable import CopyFrostUI

@MainActor
final class FileTransformSourceTests: XCTestCase {
    private func row(id: UUID = UUID(), revision: UUID? = UUID(), proxy: FileAvailability? = nil,
                     protected: Bool = false, expiry: Date? = nil) -> HistoryRow {
        HistoryRow(id: id, primaryType: .file, sourceBundleID: nil, sourceAppName: nil, capturedAt: .distantPast,
                   expiresAt: expiry, pinned: false, redacted: protected, byteSize: 0, preview: "", labels: [],
                   revision: revision, fileAvailability: proxy, hasFileURL: proxy == nil)
    }

    private func request(_ ref: FileReference, concealed: Bool = false, text: String? = nil) -> PasteRequest {
        PasteRequest(formats: [], plainText: text, concealed: concealed, sourceBundleID: "test.synthetic",
                     fileReference: ref)
    }

    func testOriginalAndProxyUseCompleteDecodedTextAndPreserveTheOriginalBytes() async throws {
        let text = "  Example  \r\nLast line  "
        let data = Data([0xff, 0xfe]) + (try XCTUnwrap(text.data(using: .utf16LittleEndian)))
        let url = try mediaFixture(data, ext: "md")
        let ref = try FileResolver().capture(url)
        for proxy in [false, true] {
            let item = row(proxy: proxy ? .available : nil)
            let media = proxy ? HistoryMedia.proxy(ref) : .original(ref)
            let source = try await FileTransformSource.open(media, row: item)
            defer { source.close() }
            XCTAssertTrue(source.matches(media, row: item))
            let input = try XCTUnwrap(source.transformInput(for: request(ref), row: item))
            XCTAssertTrue(input.plainText?.utf8.elementsEqual(text.utf8) == true)
            XCTAssertTrue(input.formats.isEmpty && input.fileReference == nil)
            let result = try await TransformEngine().preparePaste(input, transform: .builtin(.trimWhitespace))
            XCTAssertTrue(result.plainText == "Example\nLast line")
            XCTAssertEqual(result.formats.map(\.uti), [PasteboardUTI.utf8PlainText])
            XCTAssertEqual(result.sourceBundleID, "test.synthetic")
            XCTAssertNil(result.fileReference)
            XCTAssertTrue(try Data(contentsOf: url) == data)
        }
    }

    func testOriginMustMatchIdentityRevisionStorageKindAndCurrentAvailability() async throws {
        let bytes = Data("Synthetic text".utf8)
        let first = try FileResolver().capture(mediaFixture(bytes, ext: "txt"))
        let second = try FileResolver().capture(mediaFixture(bytes, ext: "txt"))
        let item = row()
        let source = try await FileTransformSource.open(.original(first), row: item)
        defer { source.close() }
        XCTAssertTrue(source.matches(.original(first), row: item))
        XCTAssertFalse(source.matches(.proxy(first), row: item))
        XCTAssertFalse(source.matches(.original(second), row: item))
        XCTAssertNil(source.transformInput(for: request(first, concealed: true), row: item))
        XCTAssertNil(source.transformInput(for: request(first, text: "file:///synthetic"), row: item))
        for other in [row(revision: item.revision), row(id: item.id), row(id: item.id, revision: nil),
                      row(id: item.id, revision: item.revision, protected: true),
                      row(id: item.id, revision: item.revision, expiry: .distantPast),
                      row(id: item.id, revision: item.revision, proxy: .deleted)] {
            XCTAssertFalse(source.matches(.original(first), row: other))
            XCTAssertNil(source.transformInput(for: request(first), row: other))
        }
        source.close()
        XCTAssertFalse(source.isUnchanged())
        XCTAssertNil(source.transformInput(for: request(first), row: item))
    }

    func testOversizedSensitiveAndNonDocumentInputsAreRejectedBeforeReview() async throws {
        let ordinary = try mediaFixture(Data("Example".utf8), ext: "txt")
        let media = HistoryMedia.original(try FileResolver().capture(ordinary))
        let oversized = try mediaFixture(Data(repeating: 65, count: TransformLimits.bytes + 1), ext: "md")
        let sensitive = try mediaFixture(Data("EXAMPLE_SETTING=synthetic".utf8), ext: "txt")
        let unsupported = try mediaFixture(Data("Sample".utf8), ext: "pdf")
        let cases: [(HistoryMedia, HistoryRow)] = [
            (media, row(protected: true)), (media, row(expiry: .distantPast)), (media, row(revision: nil)),
            (media, row(proxy: .available)), (.inline(uti: PasteboardUTI.utf8PlainText, data: Data([65])), row()),
            (.original(try FileResolver().capture(oversized)), row()),
            (.original(try FileResolver().capture(sensitive)), row()),
            (.original(try FileResolver().capture(unsupported)), row())
        ]
        for (candidate, item) in cases {
            do {
                let source = try await FileTransformSource.open(candidate, row: item)
                source.close()
                XCTFail("An ineligible source reached review")
            } catch {
                XCTAssertTrue(error is MediaPreviewError || error is TransformFailure)
            }
        }
    }

    func testSelectionMaskAndDismissalRevokeFileAccess() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = true
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        let item = row()
        let other = row()
        vm.rows = [item, other]
        vm.select(item.id)
        XCTAssertTrue(FileTransformSource.isSelected(item, in: vm))
        vm.select(other.id)
        XCTAssertFalse(FileTransformSource.isSelected(item, in: vm))
        vm.isMaskedForRecording = true
        XCTAssertFalse(FileTransformSource.isSelected(other, in: vm))
        vm.panelDidHide()
        XCTAssertFalse(FileTransformSource.isSelected(item, in: vm))
    }

    func testSameLengthEditWithRestoredTimestampStillRevokesReviewedText() async throws {
        let url = try mediaFixture(Data("Alpha".utf8), ext: "txt")
        let attributes: [FileAttributeKey: Any] = [.modificationDate: Date(timeIntervalSince1970: 1_700_000_000)]
        try FileManager.default.setAttributes(attributes, ofItemAtPath: url.path)
        let ref = try FileResolver().capture(url)
        let item = row()
        let source = try await FileTransformSource.open(.original(ref), row: item)
        defer { source.close() }
        XCTAssertTrue(source.isUnchanged())
        let handle = try FileHandle(forWritingTo: url)
        try handle.write(contentsOf: Data("Bravo".utf8))
        try handle.close()
        try FileManager.default.setAttributes(attributes, ofItemAtPath: url.path)
        XCTAssertEqual(FileResolver().availability(of: ref), .available)
        XCTAssertFalse(source.isUnchanged())
        XCTAssertNil(source.transformInput(for: request(ref), row: item))
    }

    func testLateSourceChangeAbortsPublicationAfterPasteboardPreparation() async throws {
        for change in [false, true] {
            let url = try mediaFixture(Data("  Before  ".utf8), ext: "txt")
            let reference = try FileResolver().capture(url)
            let item = row(proxy: .available)
            let source = try await FileTransformSource.open(.proxy(reference), row: item)
            defer { source.close() }
            let input = try XCTUnwrap(source.transformInput(for: request(reference), row: item))
            let result = try await TransformEngine().preparePaste(input, transform: .builtin(.trimWhitespace))
            let board = NSPasteboard(name: .init("copyfrost-file-transform-\(UUID().uuidString)"))
            defer { board.releaseGlobally() }
            board.clearContents()
            let initial = board.changeCount
            let coordinator = PasteCoordinator(pasteboard: board, onBeforePasteboardWrite: {
                if change {
                    do { try Data("  Change  ".utf8).write(to: url) }
                    catch { XCTFail("Synthetic change failed") }
                }
            })
            let status = await coordinator.paste(result, mode: .fullFormats, autoPasteEnabled: false,
                                                 intent: coordinator.beginIntent(), isCurrent: { source.isUnchanged() })
            if change {
                XCTAssertEqual(status, .cancelled)
                XCTAssertEqual(board.changeCount, initial)
            } else {
                XCTAssertEqual(status, .disabled)
                XCTAssertTrue(board.string(forType: .string) == "Before")
                XCTAssertNil(board.data(forType: .fileURL))
            }
        }
    }
}
#endif
