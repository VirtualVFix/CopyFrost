// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class HistoryInkTests: XCTestCase {
    func testRowSeparatorKeepsItsOwnColorInsideTheWindowInks() throws {
        for appearance in [AppearanceChoice.dark, .light] {
            let palette = PaperNestPalette(appearance, system: appearance == .dark ? .dark : .light)
            let laid = LaidOutView(VStack(spacing: 0) {
                Color.clear.frame(height: 4)
                RowSeparator()
                Color.clear.frame(height: 4)
                // A shape takes the window's main ink, as text does.
                Rectangle().frame(height: 20)
            }
            .frame(width: 24)
            .background(palette.plate)
            .modifier(HistoryInk())
            .paperNestAppearance(appearance))
            defer { laid.close() }
            let bitmap = try laid.bitmap()
            let plate = try bitmap.rgb(12, 1, width: 24)
            let line = try bitmap.rgb(12, 4.25, width: 24)
            let ink = try bitmap.rgb(12, 19, width: 24)
            func distance(_ a: [Int], _ b: [Int]) -> Int { zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } }
            let values = "\(appearance): plate \(plate), line \(line), ink \(ink)"
            XCTAssertNotEqual(line, plate, values)
            // A faint line stays far closer to the plate than to the text ink.
            XCTAssertLessThan(distance(line, plate) * 3, distance(line, ink), values)
        }
    }
}
#endif
