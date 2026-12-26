// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class MenuAnimationHintsTests: XCTestCase {
    func testEveryActivityHasALabeledReplayAndProductionBadge() throws {
        let examples = MenuAnimationExample.all
        let paste = AppSettings.offersAutoPaste
        XCTAssertEqual(examples.map(\.activity), MenuBarController.Activity.allCases.filter { paste || $0 != .paste })
        let names = ["capture", "paste", "copy", "pin", "unpin", "delete",
                     "lock", "unlock", "pause", "resume", "warning"].filter { paste || $0 != "paste" }
        XCTAssertEqual(examples.map(\.id), names.map { "animation.example." + $0 })
        XCTAssertEqual(examples.map(\.title), names.map { $0.capitalized })
        XCTAssertEqual(MenuAnimationExample.capture.hint(for: .fox),
                       "The fox dips her head to pick up the new item. Her eye glows green.")
        XCTAssertEqual(MenuAnimationExample.capture.hint(for: .paws), "All four toes turn green on capture.")
        XCTAssertEqual(MenuAnimationExample.capture.hint(for: .clipboard), "A green dot confirms a new capture.")
        for preset in MenuIconPreset.allCases {
            for dark in [false, true] {
                let idle = MenuAnimationExample.Frame.idle.image(preset: preset, dark: dark, size: 22)
                let resting = try XCTUnwrap(idle.tiffRepresentation)
                for example in examples {
                    XCTAssertFalse(example.hint(for: preset).isEmpty)
                    let frame = example.frame(phase: 0, reduceMotion: true)
                    XCTAssertEqual(frame.state, .idle)
                    XCTAssertEqual(frame.activity, example.activity)
                    let image = frame.image(preset: preset, dark: dark, size: 22)
                    XCTAssertEqual(image.size, CGSize(width: 22, height: 22))
                    let pixels = try XCTUnwrap(image.tiffRepresentation)
                    XCTAssertNotEqual(pixels, resting, "\(preset) \(example.id)")
                    if [MenuBarController.Activity.capture, .pin, .unpin, .warning].contains(example.activity) {
                        XCTAssertFalse(image.isTemplate)
                        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: pixels))
                        XCTAssertTrue(hasMark(in: bitmap, action: example.activity, preset: preset),
                                      "\(preset) \(example.id), dark = \(dark)")
                    }
                }
            }
        }
    }

    private func hasMark(in bitmap: NSBitmapImageRep, action: MenuBarController.Activity,
                         preset: MenuIconPreset) -> Bool {
        let badgeRange = preset == .paws ? 0.35...0.65 : 0.6...1.0
        for x in 0..<bitmap.pixelsWide {
            let position = (Double(x) + 0.5) / Double(bitmap.pixelsWide)
            if action != .capture && !badgeRange.contains(position) { continue }
            for y in 0..<bitmap.pixelsHigh {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.alphaComponent > 0.4 else { continue }
                let red = color.redComponent, green = color.greenComponent, blue = color.blueComponent
                let isGreen = green > red + 0.15 && green > blue + 0.1
                let isAmber = red > green + 0.1 && green > blue + 0.1
                // The selected artwork uses blue pins in both appearances. Only warnings are amber.
                let isPin = blue > red + 0.135 && green > red + 0.06
                switch action {
                case .capture where isGreen, .warning where isAmber,
                     .pin where isPin, .unpin where isPin:
                    return true
                default: continue
                }
            }
        }
        return false
    }

    func testOneShotMatchesProductionPeakDurationAndRestingState() {
        for preset in MenuIconPreset.allCases {
            for example in MenuAnimationExample.all {
                let timeline = KeyframeTimeline(initialValue: 1.0) { example.keyframes(for: preset) }
                let usual = example.activity == .capture || example.activity == .copy ? 0.35 : 0.52
                let duration = preset == .fox && example.activity == .capture ? 0.56 : usual
                XCTAssertEqual(timeline.duration, duration, accuracy: 0.0001, "\(preset) \(example.id)")
                // The renderer applies the Fox, Paws and Clipboard curves to elapsed time.
                for progress in [0.13, 0.2, 0.28, 0.4, 0.44, 0.45, 0.54, 0.64, 0.72, 0.86, 0.999] {
                    let phase = timeline.value(time: duration * progress)
                    let active = example.frame(phase: phase, reduceMotion: false)
                    XCTAssertEqual(active.phase, progress, accuracy: 0.0001)
                    XCTAssertEqual(active.activity, example.activity)
                    XCTAssertEqual(active.state, .idle)
                    XCTAssertFalse(active.reduceMotion)
                }
                let end = example.frame(phase: timeline.value(progress: 1), reduceMotion: false)
                let resting: MenuBarIconState = switch example.activity {
                case .lock: .locked
                case .pause: .paused
                default: .idle
                }
                XCTAssertEqual(end.state, resting)
                XCTAssertNil(end.activity)
                XCTAssertEqual(end.phase, 1)
            }
        }
    }

    func testLargeExampleKeepsTheActionVisibleAfterReplayingWithoutMoving() throws {
        for example in MenuAnimationExample.all {
            for reduced in [false, true] {
                let end = example.frame(phase: 1, reduceMotion: reduced, keepBadge: true)
                XCTAssertEqual(end.state, .idle)
                XCTAssertEqual(end.activity, example.activity)
                XCTAssertEqual(end.phase, 1)
                XCTAssertEqual(end.reduceMotion, reduced)
            }
            let peak = example.frame(phase: 0.4, reduceMotion: false, keepBadge: true)
            let held = example.frame(phase: 1, reduceMotion: false, keepBadge: true)
            for preset in MenuIconPreset.allCases {
                let image = held.image(preset: preset, dark: false, size: 82)
                XCTAssertEqual(image.size, CGSize(width: 82, height: 82))
                let moving = peak.image(preset: preset, dark: false, size: 82)
                XCTAssertNotEqual(try XCTUnwrap(moving.tiffRepresentation), try XCTUnwrap(image.tiffRepresentation),
                                  "\(preset) \(example.id)")
            }
        }
    }

    func testReduceMotionKeepsGlyphChangesWithoutScaleOrLift() {
        for example in MenuAnimationExample.all {
            for phase in [0.0, 0.4, 0.9, 1.0] {
                let normal = example.frame(phase: phase, reduceMotion: false)
                let reduced = example.frame(phase: phase, reduceMotion: true)
                XCTAssertEqual(reduced.state, normal.state)
                XCTAssertEqual(reduced.activity, normal.activity)
                XCTAssertTrue(reduced.reduceMotion)
                XCTAssertEqual(reduced.phase, 1)
                XCTAssertEqual(reduced, example.frame(phase: phase, reduceMotion: false, animationsEnabled: false))
            }
        }
    }

    func testGeneralHintAndPopoverFitCompactSettings() {
        for preset in MenuIconPreset.allCases {
            let hint = MenuAnimationHints(preset: preset, scope: .general, animationsEnabled: true)
                .frame(width: 380).fixedSize(horizontal: false, vertical: true)
            let row = NSHostingView(rootView: hint)
            XCTAssertGreaterThanOrEqual(row.fittingSize.height, 28)
            XCTAssertLessThanOrEqual(row.fittingSize.height, 54)
            let examples = MenuAnimationExamples(preset: preset, animationsEnabled: true)
            let popover = NSHostingView(rootView: examples.fixedSize())
            XCTAssertEqual(popover.fittingSize.width, 360)
            XCTAssertLessThanOrEqual(popover.fittingSize.height, 360)
        }
    }
}
