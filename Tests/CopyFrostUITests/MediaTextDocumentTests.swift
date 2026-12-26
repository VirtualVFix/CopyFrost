// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import XCTest
import os
@testable import CopyFrostUI

final class MediaTextDocumentTests: XCTestCase {
    func testOrdinaryOriginalReplacementFailsPreviewAndEditingBeforeContentAccess() async throws {
        let url = try mediaFixture(Data("initial".utf8), ext: "txt")
        let reference = try FileResolver().capture(url)
        let media = HistoryMedia.original(reference)
        let document = try await MediaTextDocument.open(media)
        let preview = try await MediaPreviewSupport.prepare(media, type: .file, pixels: 48)
        defer { preview.close() }
        XCTAssertTrue(preview.text == document.text)
        let replacement = Data("changed".utf8)
        try replacement.write(to: url, options: .atomic)
        XCTAssertThrowsError(try preview.source.verify())
        do {
            _ = try await MediaPreviewSupport.thumbnail(for: media, type: .file)
            XCTFail("Thumbnail followed a replacement")
        } catch { XCTAssertEqual(error as? MediaPreviewError, .unavailable) }
        do {
            _ = try await MediaTextDocument.open(media)
            XCTFail("Editor opened a replacement")
        } catch { XCTAssertEqual(error as? MediaPreviewError, .unavailable) }
        do {
            _ = try await document.save("edited", selectedURL: url, ifCurrent: { true })
            XCTFail("Save overwrote a replacement")
        } catch { XCTAssertEqual(error as? MediaPreviewError, .conflict) }
        XCTAssertTrue(try Data(contentsOf: url) == replacement)
    }

    func testSupportedEncodingsPreserveBOMAndLineEndings() throws {
        let encodings: [(String.Encoding, Data)] = [
            (.utf8, Data()), (.utf8, Data([0xef, 0xbb, 0xbf])),
            (.utf16LittleEndian, Data([0xff, 0xfe])), (.utf16BigEndian, Data([0xfe, 0xff]))
        ]
        for (encoding, bom) in encodings {
            for separator in ["\r", "\n", "\r\n"] {
                let input = "alpha\(separator)β\(separator)"
                let raw = bom + (try XCTUnwrap(input.data(using: encoding)))
                let document = try MediaTextEncoding(raw)
                XCTAssertTrue(document.text == "alpha\nβ\n")
                XCTAssertTrue(try document.encode(document.text) == raw)
                let expected = bom + (try XCTUnwrap("β\(separator)é".data(using: encoding)))
                XCTAssertTrue(try document.encode("β\né") == expected)
            }
        }
    }

    func testBinaryMixedOrOversizedTextIsRejected() throws {
        for data in [Data([0xff, 0xfa]), Data([65, 0, 0, 0]), Data("a\r\nb\nc".utf8),
                     Data(count: MediaSource.maxText + 1)] {
            XCTAssertThrowsError(try MediaTextEncoding(data))
        }
        let plain = try MediaTextEncoding(Data())
        XCTAssertThrowsError(try plain.encode(String(repeating: "x", count: MediaSource.maxText + 1)))
        XCTAssertThrowsError(try plain.encode("a\0b"))
    }

    func testExplicitSelectionPreservesEncodingAndReturnsVerifiedNewRevision() async throws {
        let bom = Data([0xff, 0xfe])
        let original = bom + (try XCTUnwrap("# Draft\r\n".data(using: .utf16LittleEndian)))
        let url = try mediaFixture(original, ext: "md")
        let ref = try FileResolver().capture(url)
        let document = try await MediaTextDocument.open(.proxy(ref))
        XCTAssertTrue(document.isMarkdown)
        XCTAssertTrue(document.fileName == url.lastPathComponent)
        let saved = try await document.save("# New\n", selectedURL: url, ifCurrent: { true })
        let expected = bom + (try XCTUnwrap("# New\r\n".data(using: .utf16LittleEndian)))
        XCTAssertTrue(try Data(contentsOf: url) == expected)
        XCTAssertEqual(FileResolver().availability(of: saved), .available)
        XCTAssertEqual(FileResolver().availability(of: ref), .unavailable)
        let reopened = try await MediaTextDocument.open(.proxy(saved))
        XCTAssertTrue(reopened.text == "# New\n")
    }

    func testDifferentFileSameNameAndCancelledSessionDoNotWrite() async throws {
        let initial = Data("initial".utf8)
        let first = try mediaFixture(initial, ext: "txt")
        let second = try mediaFixture(initial, ext: "txt")
        let document = try await MediaTextDocument.open(.original(FileResolver().capture(first)))
        for (target, allowed) in [(first, false), (second, true)] {
            do {
                _ = try await document.save("edited", selectedURL: target, ifCurrent: { allowed })
                XCTFail("An unauthorized write completed")
            } catch {
                XCTAssertEqual(error as? MediaPreviewError, .conflict)
            }
        }
        XCTAssertTrue(try Data(contentsOf: first) == initial)
        XCTAssertTrue(try Data(contentsOf: second) == initial)
    }

    func testChangedRevisionOrReplacementFailsWithoutOverwriting() async throws {
        for replace in [true, false] {
            let url = try mediaFixture(Data("initial".utf8), ext: "markdown")
            let document = try await MediaTextDocument.open(.original(FileResolver().capture(url)))
            let external = Data("external changes".utf8)
            try external.write(to: url, options: replace ? .atomic : [])
            do {
                _ = try await document.save("mine", selectedURL: url, ifCurrent: { true })
                XCTFail("A conflicting save completed")
            } catch {
                XCTAssertEqual(error as? MediaPreviewError, .conflict)
            }
            XCTAssertTrue(try Data(contentsOf: url) == external)
        }
    }

    func testRevocationAtFinalCheckLeavesOriginalUnchanged() async throws {
        let initial = Data("before".utf8)
        let url = try mediaFixture(initial, ext: "txt")
        let document = try await MediaTextDocument.open(.original(FileResolver().capture(url)))
        let checks = OSAllocatedUnfairLock(initialState: 0)
        do {
            _ = try await document.save("after", selectedURL: url) {
                checks.withLock { count in
                    count += 1
                    return count < 3
                }
            }
            XCTFail("A revoked edit completed")
        } catch { XCTAssertEqual(error as? MediaPreviewError, .conflict) }
        XCTAssertEqual(checks.withLock { $0 }, 3)
        XCTAssertTrue(try Data(contentsOf: url) == initial)
    }

    func testUnsupportedExtensionCannotEnterEditor() async throws {
        let url = try mediaFixture(Data([1, 2]), ext: "png")
        do {
            _ = try await MediaTextDocument.open(.original(FileResolver().capture(url)))
            XCTFail("Unexpected editor admission")
        } catch {
            XCTAssertEqual(error as? MediaPreviewError, .unsupported)
        }
    }
}

extension XCTestCase {
    func mediaFixture(_ data: Data, ext: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("fixture." + ext)
        try data.write(to: file)
        return file
    }
}
