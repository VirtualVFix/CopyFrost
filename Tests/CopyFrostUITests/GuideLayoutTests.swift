// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// The heights and widths are the design's, measured in the studio at 1090 x 800.
@MainActor
final class GuideLayoutTests: XCTestCase {
    /// The options column of a 894 wide window.
    private static let column: CGFloat = 375
    /// Between the heading and the footer.
    private static let room: CGFloat = 420.5
    private static let layoutRoom: CGFloat = 418.5
    private let catalog = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms())

    private func height(_ view: some View, width: CGFloat = column) -> CGFloat {
        NSHostingView(rootView: view.frame(width: width)).fittingSize.height
    }

    private func preferences(_ step: SetupStep, _ change: (inout SetupSnapshot) -> Void = { _ in }) -> CGFloat {
        var value = catalog.snapshot(.default)
        change(&value)
        return height(SetupPreferences(value: .constant(value), step: step))
    }

    func testTheWindowsHaveTheSizesOfTheDesignWithoutItsTitleBar() {
        XCTAssertEqual(GuideWindow.setup, NSSize(width: 894, height: 652))
        XCTAssertEqual(GuideWindow.news, NSSize(width: 894, height: 570))
        XCTAssertEqual(GuideWindow.fitted(GuideWindow.setup, screen: NSSize(width: 1440, height: 875)), GuideWindow.setup)
        XCTAssertEqual(GuideWindow.fitted(GuideWindow.setup, screen: nil), GuideWindow.setup)
        let small = GuideWindow.fitted(GuideWindow.setup, screen: NSSize(width: 800, height: 600))
        XCTAssertEqual(small.width, 760)
        XCTAssertLessThan(small.height, 600)
        XCTAssertGreaterThan(small.height, 560)
    }

    func testListRowsAndListsHaveTheirDesignHeight() throws {
        let filter = try XCTUnwrap(catalog.filters.first)
        let row = ShortcutCheckRow(item: filter, library: .filters, selected: true, prefix: "test", isTall: true) {}
        XCTAssertEqual(height(row), 45, accuracy: 0.5)
        XCTAssertEqual(SetupPinEditor.listHeight(.filters), 228)
        XCTAssertEqual(SetupPinEditor.listHeight(.transforms), 314)
    }

    func testTilesHaveTheirDesignHeight() {
        let activities = catalog.activities.map(\.choice)
        XCTAssertEqual(height(SetupActivityTiles(choices: activities, selected: []) { _ in }), 3 * 77 + 16, accuracy: 1)
        XCTAssertEqual(height(SetupLayoutTiles(selected: .side) { _ in }), 152.4, accuracy: 3)
    }

    func testIconsKeepTheirBoxAndExist() {
        XCTAssertEqual(NSHostingView(rootView: GuideGlyph("eye", side: 17)).fittingSize, NSSize(width: 17, height: 17))
        XCTAssertEqual(NSHostingView(rootView: GuideGlyph("paintpalette")).fittingSize, NSSize(width: 14, height: 14))
        let tour = TourSlide.allCases.map(\.symbol) + TourDraft.appearances.map(\.setupChoice.symbol)
        let setup = SetupLayout.allCases.map(\.choice.symbol) + catalog.activities.map(\.choice.symbol)
        for name in tour + setup + ["viewfinder", "info.circle", "return", "sparkle"] {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
        }
    }

    func testEveryStepHasTheDesignHeightAndFitsTheWindow() {
        XCTAssertEqual(preferences(.layout), 405.5, accuracy: 2)
        // Without automatic paste the group "Using saved items" and its line in Review are gone.
        let paste = AppSettings.offersAutoPaste
        XCTAssertEqual(preferences(.capture), paste ? 364.3 : 286.8, accuracy: 2)
        XCTAssertEqual(preferences(.privacy) { $0.settings.lockOnScreenLock = false }, 356.2, accuracy: 2)
        let review = SetupReview(snapshot: catalog.snapshot(.default), saved: catalog.snapshot(.default),
                                 catalog: catalog, canPaste: true) { _ in }
        XCTAssertEqual(height(review), paste ? 321 : 294, accuracy: 2)
    }

    /// Asks for less height than the view needs, as a full sample window does.
    private struct Squeezed: Layout {
        let width: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            subviews[0].sizeThatFits(.init(width: width, height: 30))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews[0].place(at: bounds.origin, proposal: .init(bounds.size))
        }
    }

    func testTheSampleCalloutGrowsWithItsText() {
        func height(_ detail: String) -> CGFloat {
            let callout = SampleCallout(message: .init(title: "Automatic history", detail: detail, symbol: "clipboard"))
            return NSHostingView(rootView: Squeezed(width: 742) { callout }).fittingSize.height
        }
        let line = height("New copies are saved.")
        XCTAssertEqual(line, 69.5, accuracy: 1)
        let sentence = "New copies are saved while CopyFrost runs. "
        XCTAssertEqual(height(String(repeating: sentence, count: 3)), line + 20.7, accuracy: 3)
    }

    func testNoVariantOfAStepNeedsScrolling() {
        for preset in MenuIconPreset.allCases {
            for layout in SetupLayout.allCases {
                XCTAssertLessThanOrEqual(preferences(.layout) {
                    $0.layout = layout
                    $0.settings.menuIconPreset = preset
                }, Self.layoutRoom, "\(layout), \(preset)")
            }
        }
        for on in [true, false] {
            XCTAssertLessThanOrEqual(preferences(.capture) {
                $0.settings.autoPasteEnabled = on
                $0.settings.proxyPolicy.largeFilesEnabled = on
            }, Self.room)
            for mode in RecordingMode.allCases {
                XCTAssertLessThanOrEqual(preferences(.privacy) {
                    $0.settings.lockOnScreenLock = on
                    $0.settings.recordingMode = mode
                    $0.settings.requireTouchIDForCredentials = on
                }, Self.room, "\(mode)")
            }
        }
    }

    func testTheFilterAndTransformSlidesFitWithTheCustomButton() throws {
        let tour = WhatsNewTour(catalog: catalog, snapshot: { [catalog] in catalog.snapshot(.default) },
                                onApply: { _ in false }, onSetup: {})
        let session = TourSession(tour: tour, dismiss: {})
        for slide in TourSlide.allCases {
            session.perform(.go(slide))
            let view = UpdateTourView(session: session, showAfterUpdates: .constant(true),
                                      preferenceIdentifier: "test") { EmptyView() }
            // The gaps above and below the column belong to it.
            XCTAssertLessThanOrEqual(height(view.choices), 351, slide.title)
        }
    }
}
#endif
