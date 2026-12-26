// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CopyFrostCore
import CryptoKit
import Foundation
import XCTest
@testable import CopyFrostUI

final class CN83MediaReviewTests: XCTestCase {
    private func row(_ type: PrimaryType = .image, id: UUID = UUID(), revision: UUID? = UUID(),
                     name: String? = nil, reference: String? = nil, original: Bool = false,
                     status: FileAvailability? = nil, expires: Date? = nil, pinned: Bool = false,
                     redacted: Bool = false, unreadable: Bool = false, legacy: Bool = false,
                     labels: Set<ClassifierLabel> = []) -> HistoryRow {
        HistoryRow(id: id, primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: Date(timeIntervalSince1970: 1), expiresAt: expires, pinned: pinned,
                   redacted: redacted, byteSize: 1, preview: "Not a file name", labels: labels,
                   unreadable: unreadable, fileName: name, revision: revision,
                   fileAvailability: status, hasFileURL: original, requiresRecopy: legacy,
                   referenceName: reference)
    }

    private func fixture(video: Bool = false) throws -> HistoryMedia {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("UITestHost/Samples/EveningSail." + (video ? "mp4" : "jpg"))
        return .inline(uti: video ? "public.mpeg-4" : "public.jpeg", data: try Data(contentsOf: url))
    }

    func testActionsFollowTypeAndNameAvailability() {
        XCTAssertEqual(Set(ActivityMediaAction.allCases.map(\.rawValue)),
                       ["dimensions", "mediaInfo", "frame", "fileName", "imageMd", "duration"])
        XCTAssertTrue(ActivityMediaAction.allCases.allSatisfy { !$0.title.isEmpty })
        XCTAssertEqual(ActivityMediaAction.available(for: row()), [.dimensions])
        XCTAssertEqual(ActivityMediaAction.available(for: row(name: "Map.jpg")), [.dimensions, .imageMd, .fileName])
        XCTAssertEqual(ActivityMediaAction.available(for: row(.video)), [.frame, .mediaInfo, .duration])
        XCTAssertEqual(ActivityMediaAction.available(for: row(.music)), [.duration, .mediaInfo])
        XCTAssertEqual(ActivityMediaAction.available(for: row(.file, reference: "Draft.pdf", original: true)), [.fileName])
        XCTAssertEqual(ActivityMediaAction.available(for: row(.music, reference: "Mix.wav", status: .available)),
                       [.duration, .mediaInfo, .fileName])
        XCTAssertTrue(ActivityMediaAction.available(for: row(.text, name: "Text.txt")).isEmpty)
    }

    func testProtectedStaleOrUnavailableItemsHaveNoEntryPoint() {
        let expired = Date(timeIntervalSince1970: 2)
        for unavailable in [row(revision: nil), row(redacted: true), row(unreadable: true), row(legacy: true),
                            row(labels: [.apiKey]), row(.credential), row(.personalInfo), row(expires: expired),
                            row(status: .deleted), row(status: .inBin), row(status: .unavailable),
                            row(original: true, status: .available)] {
            XCTAssertTrue(ActivityMediaAction.available(for: unavailable).isEmpty)
        }
        XCTAssertEqual(ActivityMediaAction.available(for: row(expires: expired, pinned: true)), [.dimensions])
    }

    func testNameActionsNeverUsePathsControlCharactersOrThePreviewAsFallback() {
        for name in ["", ".", "..", "Path/Map.jpg", "Path\\Map.jpg", "name\nother", "file:map",
                     String(repeating: "é", count: 128)] {
            XCTAssertEqual(ActivityMediaAction.available(for: row(name: name)), [.dimensions])
        }
        XCTAssertEqual(ActivityMediaAction.available(for: row(name: "Other.jpg", status: .available)), [.dimensions])
    }

    @MainActor
    func testSelectionRequiresLiveVisibleUnmaskedPreview() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = true
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        await vm.reload()
        let selected = row()
        vm.rows = [selected]
        vm.selectedID = selected.id
        let action = ActivityMediaAction.dimensions
        XCTAssertTrue(action.isSelected(selected, in: vm))
        XCTAssertFalse(ActivityMediaAction.frame.isSelected(selected, in: vm))
        XCTAssertFalse(action.isSelected(row(id: selected.id), in: vm))
        vm.searchText = "new search"
        XCTAssertFalse(action.isSelected(selected, in: vm))
        vm.searchText = ""
        vm.settings.previewPaneEnabled = false
        XCTAssertFalse(action.isSelected(selected, in: vm))
        vm.peekedID = selected.id
        XCTAssertTrue(action.isSelected(selected, in: vm))
        vm.selectedID = nil
        XCTAssertFalse(action.isSelected(selected, in: vm))
        vm.selectedID = selected.id
        vm.peekedID = selected.id
        vm.isMaskedForRecording = true
        XCTAssertFalse(action.isSelected(selected, in: vm))
        vm.setLocked(true)
        XCTAssertFalse(action.isSelected(selected, in: vm))
        vm.panelDidHide()
    }

    @MainActor
    func testRevokedPresentationCannotAttachOrApprove() async throws {
        let review = try await ActivityMediaReview.open(fixture(), row: row(), action: .dimensions)
        defer { review.close() }
        let parent = NSWindow(contentRect: .zero, styleMask: .titled, backing: .buffered, defer: false)
        let sheet = NSPanel(contentRect: .zero, styleMask: .titled, backing: .buffered, defer: false)
        let decision = await review.present(in: sheet, parent: parent, isCurrent: { false })
        XCTAssertNil(decision)
        XCTAssertNil(parent.attachedSheet)
        XCTAssertNil(sheet.contentViewController)
        XCTAssertFalse(sheet.isVisible)
    }

    func testSourceMatchesOnlyOriginalBytesTypeNameAndRevision() async throws {
        let media = try fixture()
        let id = UUID(), revision = UUID()
        let original = row(id: id, revision: revision, name: "Map.jpg")
        let review = try await ActivityMediaReview.open(media, row: original, action: .imageMd)
        defer { review.close() }
        XCTAssertTrue(review.matches(media, row: original))
        XCTAssertFalse(review.matches(media, row: row(id: id, name: "Map.jpg")))
        XCTAssertFalse(review.matches(media, row: row(id: id, revision: revision, name: "Other.jpg")))
        XCTAssertFalse(review.matches(media, row: row(id: id, revision: revision, name: "Map.jpg", pinned: true)))
        XCTAssertFalse(review.matches(media, row: row(id: id, revision: revision, name: "Map.jpg", redacted: true)))
        guard case .inline(let uti, let bytes) = media else { return XCTFail("Expected inline data") }
        XCTAssertFalse(review.matches(.inline(uti: uti, data: bytes + Data([1])), row: original))
        XCTAssertFalse(review.matches(.inline(uti: PasteboardUTI.png, data: bytes), row: original))
        review.close()
        XCTAssertFalse(review.matches(media, row: original))
        do {
            _ = try await review.derive(at: 0)
            XCTFail("Closed review derived a result")
        } catch { XCTAssertEqual(error as? MediaPreviewError, .unavailable) }
    }

    func testInlineDataCannotStandInForAnOriginalOrAProxy() async throws {
        let media = try fixture()
        for candidate in [row(original: true), row(status: .available), row(.video)] {
            do {
                let action: ActivityMediaAction = candidate.primaryType == .video ? .frame : .dimensions
                let review = try await ActivityMediaReview.open(media, row: candidate, action: action)
                review.close()
                XCTFail("Mismatched media reached review")
            } catch { XCTAssertTrue(error is MediaPreviewError) }
        }
    }

    func testOnlyReviewedPlainTextIsPreparedForCopy() async throws {
        let media = try fixture()
        let image = row(name: "Map 1.jpg")
        let metadata = try await MediaPreviewSupport.metadata(for: media, type: .image)
        let size = "\(try XCTUnwrap(metadata.width)) × \(try XCTUnwrap(metadata.height))"
        let examples: [(ActivityMediaAction, String)] = [
            (.dimensions, size), (.fileName, "Map 1.jpg"), (.imageMd, "![Map 1](Map%201.jpg)")
        ]
        for (action, expected) in examples {
            let review = try await ActivityMediaReview.open(media, row: image, action: action)
            defer { review.close() }
            guard case .copy(let request) = try await review.derive(at: 0) else {
                return XCTFail("Text action returned an image")
            }
            XCTAssertEqual(request.plainText, expected)
            XCTAssertEqual(request.formats.map(\.uti), [PasteboardUTI.utf8PlainText])
            XCTAssertTrue(request.formats.first?.data == Data(expected.utf8))
            XCTAssertNil(request.fileReference)
            XCTAssertNil(request.sourceBundleID)
            XCTAssertFalse(request.concealed)
        }
    }

    func testSensitiveAndUncertainTextCannotReachReviewOrCopy() async throws {
        let marker = String(repeating: "a", count: 32)
        XCTAssertThrowsError(try ActivityMediaReview.plainText(marker))
        XCTAssertThrowsError(try ActivityMediaReview.plainText("https://example.invalid/path?query=value"))
        XCTAssertThrowsError(try ActivityMediaReview.plainText(""))
        let media = try fixture()
        let review = try await ActivityMediaReview.open(media, row: row(name: marker + ".jpg"), action: .imageMd)
        defer { review.close() }
        do {
            _ = try await review.derive(at: 0)
            XCTFail("Wrapping a protected stem must not make it eligible")
        } catch { XCTAssertEqual(error as? MediaPreviewError, .unsupported) }
    }

    func testMovieTimeAndSummaryProduceTextWhileChosenFrameProducesOnlyPNG() async throws {
        let movie = try fixture(video: true)
        let selected = row(.video)
        for action in [ActivityMediaAction.mediaInfo, .duration] {
            let review = try await ActivityMediaReview.open(movie, row: selected, action: action)
            defer { review.close() }
            guard case .copy(let request) = try await review.derive(at: 0) else {
                return XCTFail("Metadata action returned a binary result")
            }
            let text = try XCTUnwrap(request.plainText)
            XCTAssertTrue(text.contains(action == .mediaInfo ? " × " : ":"))
        }
        let review = try await ActivityMediaReview.open(movie, row: selected, action: .frame)
        defer { review.close() }
        let duration = try await review.mediaDuration()
        guard case .frame(let bytes) = try await review.derive(at: duration / 2) else {
            return XCTFail("A frame must never become a clipboard request")
        }
        XCTAssertTrue(bytes.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]))
        do {
            _ = try await review.derive(at: duration)
            XCTFail("Frame at the end of the asset was accepted")
        } catch { XCTAssertEqual(error as? MediaPreviewError, .unsupported) }
    }
}
