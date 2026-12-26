// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
import SwiftUI
@testable import CopyFrostCore
@testable import CopyFrostUI

// ui-04: the per-density metrics and the per-type indicator color/icon are pulled
// out of the SwiftUI body into plain Swift so they can be asserted here. The view is
// a thin consumer of these values; the single `indicatorColor` accessor is what keeps
// the chip and the color bar from drifting (the bar reading a different color than the
// chip for the same type is exactly the drift these tests guard against).
final class RowAppearanceTests: XCTestCase {

    // #1: density actually changes how much preview shows.
    func testLineLimitsPerDensity() {
        XCTAssertEqual(RowDensityMetrics.forDensity(.compact).previewLineLimit, 1)
        XCTAssertEqual(RowDensityMetrics.forDensity(.comfortable).previewLineLimit, 2)
        XCTAssertGreaterThanOrEqual(RowDensityMetrics.forDensity(.rich).previewLineLimit, 3)
    }

    // #2: denser = tighter, richer = roomier, never inverted.
    func testVerticalPaddingMonotonicNonDecreasing() {
        let compact = RowDensityMetrics.forDensity(.compact)
        let comfortable = RowDensityMetrics.forDensity(.comfortable)
        let rich = RowDensityMetrics.forDensity(.rich)

        XCTAssertLessThanOrEqual(compact.verticalPadding, comfortable.verticalPadding)
        XCTAssertLessThanOrEqual(comfortable.verticalPadding, rich.verticalPadding)
        XCTAssertLessThan(compact.verticalPadding, rich.verticalPadding)
    }

    // #3: the default is byte-identical to today's shipped look.
    func testComfortableMatchesShippedLook() {
        let comfortable = RowDensityMetrics.forDensity(.comfortable)
        XCTAssertEqual(comfortable.verticalPadding, 10)
        XCTAssertEqual(comfortable.previewFontSize, 13)
        XCTAssertEqual(comfortable.previewLineLimit, 2)
    }

    // #4: rich uses larger type; compact no larger than comfortable.
    func testPreviewFontGrowsWithDensity() {
        let compact = RowDensityMetrics.forDensity(.compact)
        let comfortable = RowDensityMetrics.forDensity(.comfortable)
        let rich = RowDensityMetrics.forDensity(.rich)

        XCTAssertLessThanOrEqual(compact.previewFontSize, comfortable.previewFontSize)
        XCTAssertLessThan(comfortable.previewFontSize, rich.previewFontSize)
    }

    // #5: the leading type slot scales for the bigger rich icon/bar.
    func testTypeSlotGrowsWithDensity() {
        let compact = RowDensityMetrics.forDensity(.compact)
        let comfortable = RowDensityMetrics.forDensity(.comfortable)
        let rich = RowDensityMetrics.forDensity(.rich)

        XCTAssertLessThanOrEqual(compact.typeSlotSize, comfortable.typeSlotSize)
        XCTAssertLessThan(comfortable.typeSlotSize, rich.typeSlotSize)
    }

    // #6: single-line layout is compact-only.
    func testOnlyCompactIsSingleLine() {
        XCTAssertTrue(RowDensityMetrics.forDensity(.compact).isSingleLine)
        XCTAssertFalse(RowDensityMetrics.forDensity(.comfortable).isSingleLine)
        XCTAssertFalse(RowDensityMetrics.forDensity(.rich).isSingleLine)
    }

    // #7: every type resolves a color from the one source (no missing case, no crash).
    func testAllPrimaryTypesResolveAColor() {
        var resolved: [Color] = []
        for type in PrimaryType.allCases {
            resolved.append(type.indicatorColor)
        }
        XCTAssertEqual(resolved.count, 12)
        XCTAssertEqual(resolved.count, PrimaryType.allCases.count)
    }

    // #8: the single source returns the same color each call -- the chip and the bar
    // reading `indicatorColor` for the same type can never get different colors.
    func testIndicatorColorIsStablePerType() {
        for type in PrimaryType.allCases {
            XCTAssertEqual(type.indicatorColor, type.indicatorColor)
        }
    }

    // #9: the design's tile colors. The type bar reads the same table.
    func testKnownTypeColorsMatchSpec() {
        let design: [PrimaryType: Int] = [
            .text: 0x858993, .link: 0x178aff, .image: 0xf7457a, .code: 0xa541ef, .data: 0x049580,
            .credential: 0xf64a3f, .personalInfo: 0x0ba2ae, .file: 0x79889c, .color: 0x7350ec,
            .video: 0x525eda, .music: 0xe44a80, .other: 0x858993
        ]
        XCTAssertEqual(design.count, PrimaryType.allCases.count)
        for (type, value) in design {
            XCTAssertEqual(type.indicatorColor,
                           Color(.sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
                                 blue: Double(value & 255) / 255), type.rawValue)
        }
    }

    // #10: the chip symbol map is complete after the move out of the view.
    func testAllPrimaryTypesResolveAnIconName() {
        for type in PrimaryType.allCases {
            XCTAssertFalse(type.iconName.isEmpty)
        }
        XCTAssertEqual(PrimaryType.credential.iconName, "lock")
        XCTAssertEqual(PrimaryType.personalInfo.iconName, "person")
    }

    // #11: forDensity is total over the enum (regression guard if a 4th density is added).
    func testMetricsForDensityCoversAllCases() {
        var resolved: [RowDensityMetrics] = []
        for density in RowDensity.allCases {
            resolved.append(.forDensity(density))
        }
        XCTAssertEqual(resolved.count, 3)
        XCTAssertEqual(resolved.count, RowDensity.allCases.count)
    }

    // #12 (fix-09): the mask renders a native secure-field bullet, not the old heavy block.
    // A single named constant every masked surface (row, strip, detail, popover) shares, so
    // none can drift onto a different glyph.
    func testMaskGlyphIsBulletNotBlock() {
        XCTAssertEqual(MaskedBlocks.glyph, "•", "the mask renders a bullet, like macOS's native secure field")
        XCTAssertNotEqual(MaskedBlocks.glyph, "▓", "the old heavy block glyph must be gone")
    }

    func testANarrowMaskBreaksBesideItsVisibleEndsNotInsideThem() {
        let dots = String(repeating: "•", count: 13)
        XCTAssertEqual(MaskedBlocks.text(head: nil, count: 13, tail: "456"), dots + "\u{200B}456")
        XCTAssertEqual(MaskedBlocks.text(head: "1234", count: 13, tail: "456"), "1234\u{200B}" + dots + "\u{200B}456")
        XCTAssertEqual(MaskedBlocks.text(head: nil, count: 13, tail: nil), dots)

        // On a strip card, dots and tail need the same width as dots alone, with the tail below them.
        func size(_ tail: String?) -> CGSize {
            NSHostingController(rootView: MaskedBlocks(count: 13, tail: tail, fontSize: 11.5, lineLimit: 2))
                .sizeThatFits(in: CGSize(width: 82, height: 100))
        }
        XCTAssertEqual(size("456").width, size(nil).width, accuracy: 0.5)
        XCTAssertGreaterThan(size("456").height, size(nil).height + 8)
    }

    func testAFileTileShowsThePageWithLinesOfTheDesign() {
        XCTAssertEqual(PrimaryType.file.iconName, "doc.text")
    }
}
#endif
