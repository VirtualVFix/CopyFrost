// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class CF2VisualsTests: XCTestCase {
    func testAboutWithAllActionsFitsCopyFrostWidthAndWrapsLongVersions() {
        func size(_ version: String) -> CGSize {
            let view = AboutView(versionLine: version, onWebsite: {}, onSource: {}, onLicense: {},
                                 onWhatsNew: {}, onAcknowledgements: {}, onPrivacy: {}, onSetup: {}, onSettings: {})
            return NSHostingView(rootView: view).fittingSize
        }

        let standard = size("Version 2.4 (build 37)")
        let wrapped = size("Version 2.4 " + String(repeating: "development build ", count: 10))
        XCTAssertGreaterThan(wrapped.height, standard.height)
        XCTAssertEqual(wrapped.width, standard.width)
        XCTAssertEqual(standard.width, 396)
    }

    func testHistoryWindowAllowsTranslucencyBehindTheContentAndTitleBar() {
        let panel = PanelWindow(rootView: Color.clear)
        defer { panel.close() }

        XCTAssertTrue(panel.styleMask.contains(.fullSizeContentView))
        XCTAssertTrue(panel.titlebarAppearsTransparent)
        XCTAssertFalse(panel.isOpaque)
        XCTAssertEqual(panel.backgroundColor.alphaComponent, 0)
    }

    func testIceFoldFollowsTheWindowUnlessIconAppearanceIsExplicit() {
        XCTAssertEqual(CopyFrostMark().assetName(in: .light), "IceFoldLight")
        XCTAssertEqual(CopyFrostMark().assetName(in: .dark), "IceFoldDark")
        for scheme in [ColorScheme.light, .dark] {
            XCTAssertEqual(CopyFrostMark(appearance: .light).assetName(in: scheme), "IceFoldLight")
            XCTAssertEqual(CopyFrostMark(appearance: .dark).assetName(in: scheme), "IceFoldDark")
        }
    }

    func testPaperFoxFollowsTheSurfaceAndYieldsToEitherAccessibilityPreference() {
        XCTAssertEqual(CopyFrostSurface.paperOpacity, 0.055)
        for (scheme, name) in [(ColorScheme.light, "PaperFoxLight"), (.dark, "PaperFoxDark")] {
            let normal = PaperNestPalette(.system, system: scheme)
            let contrast = PaperNestPalette(.system, system: scheme, contrast: .increased)
            let opaque = PaperNestPalette(.system, system: scheme, reduceTransparency: true)
            XCTAssertEqual(CopyFrostSurface.paperAsset(in: scheme, palette: normal), name)
            XCTAssertNil(CopyFrostSurface.paperAsset(in: scheme, palette: contrast))
            XCTAssertNil(CopyFrostSurface.paperAsset(in: scheme, palette: opaque))
        }
    }

    func testEmptyPreviewDistinguishesFirstUseFromSearchAndFilterResults() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = true
        settings.appAppearance = .light
        settings.iconAppearance = .dark
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                          settings: settings)
        let panel = HistoryPanelView(viewModel: model)
        XCTAssertEqual(panel.emptyPreview.hint, "Select an item to see it here.")
        await model.reload()
        XCTAssertEqual(model.loadState, .loaded)
        XCTAssertEqual(panel.emptyPreview.hint, "Your first saved item will appear here.")
        XCTAssertEqual(panel.emptyPreview.iconAppearance, .dark)

        model.activeFilter = .text
        XCTAssertEqual(panel.emptyPreview.hint, "Select an item to see it here.")
        model.activeFilter = .all
        model.searchText = "synthetic"
        model.refilter(searchText: model.searchText, filter: .all)
        await model.searchTask?.value
        XCTAssertEqual(panel.emptyPreview.hint, "Select an item to see it here.")
        model.searchText = ""
        await model.reload()
        XCTAssertEqual(panel.emptyPreview.hint, "Your first saved item will appear here.")
    }
}
#endif
