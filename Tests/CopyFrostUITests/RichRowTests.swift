// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

/// A Rich History row adds the type and size of an open record, and a larger picture.
@MainActor
final class RichRowTests: XCTestCase {
    func testAnOpenRichRowNamesItsTypeAndSize() {
        let cases: [(PrimaryType, String?, Int, String)] = [
            (.image, "Synthetic.png", 834_000, "Image · 834 KB"),
            (.link, nil, 58, "Web link · 58 B"),
            (.text, nil, 142, "Text snippet · 142 B"),
            (.code, nil, 117, "Source code · 117 B"),
            (.data, nil, 82, "Data · 82 B"),
            (.file, "Synthetic.pdf", 264_000, "PDF document · 264 KB"),
            (.video, "Synthetic.mp4", 323_000, "Video · 323 KB"),
            (.music, "Synthetic.wav", 0, "Audio"),
        ]
        for (type, name, bytes, line) in cases {
            let view = row(type, name: name, bytes: bytes)
            XCTAssertEqual(view.detailLine, line)
            XCTAssertTrue(view.spokenLabel.hasSuffix(", " + line), view.spokenLabel)
        }
        XCTAssertEqual(row(.image).thumbnailSize, CGSize(width: 50, height: 44))
    }

    func testAMissingOriginalIsNamedByTypeAlone() {
        XCTAssertEqual(row(.image, availability: .deleted).detailLine, "Image")
    }

    func testOtherDensitiesAndTheMenuShowNoThirdLine() {
        var views = [row(.image, density: .compact), row(.image, density: .comfortable)]
        for view in views {
            XCTAssertEqual(view.thumbnailSize.width, view.thumbnailSize.height * 1.16, accuracy: 0.01)
            XCTAssertLessThanOrEqual(view.thumbnailSize.height, 28)
        }
        for density in RowDensity.allCases {
            var menu = row(.image, density: density)
            menu.isMenu = true
            XCTAssertEqual(menu.thumbnailSize, CGSize(width: 32, height: 27))
            views.append(menu)
        }
        for view in views {
            XCTAssertNil(view.detailLine)
            XCTAssertEqual(view.spokenLabel, clipAccessibilityLabel(view.row, masked: false, number: nil))
        }
    }

    func testANoteOrAPageStartsItsTextWhereATileRowDoes() {
        for density in [RowDensity.compact, .comfortable] {
            for type in [PrimaryType.music, .file] {
                var view = row(type, density: density)
                XCTAssertEqual(view.thumbnailSlot, view.thumbnailSize.height)
                view.isMenu = true
                XCTAssertEqual(view.thumbnailSlot, 22, "The menu's type tiles are 22 wide")
                if type == .music { XCTAssertEqual(view.thumbnailSize, CGSize(width: 22, height: 22)) }
            }
            let picture = row(.image, density: density)
            XCTAssertEqual(picture.thumbnailSlot, picture.thumbnailSize.width)
        }
        XCTAssertEqual(row(.music).thumbnailSlot, 50)
    }

    func testAComfortableRowIsAsTallAsInTheStudio() {
        func height(_ preview: String) -> CGFloat {
            let row = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: "Notes",
                                 capturedAt: Date(timeIntervalSinceNow: -60), expiresAt: nil, pinned: false,
                                 redacted: false, byteSize: 42, preview: preview, labels: [], revision: UUID())
            let view = HistoryRowView(row: row, isSelected: false, isMasked: false).frame(width: 324)
            let laidOut = LaidOutView(view)
            defer { laidOut.close() }
            return laidOut.host.fittingSize.height
        }
        XCTAssertEqual(height("Synthetic"), 58, accuracy: 0.5)
        XCTAssertEqual(height(String(repeating: "Synthetic words that wrap. ", count: 6)), 74, accuracy: 1)
    }

    func testACoveredRowHasNoThirdLineAndNoPicture() {
        var recording = row(.image)
        recording.recordingMaskEnabled = true
        var masked = row(.image, masked: true)
        masked.recordingMaskEnabled = true
        let covered = [masked, row(.image, protected: true), row(.image, unreadable: true), row(.image, recopy: true)]
        for view in covered + [recording] {
            XCTAssertNil(view.detailLine)
            XCTAssertEqual(view.spokenLabel, clipAccessibilityLabel(view.row, masked: view.isMasked, number: nil))
            XCTAssertFalse(view.spokenLabel.contains("KB"), view.spokenLabel)
        }
        for view in covered {
            XCTAssertNotEqual(view.typeTile, .thumbnail)
        }
    }

    private func row(_ type: PrimaryType, name: String? = nil, bytes: Int = 834_000,
                     density: RowDensity = .rich, masked: Bool = false, protected: Bool = false,
                     unreadable: Bool = false, recopy: Bool = false,
                     availability: FileAvailability? = nil) -> HistoryRowView {
        let row = HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: "Synthetic source",
                             capturedAt: Date(timeIntervalSinceNow: -60), expiresAt: nil, pinned: false,
                             redacted: protected, byteSize: bytes, preview: "Synthetic", labels: [],
                             unreadable: unreadable, fileName: name, revision: UUID(),
                             fileAvailability: availability, requiresRecopy: recopy)
        var view = HistoryRowView(row: row, isSelected: false, isMasked: masked)
        view.density = density
        return view
    }
}
#endif
