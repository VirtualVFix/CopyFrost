// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

/// The application icon, which every alert shows, follows the icon preference and then the theme.
@MainActor
final class AppIconTests: XCTestCase {
    private var priorAppearance: NSAppearance?
    private var priorIcon: NSImage?
    private var priorBundle = Bundle.main
    private var folder = FileManager.default.temporaryDirectory
    private var light: [UInt8] = []
    private var dark: [UInt8] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        priorAppearance = NSApp.appearance
        priorIcon = NSApp.applicationIconImage
        priorBundle = CopyFrostArtwork.bundle
        let catalog = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyNestApp/Resources/Assets.xcassets")
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try FileManager.default.copyItem(at: catalog, to: folder.appendingPathComponent("Assets.xcassets"))
        CopyFrostArtwork.bundle = try XCTUnwrap(Bundle(url: folder))
        light = try pixels(try XCTUnwrap(CopyFrostArtwork.image(named: "IceFoldLight")))
        dark = try pixels(try XCTUnwrap(CopyFrostArtwork.image(named: "IceFoldDark")))
        XCTAssertGreaterThan(distance(light, dark), 10, "the two artworks must differ for this to prove anything")
    }

    override func tearDown() async throws {
        NSApp.appearance = priorAppearance
        // The shared object keeps following the theme with the last settings it got.
        CopyFrostAppearance.shared.apply(AppSettings.default)
        NSApp.applicationIconImage = priorIcon
        CopyFrostArtwork.bundle = priorBundle
        try? FileManager.default.removeItem(at: folder)
    }

    func testAChosenIconWinsThenAChosenAppAppearanceThenTheSystem() throws {
        var wrong: [String] = []
        for system in [CopyNestAppearance.light, .dark] {
            for app in CopyNestAppearance.allCases {
                for icon in CopyNestAppearance.allCases {
                    theme(system)
                    // A value left from the case before must not pass.
                    NSApp.applicationIconImage = NSImage(size: NSSize(width: 32, height: 32), flipped: false) {
                        NSColor.red.setFill()
                        $0.fill()
                        return true
                    }
                    apply(app: app, icon: icon)
                    let chosen = icon != .system ? icon : app != .system ? app : system
                    let want = chosen == .dark ? "IceFoldDark" : "IceFoldLight"
                    let got = try name(of: NSApp.applicationIconImage)
                    if got != want { wrong.append("system \(system), app \(app), icon \(icon): \(got), not \(want)") }
                }
            }
        }
        XCTAssertTrue(wrong.isEmpty, wrong.joined(separator: "\n"))
    }

    func testALaterSystemChangeMovesOnlyAnIconThatFollowsIt() async throws {
        theme(.light)
        apply(app: .system, icon: .system)
        XCTAssertEqual(try name(of: NSApp.applicationIconImage), "IceFoldLight")
        for (system, want) in [(CopyNestAppearance.dark, "IceFoldDark"), (.light, "IceFoldLight")] {
            theme(system)
            _ = await eventually { (try? self.name(of: NSApp.applicationIconImage)) == want }
            XCTAssertEqual(try name(of: NSApp.applicationIconImage), want, "no second apply after the system changed")
        }

        for (app, icon) in [(CopyNestAppearance.system, CopyNestAppearance.light), (.light, .system)] {
            theme(.light)
            apply(app: app, icon: icon)
            theme(.dark)
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(try name(of: NSApp.applicationIconImage), "IceFoldLight",
                           "a fixed choice stays, app \(app), icon \(icon)")
        }
    }

    func testANewQuestionShowsTheCurrentIcon() throws {
        for (choice, want) in [(CopyNestAppearance.dark, "IceFoldDark"), (.light, "IceFoldLight")] {
            theme(choice == .dark ? .light : .dark)
            apply(app: .system, icon: choice)
            let alert = NSAlert.question("Remove this item?", "Synthetic text", choices: ["Remove"], removing: "Remove")
            alert.layout()
            let views: [NSImageView] = descendants(of: alert.window.contentView)
            var images = views.compactMap(\.image)
            if images.isEmpty { images = [alert.icon].compactMap { $0 } }
            let names = try images.map { try name(of: $0) }
            XCTAssertTrue(names.contains(want), "the alert shows \(names), not \(want)")
        }
    }

    // dev only >>>
    func testTheAppAndTheTestHostShareOnePlaceThatSetsTheIcon() throws {
        let app = try SwiftSources.files(in: "Sources")
        let host = try SwiftSources.files(in: "UITestHost")
        let callers = [app["Sources/CopyNestApp/AppDelegate.swift"],
                       host["UITestHost/FixtureConfiguration.swift"]]
        for (index, source) in callers.enumerated() {
            XCTAssertTrue(try XCTUnwrap(source).contains("CopyFrostAppearance.shared.apply("),
                          ["AppDelegate", "FixtureConfiguration"][index])
        }
        let setters = app.merging(host) { first, _ in first }
            .filter { !SwiftSources.matches(#"applicationIconImage\s*=(?!=)"#, in: $0.value).isEmpty }
            .keys.sorted()
        XCTAssertEqual(setters.count, 1, "the icon is set in \(setters)")
    }

    // <<< dev only
    // MARK: - Helpers

    private func theme(_ choice: CopyNestAppearance) {
        NSApp.appearance = NSAppearance(named: choice == .dark ? .darkAqua : .aqua)
    }

    private func apply(app: CopyNestAppearance, icon: CopyNestAppearance) {
        var settings = AppSettings.default
        settings.appAppearance = app
        settings.iconAppearance = icon
        CopyFrostAppearance.shared.apply(settings)
    }

    /// Compared as drawn, because AppKit may hand back another object or size.
    private func name(of image: NSImage?) throws -> String {
        let shown = try pixels(try XCTUnwrap(image))
        let near = distance(light, dark) / 4
        if distance(shown, light) < near { return "IceFoldLight" }
        if distance(shown, dark) < near { return "IceFoldDark" }
        return "another image"
    }

    private func distance(_ a: [UInt8], _ b: [UInt8]) -> Double {
        Double(zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(a.count)
    }

    private func pixels(_ image: NSImage) throws -> [UInt8] {
        let side = 32
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: side * 4, bitsPerPixel: 32))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        context.flushGraphics()
        return Array(UnsafeBufferPointer(start: try XCTUnwrap(bitmap.bitmapData), count: side * side * 4))
    }
}
#endif
