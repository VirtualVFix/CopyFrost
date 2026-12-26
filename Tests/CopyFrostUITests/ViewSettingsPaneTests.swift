// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class ViewSettingsPaneTests: XCTestCase {
    #if COPYFROST_AUTO_PASTE
    func testAutomaticClickControlsKeepPasteLabels() throws {
        try checkClickControls(automatic: true, verb: "Paste")
    }
    #endif

    func testManualClickControlsDescribeCopyEvenWhenUnchecked() throws {
        try checkClickControls(automatic: false, verb: "Copy")
    }

    private func checkClickControls(automatic: Bool, verb: String) throws {
        var settings = AppSettings.default
        settings.autoPasteEnabled = automatic
        let controls = ViewSettingsControls(settings: Binding(get: { settings }, set: { settings = $0 }))
        let click = verb + " on click"
        for immediate in [false, true] {
            settings.menuPasteOnSelect = !immediate
            controls.historyAction.wrappedValue = immediate
            XCTAssertEqual(settings.pasteOnSelect, immediate)
            XCTAssertEqual(settings.menuPasteOnSelect, !immediate)
            XCTAssertEqual(settings.rowClickTitle(allowed: true), click)
            XCTAssertEqual(settings.deferredRowClickTitle(menu: false, allowed: true), verb + " button")
            XCTAssertEqual(settings.deferredRowClickTitle(menu: true, allowed: true), verb + " button")
            if immediate {
                XCTAssertEqual(HistoryLayoutChoice.peek.settingsDescription(in: settings),
                               "Turn off \(click) to enable Space peek.")
            }
            settings.menuRowButtons[.paste] = false
            XCTAssertEqual(settings.deferredRowClickTitle(menu: true, allowed: true), "Select on click")
            XCTAssertEqual(settings.rowClickTitle(allowed: true), click)
            XCTAssertTrue(settings.historyRowButtons[.paste])
            settings.menuRowButtons[.paste] = true
            settings.historyRowButtons[.paste] = false
            XCTAssertEqual(settings.deferredRowClickTitle(menu: false, allowed: true), "Select on click")
            XCTAssertEqual(settings.deferredRowClickTitle(menu: true, allowed: true), verb + " button")
            settings.historyRowButtons[.paste] = true
        }
    }

    #if COPYFROST_AUTO_PASTE
    func testClickHintFollowsDeliveryAndTheAssignedPasteKey() {
        var settings = AppSettings.default
        settings.shortcuts.bindings[.paste] = LocalShortcut(key: "p", modifiers: .option)
        settings.autoPasteEnabled = false
        let controls = ViewSettingsControls(settings: Binding(get: { settings }, set: { settings = $0 }))
        XCTAssertEqual(controls.clickHint, "Click to select. ⌥P copies for ⌘V.")
        controls.historyAction.wrappedValue = true
        XCTAssertEqual(controls.clickHint, "Click or press ⌥P to copy for ⌘V. Arrows only select.")
        settings.autoPasteEnabled = true
        XCTAssertEqual(controls.clickHint, "Click or press ⌥P to paste into the last app. Arrows only select.")
        settings.shortcuts.bindings[.paste] = nil
        controls.historyAction.wrappedValue = false
        XCTAssertTrue(controls.clickHint.hasPrefix("Click to select. Return pastes into the last app."))
        for immediate in [true, false] {
            controls.historyAction.wrappedValue = immediate
            XCTAssertFalse(controls.layoutHint.contains("Without Accessibility"), "Menu & paste already says it")
            XCTAssertTrue(controls.layoutHint.contains("into the last app."))
        }
    }
    #endif

    func testQuickStripHintNamesArrowSelectionAndTheAssignedPeekKey() {
        var settings = AppSettings.default
        settings.quickStripMode = true
        let controls = ViewSettingsControls(settings: Binding(get: { settings }, set: { settings = $0 }))
        for key in [LocalShortcut(key: "space", modifiers: []), LocalShortcut(key: "p", modifiers: .option)] {
            settings.shortcuts.bindings[.peek] = key
            XCTAssertTrue(controls.layoutHint.hasPrefix(
                "Use the arrow keys to select. \(key.label) opens or closes the preview. "
            ), controls.layoutHint)
        }
    }

    func testContentChangesFullHistoryWithoutLeavingQuickStrip() {
        var settings = AppSettings.default
        settings.quickStripMode = true
        settings.quickStripRows = 3
        settings.menuPasteOnSelect = true
        let initial = settings
        var writes = 0
        let controls = ViewSettingsControls(settings: Binding(get: { settings }, set: {
            writes += 1
            settings = $0
        }))

        controls.fullLayout(.peek).wrappedValue = true
        XCTAssertEqual(writes, 1)
        XCTAssertTrue(settings.quickStripMode)
        XCTAssertTrue(settings.peekOnClick)
        XCTAssertFalse(settings.previewPaneEnabled)

        controls.historyAction.wrappedValue = true
        XCTAssertEqual(writes, 2)
        XCTAssertFalse(settings.peekOnClick)
        controls.fullLayout(.peek).wrappedValue = true
        XCTAssertEqual(writes, 2)
        XCTAssertFalse(settings.peekOnClick)

        controls.historyAction.wrappedValue = false
        controls.fullLayout(.side).wrappedValue = true
        XCTAssertEqual(writes, 4)
        XCTAssertEqual(settings, initial)
    }

    func testOnlyContentShowsDensityExamplesAndLayoutAddsStripOptionsOnSelection() {
        var settings = AppSettings.default
        settings.rowDensity = .compact
        let parts = ["layout", "rows", "content", "strip", "font"]
        let all = height(settings, part: nil)
        for part in parts {
            let compact = height(settings, part: part)
            XCTAssertGreaterThan(compact, 0, part)
            XCTAssertLessThan(compact, all, part)
            var rich = settings
            rich.rowDensity = .rich
            if part == "content" {
                XCTAssertGreaterThan(height(rich, part: part), compact + 20)
            } else {
                XCTAssertEqual(height(rich, part: part), compact, accuracy: 1, part)
            }
        }
        let full = height(settings, part: "layout")
        settings.quickStripMode = true
        XCTAssertGreaterThan(height(settings, part: "layout"), full + 20)
    }

    func testQuickStripExampleReflowsWithRowLimit() throws {
        var settings = AppSettings.default
        settings.quickStripRows = 1
        let one = height(settings, part: "strip")
        settings.quickStripRows = 2
        XCTAssertGreaterThan(height(settings, part: "strip"), one)

        for rows in [1, 2] {
            settings.quickStripRows = rows
            for scheme in [ColorScheme.light, .dark] {
                let preview = ViewStripPreview(settings: settings, onOpenQuickStrip: nil)
                    .frame(width: 500)
                    .fixedSize(horizontal: false, vertical: true)
                    .accentColor(Color(.sRGB, red: 1, green: 0, blue: 1))
                    .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: preview)
                renderer.scale = 2
                let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
                let context = "\(scheme), \(rows) rows"
                XCTAssertEqual(bitmap.pixelsWide, Int(500 * renderer.scale), context)
                let (first, headerFirst) = try selectedStripCard(in: bitmap, context: context)
                let card = StripLayout.card
                let scale = min(0.85, 200 / (CGFloat(rows) * (card.height + StripLayout.spacing)))
                let pixels = renderer.scale * scale
                XCTAssertEqual(first.width, card.width * pixels, accuracy: 3, context)
                XCTAssertEqual(first.height, card.height * pixels, accuracy: 3, context)
                let pitch = (card.width + StripLayout.spacing) * pixels
                XCTAssertEqual(first.midX, CGFloat(bitmap.pixelsWide) / 2 - 1.5 * pitch, accuracy: 3, context)
                if rows == 2 {
                    XCTAssertEqual(first.midY < CGFloat(bitmap.pixelsHigh) / 2, headerFirst, context)
                }
                // Render the design swatch through the same color conversion as the card.
                // Reading an unrendered NSColor here mixes two color spaces on macOS 15.
                let reference = scheme == .light
                    ? Color(.sRGB, red: 173/255, green: 88/255, blue: 0)
                    : Color(.sRGB, red: 1, green: 177/255, blue: 58/255)
                let swatch = ImageRenderer(content: reference.frame(width: 8, height: 8))
                swatch.scale = renderer.scale
                let referenceImage = NSBitmapImageRep(cgImage: try XCTUnwrap(swatch.cgImage))
                let amber = try XCTUnwrap(referenceImage.colorAt(x: 8, y: 8)?.usingColorSpace(.sRGB))
                for column in [0, 3] {
                    let right = first.maxX + CGFloat(column) * pitch
                    // The 13 pt pin is centered in a 20 pt footer slot inside the 9 pt card inset.
                    let inset = 19 * pixels
                    let center = CGPoint(x: right - inset, y: headerFirst ? first.maxY - inset : first.minY + inset)
                    let glyph = CGRect(x: center.x - 6.5 * pixels, y: center.y - 6.5 * pixels,
                                       width: 13 * pixels, height: 13 * pixels).integral
                    let bounds = CGRect(x: 0, y: 0, width: bitmap.pixelsWide, height: bitmap.pixelsHigh)
                    guard bounds.contains(glyph) else { return XCTFail("\(context), pin outside bitmap \(glyph)") }
                    var ink = 0
                    var filled = 0
                    var corners = 0
                    var darkest: CGFloat = 1
                    var lightest: CGFloat = 0
                    for y in Int(glyph.minY)..<Int(glyph.maxY) {
                        for x in Int(glyph.minX)..<Int(glyph.maxX) {
                            let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                            darkest = min(darkest, pixel.greenComponent)
                            lightest = max(lightest, pixel.greenComponent)
                            // Scaling the dark preview blends some neutral ink into the pin.
                            // Require the swatch's hue (within 3°), brightness and strong saturation.
                            let hueDistance = abs(pixel.hueComponent - amber.hueComponent)
                            guard min(hueDistance, 1 - hueDistance) < 3.0 / 360,
                                  abs(pixel.brightnessComponent - amber.brightnessComponent) < 0.06,
                                  pixel.saturationComponent >= amber.saturationComponent * 0.80 else { continue }
                            ink += 1
                            let dx = (CGFloat(x) + 0.5 - center.x) / pixels
                            let dy = (CGFloat(y) + 0.5 - center.y) / pixels * (headerFirst ? 1 : -1)
                            if hypot(dx, dy) < 1.5 { filled += 1 }
                            // The tilted head and stem leave the upper left and lower right clear.
                            if dx * dy > 0, min(abs(dx), abs(dy)) > 4 { corners += 1 }
                        }
                    }
                    if column == 0 {
                        XCTAssertGreaterThan(ink, 10, "\(context), pin \(glyph)")
                        XCTAssertGreaterThan(filled, 3, "\(context), pin head \(center)")
                        XCTAssertEqual(corners, 0, "\(context), pin corners \(glyph)")
                    } else {
                        XCTAssertGreaterThan(lightest - darkest, 0.1, "\(context), missing outline \(glyph)")
                        XCTAssertEqual(ink, 0, "\(context), unpinned \(glyph)")
                    }
                }
            }
        }
    }

    private func selectedStripCard(in bitmap: NSBitmapImageRep, context: String) throws -> (CGRect, Bool) {
        // A black over white probe tells which bitmap row the top of a view lands on.
        let probe = ImageRenderer(content: VStack(spacing: 0) { Color.black; Color.white }.frame(width: 8, height: 8))
        let marks = NSBitmapImageRep(cgImage: try XCTUnwrap(probe.cgImage))
        let topFirst = try XCTUnwrap(marks.colorAt(x: 4, y: 1)?.usingColorSpace(.sRGB)).greenComponent < 0.5
        let middle = bitmap.pixelsWide / 2

        // Cross the selected card's accent stroke independently of the pin and header height.
        func isBorder(_ x: Int, _ y: Int) throws -> Bool {
            let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
            return min(color.redComponent, color.blueComponent) - color.greenComponent > 0.5
        }
        let rows = try (0..<bitmap.pixelsHigh).filter { try isBorder(middle / 2, $0) }
        let low = try XCTUnwrap(rows.first, context)
        let high = try XCTUnwrap(rows.last, context)
        let columns = try (0..<middle).filter { try isBorder($0, (low + high) / 2) }
        let left = try XCTUnwrap(columns.first, context)
        let right = try XCTUnwrap(columns.last, context)
        return (CGRect(x: left, y: low, width: right - left + 1, height: high - low + 1), topFirst)
    }

    private func height(_ settings: AppSettings, part: String?) -> CGFloat {
        let view = ViewSettingsControls(settings: .constant(settings))
            .environment(\.settingsPart, part)
            .frame(width: 600)
            .fixedSize(horizontal: false, vertical: true)
        return NSHostingView(rootView: view).fittingSize.height
    }
}
#endif
