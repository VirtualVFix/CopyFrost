// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class CN81AppearanceTests: XCTestCase {
    // Sample an empty corner over a constant backing. Desktop blur needs a separate native check.
    private func sample(_ surface: some View, desktop: ColorScheme) throws -> [Int] {
        let renderer = ImageRenderer(content: surface
            .frame(width: 480, height: 360)
            .background(Color.black)
            .environment(\.colorScheme, desktop))
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        let color = try XCTUnwrap(bitmap.colorAt(x: 12, y: 12)?.usingColorSpace(.sRGB))
        return [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
    }

    private func makeModel(_ settings: AppSettings = .default) throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        return HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
    }

    private func panel(_ preference: String, desktop: ColorScheme) throws -> [Int] {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data("""
        {"appAppearance":"\(preference)"}
        """.utf8))
        let model = try makeModel(settings)
        model.setLocked(true)
        return try sample(HistoryPanelView(viewModel: model), desktop: desktop)
    }

    func testSystemFollowsDesktopAndFixedDarkUsesDistinctGlassOnTheSameDarkDesktop() throws {
        let systemLight = try panel("system", desktop: .light)
        let systemDark = try panel("system", desktop: .dark)
        XCTAssertGreaterThan(try XCTUnwrap(systemLight.min()), 190)
        XCTAssertLessThan(try XCTUnwrap(systemDark.max()), 80)

        let fixedDark = try panel("dark", desktop: .dark)
        XCTAssertNotEqual(fixedDark, systemDark, "The original Dark material must survive a dark desktop.")
        let darkOnLight = try panel("dark", desktop: .light)
        XCTAssertLessThan(try XCTUnwrap(darkOnLight.max()), 80)
    }

    func testExplicitLightMatchesSystemLightOnBothDesktops() throws {
        let reference = try panel("system", desktop: .light)
        XCTAssertEqual(try panel("light", desktop: .light), reference)
        XCTAssertEqual(try panel("light", desktop: .dark), reference)
    }

    func testHistoryAndStripUseOnePanelMaterialInEachSystemScheme() throws {
        for desktop in [ColorScheme.light, .dark] {
            let history = try sample(HistorySurface(), desktop: desktop)
            let strip = try sample(HistorySurface(strip: true), desktop: desktop)
            XCTAssertEqual(strip, history, "Changing layouts must not change the panel tint.")
        }
    }

    func testOriginalDarkAndSystemDarkMatchTheirHTMLMaterials() {
        let fixed = PaperNestPalette(.dark, system: .dark)
        XCTAssertEqual(fixed.plate, Color(.sRGB, red: 34/255, green: 34/255, blue: 40/255))
        XCTAssertEqual(fixed.chrome, Color(.sRGB, red: 45/255, green: 45/255, blue: 51/255))
        XCTAssertEqual(fixed.glass, Color(.sRGB, red: 32/255, green: 32/255, blue: 38/255, opacity: 0.78))
        XCTAssertEqual(fixed.preview, Color(.sRGB, red: 10/255, green: 10/255, blue: 14/255, opacity: 0.18))
        XCTAssertEqual(fixed.selection, Color(.sRGB, red: 10/255, green: 132/255, blue: 1, opacity: 0.208))
        let bright = PaperNestPalette(.dark, system: .light)
        XCTAssertEqual(bright.glass, fixed.glass)
        XCTAssertEqual(fixed.desktopShade, .clear)
        XCTAssertEqual(bright.desktopShade, Color(.sRGB, red: 6/255, green: 8/255, blue: 11/255, opacity: 110/255))

        let system = PaperNestPalette(.system, system: .dark)
        XCTAssertEqual(system.plate, Color(.sRGB, red: 40/255, green: 41/255, blue: 46/255))
        XCTAssertEqual(system.chrome, Color(.sRGB, red: 53/255, green: 53/255, blue: 56/255))
        XCTAssertEqual(system.glass, Color(.sRGB, red: 41/255, green: 42/255, blue: 49/255, opacity: 0.97))
        XCTAssertEqual(system.preview, Color(.sRGB, red: 53/255, green: 54/255, blue: 59/255, opacity: 0.30))
        XCTAssertEqual(system.selection, Color(.sRGB, red: 41/255, green: 72/255, blue: 108/255))
    }

    func testPaperNestLightPaletteIsIndependentOfDesktopAndSelectionPath() {
        let light = PaperNestPalette(.system, system: .light)
        XCTAssertEqual(light.plate, Color(.sRGB, red: 245/255, green: 245/255, blue: 248/255))
        XCTAssertEqual(light.chrome, Color(.sRGB, red: 240/255, green: 240/255, blue: 242/255))
        XCTAssertEqual(light.glass, Color(.sRGB, red: 248/255, green: 249/255, blue: 253/255, opacity: 0.954))
        XCTAssertEqual(light.preview, Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 0.30))
        XCTAssertEqual(light.selection, Color(.sRGB, red: 214/255, green: 231/255, blue: 252/255))
        XCTAssertEqual(PaperNestPalette(.light, system: .dark), light)
        XCTAssertEqual(PaperNestPalette(.light, system: .light), light)
    }

    func testReduceTransparencyAndIncreasedContrastEachUseOpaquePlates() {
        for preference in [CopyNestAppearance.system, .dark, .light] {
            for desktop in [ColorScheme.light, .dark] {
                let regular = PaperNestPalette(preference, system: desktop)
                XCTAssertTrue(regular.usesMaterial)
                XCTAssertNotEqual(regular.glass, regular.plate)
                for accessible in [PaperNestPalette(preference, system: desktop, contrast: .increased),
                                   PaperNestPalette(preference, system: desktop, reduceTransparency: true)] {
                    XCTAssertFalse(accessible.usesMaterial)
                    XCTAssertEqual(accessible.glass, regular.plate)
                    XCTAssertEqual(accessible.desktopShade, .clear)
                }
            }
        }
    }

    private struct SchemeProbe: View {
        @Environment(\.colorScheme) private var scheme
        var body: some View { scheme == .dark ? Color.black : Color.white }
    }

    func testSharedRootModifierSuppliesNativeSchemeAndPaletteToDescendants() throws {
        XCTAssertEqual(try sample(SchemeProbe().paperNestAppearance(.dark), desktop: .light), [0, 0, 0])
        XCTAssertEqual(try sample(SchemeProbe().paperNestAppearance(.light), desktop: .dark), [255, 255, 255])

        func check(_ role: KeyPath<PaperNestPalette, Color>, _ preference: CopyNestAppearance,
                   _ red: Int, _ green: Int, _ blue: Int, line: UInt = #line) throws {
            let authored = PaperNestPalette(preference, system: .dark)[keyPath: role].resolve(in: EnvironmentValues())
            let channels = [authored.red, authored.green, authored.blue].map { Int(($0 * 255).rounded()) }
            XCTAssertEqual(channels, [red, green, blue], line: line)
            XCTAssertEqual(authored.opacity, 1, line: line)

            // ImageRenderer and NSBitmapImageRep color-manage the swatch before sampling.
            let reference = Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
            let fill = PaperNestFill(role: role).paperNestAppearance(preference)
            XCTAssertEqual(try sample(fill, desktop: .dark), try sample(reference, desktop: .dark), line: line)
        }

        try check(\.plate, .system, 40, 41, 46)
        try check(\.plate, .dark, 34, 34, 40)
        try check(\.chrome, .light, 240, 240, 242)
    }

    func testNoticeActionsRecheckVisibilityMaskAndLockAtInvocation() throws {
        let model = try makeModel()
        var calls: [String] = []
        model.onOpenCleanup = { calls.append("cleanup") }
        model.onOpenSetup = { calls.append("setup") }
        model.onDeferSetup = { calls.append("later") }
        let notices = HistoryPanelNotices(viewModel: model)
        func invokeAll() {
            notices.perform(.cleanup)
            notices.perform(.setup)
            notices.perform(.later)
        }
        invokeAll()
        XCTAssertTrue(calls.isEmpty)
        model.historyFull = true
        notices.perform(.cleanup)
        XCTAssertEqual(calls, ["cleanup"])
        model.historyFull = false
        model.showSetupReminder = true
        invokeAll()
        XCTAssertEqual(calls, ["cleanup", "setup", "later"])
        calls.removeAll()
        model.historyFull = true
        model.isMaskedForRecording = true
        XCTAssertTrue(notices.layout.full)
        XCTAssertFalse(notices.layout.setup)
        XCTAssertFalse(notices.enabled(.cleanup))
        invokeAll()
        XCTAssertTrue(calls.isEmpty)
        model.isMaskedForRecording = false
        model.panelDidHide()
        XCTAssertEqual(notices.layout.stripHeight, 0)
        invokeAll()
        XCTAssertTrue(calls.isEmpty)
        model.requestOpen()
        model.setLocked(true)
        XCTAssertEqual(notices.layout.stripHeight, 0)
        invokeAll()
        XCTAssertTrue(calls.isEmpty)
    }

    func testStripNoticesKeepOccupiedCardsAndOverflowSliverAtMinimumWidth() throws {
        var settings = AppSettings.default
        settings.quickStripMode = true
        settings.quickStripRows = 2
        let model = try makeModel(settings)
        model.requestOpen()
        model.historyFull = true
        model.showSetupReminder = true
        let notices = HistoryPanelNotices(viewModel: model)
        XCTAssertEqual(notices.layout.stripHeight, 92)
        let noticeHost = NSHostingController(rootView: notices.fixedSize(horizontal: false, vertical: true))
        XCTAssertEqual(noticeHost.sizeThatFits(in: CGSize(width: 320, height: 300)).height, 84)
        func height(_ count: Int) -> CGFloat {
            model.rows = (0..<count).map { _ in
                HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                           capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                           byteSize: 4, preview: "Test", labels: [])
            }
            let host = NSHostingController(rootView: QuickStripView(viewModel: model))
            return host.sizeThatFits(in: CGSize(width: 348, height: 700)).height
        }
        XCTAssertEqual(height(3), 174 + 92)
        XCTAssertEqual(height(6), 295 + 92)
        XCTAssertEqual(height(7), 322 + 92)
        model.showSetupReminder = false
        XCTAssertEqual(height(7), 322 + 52)
        model.historyFull = false
        XCTAssertEqual(height(7), 322)
    }

    func testStripWindowTracksNoticeChangesWithoutWaitingForRowChanges() async throws {
        var settings = AppSettings.default
        settings.quickStripMode = true
        let model = try makeModel(settings)
        model.requestOpen()
        let panel = PanelWindow(rootView: Color.clear)
        let subscription = panel.observeLayout(of: model)
        defer {
            subscription.cancel()
            panel.close()
        }
        func settle() async {
            await withCheckedContinuation { continuation in
                RunLoop.main.perform { continuation.resume() }
            }
        }
        XCTAssertEqual(panel.frame.height, 174)
        model.showSetupReminder = true
        await settle()
        XCTAssertEqual(panel.frame.height, 214)
        model.historyFull = true
        await settle()
        XCTAssertEqual(panel.frame.height, 266)
        model.showSetupReminder = false
        await settle()
        XCTAssertEqual(panel.frame.height, 226)
        model.historyFull = false
        await settle()
        XCTAssertEqual(panel.frame.height, 174)
    }
}
#endif
