// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class HistoryViewOptionsTests: XCTestCase {
    func testCardsCenterGlyphAboveTitleWithClearSpaceBetween() throws {
        for selected in [HistoryLayoutChoice.side, .list] {
            let settings = selected.applying(to: .default)
            let choices = HistoryLayoutChoices(settings: .constant(settings), showingFullHistory: true)
            for option in HistoryLayoutChoice.allCases {
                let card = choices.card(option)
                    .frame(width: 162)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(Color.white)
                    .environment(\.colorScheme, .light)
                let renderer = ImageRenderer(content: card)
                renderer.scale = 2
                let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
                XCTAssertEqual(bitmap.pixelsHigh, 136)
                XCTAssertEqual(bitmap.pixelsWide, 324)

                // Exclude the border and pale fills. The 21 pt glyph sits above a 16 pt label.
                func ink(in rows: Range<Int>) throws -> Range<Int>? {
                    var columns = IndexSet()
                    for y in rows {
                        for x in 8..<(bitmap.pixelsWide - 8) {
                            let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                            if pixel.redComponent < 0.65 { columns.insert(x) }
                        }
                    }
                    guard let left = columns.first, let right = columns.last else { return nil }
                    return left..<(right + 1)
                }
                let context = "\(option.title), selected \(selected.title)"
                let glyph = try XCTUnwrap(ink(in: 25..<67), context)
                let title = try XCTUnwrap(ink(in: 79..<111), context)
                XCTAssertTrue((26...42).contains(glyph.count), context)
                XCTAssertGreaterThan(title.count, glyph.count, context)
                for bounds in [glyph, title] {
                    XCTAssertEqual((bounds.lowerBound + bounds.upperBound) / 2, 162, accuracy: 4, context)
                }
                XCTAssertNil(try ink(in: 68..<77), context)
            }
        }
    }

    func testPeekAvailabilityAndLayoutSelectionPreserveContentSettings() {
        for density in RowDensity.allCases {
            for size in AppSettings.contentFontSizeRange {
                var settings = HistoryLayoutChoice.side.applying(to: .default)
                settings.rowDensity = density
                settings.contentFontSize = size
                settings.pasteOnSelect = true
                var selections: [HistoryLayoutChoice] = []
                let binding = Binding(get: { settings }, set: { settings = $0 })
                let choices = HistoryLayoutChoices(settings: binding, showingFullHistory: true) {
                    selections.append($0)
                }
                let initial = settings
                choices.choose(.peek)
                XCTAssertEqual(settings, initial)
                XCTAssertTrue(selections.isEmpty)

                ViewSettingsControls(settings: binding).historyAction.wrappedValue = false
                choices.choose(.peek)
                XCTAssertEqual(selections, [.peek])
                XCTAssertEqual(HistoryLayoutChoice(settings), .peek)
                XCTAssertEqual(settings.rowDensity, density)
                XCTAssertEqual(settings.contentFontSize, size)
            }
        }
    }
}
#endif
