// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class MenuFieldTests: XCTestCase {
    private func field(fill: KeyPath<PaperNestPalette, Color> = \.panel) -> some View {
        MenuField("Order", selection: .constant(2), choices: [(1, "First"), (2, "Second")], fill: fill)
            .frame(width: 150).paperNestAppearance(.light)
    }

    private struct PlateArea: View {
        @Environment(\.paperNestPalette) private var palette
        var body: some View { palette.plate }
    }

    func testTheFieldFillsItsWidthAtTheDesignHeight() {
        let view = LaidOutView(field())
        defer { view.close() }
        XCTAssertEqual(view.host.bounds.size, CGSize(width: 150, height: 28))
    }

    func testTheFieldIsFlatWithoutAccentArrows() throws {
        let view = LaidOutView(field(fill: \.plate))
        defer { view.close() }
        let bitmap = try view.bitmap()
        // A plain area of the same color goes through the same color conversion.
        let plain = LaidOutView(PlateArea().frame(width: 150, height: 28).paperNestAppearance(.light))
        defer { plain.close() }
        XCTAssertEqual(try bitmap.rgb(100, 14, width: 150), try plain.bitmap().rgb(100, 14, width: 150))
        for x in stride(from: CGFloat(2), to: 148, by: 1) {
            let color = try bitmap.rgb(x, 14, width: 150)
            XCTAssertLessThanOrEqual(color[2] - color[0], 24, "An accent colored pixel at \(x): \(color)")
        }
    }

    func testAnUnsizedFieldHoldsItsLongestChoiceWhateverIsChosen() {
        func size(_ selection: Int) -> CGSize {
            let view = LaidOutView(MenuField("Order", selection: .constant(selection),
                                             choices: [(1, "One"), (2, "The longest of the choices")]).fixedSize())
            defer { view.close() }
            return view.host.bounds.size
        }
        XCTAssertEqual(size(1), size(2))
        XCTAssertGreaterThan(size(1).width, 170)
        XCTAssertEqual(size(1).height, 28)
    }

    func testTheFieldShowsTheNameOfItsChoice() {
        let shown = MenuField("Order", selection: .constant(2), choices: [(1, "First"), (2, "Second")])
        XCTAssertEqual(shown.value, "Second")
        XCTAssertEqual(shown.title, "Order")
    }
}
