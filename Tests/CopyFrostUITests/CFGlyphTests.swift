// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class CFGlyphTests: XCTestCase {
    private typealias Activity = MenuBarController.Activity
    private let presets: [MenuIconPreset] = [.fox, .paws, .clipboard]
    private let actions: [Activity] = [.capture, .paste, .copy, .pin, .unpin, .delete,
                                       .lock, .unlock, .pause, .resume, .warning]

    func testEveryBadgeUsesItsReferenceAnchorAndFitsThroughoutMotion() throws {
        XCTAssertEqual(presets, MenuIconPreset.allCases)
        XCTAssertEqual(actions, Activity.allCases)
        for preset in presets {
            for action in actions {
                let expected = referenceBadge(preset, action)
                for step in 0...100 {
                    let frame = MenuIconFrame(preset: preset, state: .idle, activity: action,
                                              phase: Double(step) / 100, reduceMotion: false)
                    XCTAssertGreaterThan(frame.opacity, 0)
                    guard let expected else {
                        XCTAssertTrue(frame.capturing)
                        XCTAssertNil(frame.badge)
                        continue
                    }
                    let badge = try XCTUnwrap(frame.badge)
                    XCTAssertEqual(badge.midX, expected.x, accuracy: 0.0001)
                    XCTAssertEqual(badge.midY, expected.y, accuracy: 0.0001)
                    XCTAssertEqual(badge.width, badge.height)
                    XCTAssertLessThanOrEqual(badge.width, expected.side * 1.1 + 0.0001)
                    if step == 0 || step == 45 || step == 100 {
                        let scale: CGFloat = step == 0 ? 0.5 : step == 45 ? 1.1 : 1
                        XCTAssertEqual(badge.width, expected.side * scale, accuracy: 0.0001)
                    }
                    if preset == .paws {
                        XCTAssertGreaterThan(badge.minY, 11)
                        // The pad ends at 20, so its rim stays visible at the 110% peak.
                        XCTAssertLessThan(badge.maxY, 19.6)
                    }
                    let center = CGPoint(x: badge.midX, y: badge.midY).applying(frame.transform)
                    let radius = badge.width / 2 * hypot(frame.transform.a, frame.transform.b)
                    XCTAssertTrue(frame.canvas.contains(CGRect(x: center.x - radius, y: center.y - radius,
                                                               width: radius * 2, height: radius * 2)),
                                  "\(preset) \(action) at \(step)%")
                }
            }
        }
    }

    func testActionDurationsAndBaseTransforms() {
        for action in actions {
            for preset in presets {
                let bow = preset == .fox && action == .capture
                let usual = action == .capture || action == .copy ? 0.35 : 0.52
                XCTAssertEqual(MenuIconRenderer.duration(for: action, preset: preset), bow ? 0.56 : usual,
                               accuracy: 0.0001, "\(preset) \(action)")
                let origin = bow ? CGPoint(x: 7.92, y: 16.8)
                    : preset == .fox ? CGPoint(x: 9.6, y: 17.28) : CGPoint(x: 12, y: 12)
                func check(_ phase: Double, scale: CGFloat = 1, rotation: CGFloat = 0, dy: CGFloat = 0) {
                    let transform = MenuIconFrame(preset: preset, state: .idle, activity: action,
                                                  phase: phase, reduceMotion: false).transform
                    let label = "\(preset) \(action) at \(phase)"
                    XCTAssertEqual(hypot(transform.a, transform.b), scale, accuracy: 0.0001, label)
                    XCTAssertEqual(atan2(transform.b, transform.a) * 180 / .pi, rotation, accuracy: 0.05, label)
                    XCTAssertEqual(origin.applying(transform).x, origin.x, accuracy: 0.0001, label)
                    XCTAssertEqual(origin.applying(transform).y - origin.y, dy, accuracy: 0.0001, label)
                }
                if bow {
                    check(0)
                    check(0.13, rotation: -4)
                    // Halfway to the next pose, CSS ease has covered 80.24% of the turn.
                    check(0.285, rotation: -4 + 35 * 0.8024)
                    check(0.44, rotation: 31)
                    check(0.54, rotation: 29)
                    check(0.86, rotation: -2)
                } else if preset == .fox && [.copy, .resume].contains(action) {
                    check(0.28, rotation: 9, dy: 0.96)
                    check(0.64, rotation: -5, dy: -1.44)
                } else if preset == .paws && [.capture, .paste, .pin].contains(action) {
                    check(0, scale: 1.12, dy: -2.88)
                    check(0.45, scale: 0.9, dy: 1.2)
                    check(0.72, scale: 1.04, dy: -0.48)
                } else if action == .unpin || action == .unlock {
                    check(0.4, dy: -3.36)
                } else {
                    check(0.4, scale: 1.22)
                }
                check(1)
            }
        }
    }

    func testFoxBowStaysInsideItsImageWithAGreenEye() throws {
        for dark in [false, true] {
            for (size, scale) in [(22, 1), (22, 2), (82, 2)] {
                let resting = try raster(.fox, .capture, dark: dark, size: size, scale: scale)
                for step in 0...50 {
                    let phase = Double(step) / 50
                    let frame = try raster(.fox, .capture, dark: dark, phase: phase, size: size, scale: scale)
                    let label = "dark=\(dark) \(size)pt @\(scale)x at \(phase)"
                    XCTAssertTrue(frame.hasClearBorder, label)
                    // A clipped turn would lose ink. A whole one keeps its area.
                    XCTAssertEqual(frame.coverage, resting.coverage, accuracy: resting.coverage * 0.03, label)
                    XCTAssertTrue(frame.hasChroma(for: .capture), label)
                }
                let bowed = try raster(.fox, .capture, dark: dark, phase: 0.44, size: size, scale: scale)
                XCTAssertFalse(bowed.bytes == resting.bytes)
                let still = try raster(.fox, .capture, dark: dark, phase: 0.44, reduced: true,
                                       size: size, scale: scale)
                XCTAssertTrue(still.bytes == resting.bytes, "Reduce Motion keeps the green eye still")
            }
        }
    }

    func testOnlyThePawsActionBadgeMovedOnThePad() throws {
        let action = try XCTUnwrap(MenuIconFrame(preset: .paws, state: .idle, activity: .pin,
                                                 phase: 1, reduceMotion: true).badge)
        XCTAssertEqual(action.midX, 12, accuracy: 0.0001)
        XCTAssertEqual(action.midY, 16.2, accuracy: 0.0001)
        XCTAssertEqual(action.width, 6, accuracy: 0.0001)
        let resting = try XCTUnwrap(MenuIconFrame(preset: .paws, state: .paused, activity: nil,
                                                  phase: 1, reduceMotion: true).badge)
        XCTAssertEqual(resting.midY, 16.08, accuracy: 0.0001)
        XCTAssertEqual(resting.width, 6.72, accuracy: 0.0001)
    }

    func testAllActionsHaveDistinctColoredMenuAndEnlargedImagesInBothAppearances() throws {
        for preset in presets {
            for dark in [false, true] {
                for (size, scale) in [(22, 1), (22, 2), (82, 2)] {
                    let idle = try raster(preset, dark: dark, size: size, scale: scale)
                    var seen: Set<[UInt8]> = [idle.bytes]
                    for action in actions {
                        let label = "\(preset) \(action) dark=\(dark) \(size)pt @\(scale)x"
                        let held = try raster(preset, action, dark: dark, size: size, scale: scale)
                        XCTAssertTrue(seen.insert(held.bytes).inserted, label)
                        XCTAssertTrue(held.hasChroma(for: action), label)
                        if size == 82 {
                            try checkMark(held, preset, action, dark: dark)
                        }
                        if size == 22 && scale == 2 {
                            for phase in [0.0, 0.45] {
                                let active = try raster(preset, action, dark: dark, phase: phase)
                                XCTAssertTrue(active.hasChroma(for: action), "\(label) phase \(phase)")
                                if phase == 0.45 { XCTAssertFalse(active.bytes == held.bytes, label) }
                                let reduced = try raster(preset, action, dark: dark, phase: phase, reduced: true)
                                XCTAssertTrue(reduced.bytes == held.bytes, "\(label) reduced motion")
                            }
                        }
                    }
                }
            }
        }
    }

    func testPawPrintPeakLeavesInkAroundTheBadge() throws {
        for dark in [false, true] {
            let peak = try raster(.paws, .pin, dark: dark, phase: 0.45, size: 82)
            // The pad moves with the print (90% scale, 5% down) at the badge's 110% peak.
            let y: CGFloat = 12 + 0.9 * (16.2 - 12) + 1.2
            for side: CGFloat in [-1, 1] {
                XCTAssertTrue(peak.matches(dark ? 0x0e1620 : 0xf4f7fb, 12 + side * 0.9 * 3.0, y))
                XCTAssertTrue(peak.matches(dark ? 0xf2f7ff : 0x192537, 12 + side * 0.9 * 3.7, y))
            }
            // The narrowest rim is under the badge, where the pad ends at 20.
            XCTAssertTrue(peak.matches(dark ? 0xf2f7ff : 0x192537, 12, 12 + 0.9 * (19.75 - 12) + 1.2))
        }
    }

    func testRestingSilhouetteAndCaptureDetails() throws {
        for dark in [false, true] {
            let ink = dark ? 0xf2f7ff : 0x192537
            let fox = try raster(.fox, dark: dark, size: 82)
            XCTAssertTrue(fox.matches(ink, 21, 13.5))
            XCTAssertTrue(fox.matches(ink, 9.5, 20.5))
            XCTAssertEqual(fox.pixel(8, 7).alpha, 0, "Ear cutout")
            XCTAssertEqual(fox.pixel(14.55, 11.05).alpha, 0, "Eye cutout")
            let paw = try raster(.paws, dark: dark, size: 82)
            let lit = try raster(.paws, .capture, dark: dark, size: 82)
            for (x, y) in [(4.3, 10.0), (9.3, 6.0), (14.7, 6.0), (19.7, 10.0)] {
                XCTAssertTrue(paw.matches(ink, x, y))
                XCTAssertTrue(lit.matches(0x20ba5b, x, y))
            }
            XCTAssertTrue(lit.matches(ink, 12, 16))
            let clipboard = try raster(.clipboard, dark: dark, size: 82)
            XCTAssertTrue(clipboard.matches(ink, 12, 4))
            XCTAssertTrue(clipboard.matches(ink, 12, 14.5))
            XCTAssertEqual(clipboard.pixel(12, 17).alpha, 0)
        }
    }

    func testSteadySignalsRemainDistinctAndIndependentOfPhase() throws {
        let states: [MenuBarIconState] = [.idle, .paused, .recording, .masked, .locked, .capturing,
                                         .syncBusy, .updateAvailable, .noticeAdvisory, .noticePermission]
        for preset in presets {
            for dark in [false, true] {
                var seen = Set<[UInt8]>()
                for state in states {
                    let resting = try raster(preset, state: state, dark: dark)
                    let early = try raster(preset, state: state, dark: dark, phase: 0)
                    XCTAssertTrue(seen.insert(resting.bytes).inserted, "\(preset) \(state)")
                    XCTAssertTrue(resting.bytes == early.bytes)
                    if state == .recording || state == .noticePermission {
                        XCTAssertTrue(resting.contains { $0.red > $0.green + 50 && $0.red > $0.blue + 50 })
                    }
                    if state == .capturing {
                        let capture = try raster(preset, .capture, dark: dark)
                        XCTAssertTrue(capture.bytes == resting.bytes)
                    }
                }
            }
        }
    }

    private func referenceBadge(_ preset: MenuIconPreset, _ action: Activity)
        -> (x: CGFloat, y: CGFloat, side: CGFloat)? {
        if action == .capture { return preset == .clipboard ? (19.2, 4.32, 10.08) : nil }
        switch preset {
        case .fox: return (19.68, 19.92, 12.48)
        case .paws: return (12, 16.2, 6)
        case .clipboard: return (19.44, 18, 13.92)
        }
    }

    // Sample a feature of each original 24-unit action path, independently of the drawing code.
    private func checkMark(_ image: Raster, _ preset: MenuIconPreset, _ action: Activity, dark: Bool) throws {
        let mark: (x: CGFloat, y: CGFloat)
        switch action {
        case .capture:
            switch preset {
            case .fox: XCTAssertTrue(image.matches(0x20ba5b, 14.55, 11.05))
            case .paws: XCTAssertTrue(image.matches(0x20ba5b, 4.3, 10))
            case .clipboard: XCTAssertTrue(image.matches(0x20ba5b, 19.2, 4.32))
            }
            return
        case .paste: mark = (13, 14)
        case .copy: mark = (4, 10)
        case .pin: mark = (16, 8)
        case .unpin: mark = (5, 5)
        case .delete: mark = (12, 7)
        case .lock: mark = (16, 9)
        case .unlock: mark = (12, 3)
        case .pause: mark = (8, 12)
        case .resume: mark = (10, 12)
        case .warning: mark = (12, 12)
        }
        let color: Int = switch action {
        case .pin, .unpin: dark ? 0xa5ddff : 0x145581
        case .warning: dark ? 0xffbc5f : 0xbc6400
        default: dark ? 0x8bceff : 0x105da7
        }
        let badge = try XCTUnwrap(referenceBadge(preset, action))
        let unit = badge.side * 0.95 / 24
        XCTAssertTrue(image.matches(color, badge.x + (mark.x - 12) * unit, badge.y + (mark.y - 12) * unit),
                      "\(preset) \(action) dark=\(dark)")
    }

    private func raster(_ preset: MenuIconPreset, _ action: Activity? = nil, state: MenuBarIconState = .idle,
                        dark: Bool, phase: Double = 1, reduced: Bool = false,
                        size: Int = 22, scale: Int = 2) throws -> Raster {
        let image = MenuIconRenderer.image(preset: preset, state: state, activity: action, phase: phase,
                                           reduceMotion: reduced, dark: dark, size: CGFloat(size))
        XCTAssertFalse(image.isTemplate)
        XCTAssertEqual(image.size, NSSize(width: CGFloat(size), height: CGFloat(size)))
        let rep = try XCTUnwrap(image.representations.compactMap { $0 as? NSBitmapImageRep }
            .first { $0.pixelsWide == size * scale && $0.pixelsHigh == size * scale })
        let canvas = MenuIconFrame(preset: preset, state: .idle, activity: nil, phase: 1, reduceMotion: true).canvas
        return try Raster(try XCTUnwrap(rep.cgImage), canvas: canvas)
    }
}

private struct Raster {
    typealias Pixel = (red: Int, green: Int, blue: Int, alpha: Int)
    let bytes: [UInt8]
    let width: Int
    let canvas: CGRect

    init(_ image: CGImage, canvas: CGRect) throws {
        self.canvas = canvas
        width = image.width
        let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let context = try XCTUnwrap(CGContext(data: nil, width: image.width, height: image.height,
                                              bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: flags))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        bytes = Array(UnsafeBufferPointer(start: data, count: image.width * image.height * 4))
    }

    var coverage: Double {
        stride(from: 3, to: bytes.count, by: 4).reduce(0) { $0 + Double(bytes[$1]) / 255 }
    }

    var hasClearBorder: Bool {
        let height = bytes.count / 4 / width
        return (0..<height).allSatisfy { row in
            (0..<width).allSatisfy { column in
                (row > 0 && row < height - 1 && column > 0 && column < width - 1)
                    || rgba((row * width + column) * 4).alpha == 0
            }
        }
    }

    func pixel(_ x: CGFloat, _ y: CGFloat) -> Pixel {
        let column = Int((x - canvas.minX) * CGFloat(width) / canvas.width)
        let row = Int((y - canvas.minY) * CGFloat(width) / canvas.width)
        return rgba((row * width + column) * 4)
    }

    func matches(_ rgb: Int, _ x: CGFloat, _ y: CGFloat) -> Bool {
        let p = pixel(x, y)
        return p.alpha > 240 && abs(p.red - (rgb >> 16)) < 20 &&
            abs(p.green - ((rgb >> 8) & 255)) < 20 && abs(p.blue - (rgb & 255)) < 20
    }

    func contains(_ predicate: (Pixel) -> Bool) -> Bool {
        stride(from: 0, to: bytes.count, by: 4).contains { predicate(rgba($0)) }
    }

    func hasChroma(for action: MenuBarController.Activity) -> Bool {
        switch action {
        case .capture: contains { $0.green > $0.red + 40 && $0.green > $0.blue + 20 }
        case .warning: contains { $0.red > $0.blue + 30 }
        default: contains { $0.blue > $0.red + 33 }
        }
    }

    private func rgba(_ index: Int) -> Pixel {
        (Int(bytes[index]), Int(bytes[index + 1]), Int(bytes[index + 2]), Int(bytes[index + 3]))
    }
}
