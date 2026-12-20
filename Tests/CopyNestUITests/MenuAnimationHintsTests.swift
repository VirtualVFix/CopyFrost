// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import CopyNestUI

@MainActor
final class MenuAnimationHintsTests: XCTestCase {
    func testEveryActivityHasALabeledReplayAndProductionBadge() throws {
        let examples = MenuAnimationExample.all
        XCTAssertEqual(examples.map(\.activity), MenuBarController.Activity.allCases)
        let names = ["capture", "paste", "copy", "pin", "unpin", "delete",
                     "lock", "unlock", "pause", "resume", "warning"]
        XCTAssertEqual(examples.map(\.id), names.map { "animation.example." + $0 })
        for example in examples {
            XCTAssertFalse(example.title.isEmpty)
            XCTAssertFalse(example.hint.isEmpty)
            let frame = example.frame(phase: 0, reduceMotion: false)
            let badge = try XCTUnwrap(frame.badge)
            if example.activity == .capture {
                XCTAssertEqual(frame.base, MenuBarIconState.capturing.symbol.base)
                XCTAssertEqual(badge, MenuBarIconState.capturing.symbol.badge)
            } else {
                XCTAssertEqual(frame.base, MenuBarIconState.idle.symbol.base)
                XCTAssertEqual(badge.symbol, example.activity.symbol)
                XCTAssertEqual(badge.corner, .bottomTrailing)
                let amber = [MenuBarController.Activity.pin, .unpin, .warning].contains(example.activity)
                XCTAssertEqual(badge.tint, amber ? .advisory : .accent)
            }
        }
    }

    func testOneShotMatchesProductionPeakDurationAndRestingState() {
        for example in MenuAnimationExample.all {
            let timeline = KeyframeTimeline(initialValue: 1.0) { example.keyframes }
            let duration = example.activity == .capture || example.activity == .copy ? 0.35 : 0.52
            XCTAssertEqual(timeline.duration, duration, accuracy: 0.0001)
            XCTAssertGreaterThan(timeline.value(progress: 0.2), 0.2)
            XCTAssertLessThan(timeline.value(progress: 0.7), 0.7)
            let phase = timeline.value(time: duration * 0.4)
            XCTAssertEqual(phase, 0.4, accuracy: 0.0001)
            let peak = example.frame(phase: phase, reduceMotion: false)
            let lifts = example.activity == .unpin || example.activity == .unlock
            XCTAssertEqual(peak.scale, lifts ? 1 : 1.22, accuracy: 0.0001)
            XCTAssertEqual(peak.lift, lifts ? 3 : 0, accuracy: 0.0001)
            let end = example.frame(phase: timeline.value(progress: 1), reduceMotion: false)
            XCTAssertEqual(end.scale, 1)
            XCTAssertEqual(end.lift, 0)
            let resting: MenuBarIconState = switch example.activity {
            case .lock: .locked
            case .pause: .paused
            default: .idle
            }
            XCTAssertEqual(end.base, resting.symbol.base)
            XCTAssertEqual(end.badge, resting.symbol.badge)
        }
    }

    func testLargeExampleKeepsTheActionVisibleAfterReplayingWithoutMoving() {
        for example in MenuAnimationExample.all {
            for reduced in [false, true] {
                let start = example.frame(phase: 0, reduceMotion: reduced)
                let end = example.frame(phase: 1, reduceMotion: reduced, keepBadge: true)
                XCTAssertEqual(end.base, start.base)
                XCTAssertEqual(end.badge, start.badge)
                XCTAssertNotNil(end.badge)
                XCTAssertEqual(end.scale, 1)
                XCTAssertEqual(end.lift, 0)
            }
        }
    }

    func testReduceMotionKeepsGlyphChangesWithoutScaleOrLift() {
        for example in MenuAnimationExample.all {
            for phase in [0.0, 0.4, 0.9, 1.0] {
                let normal = example.frame(phase: phase, reduceMotion: false)
                let reduced = example.frame(phase: phase, reduceMotion: true)
                XCTAssertEqual(reduced.base, normal.base)
                XCTAssertEqual(reduced.badge, normal.badge)
                XCTAssertEqual(reduced.scale, 1)
                XCTAssertEqual(reduced.lift, 0)
            }
        }
    }

    func testGeneralHintAndPopoverFitCompactSettings() {
        let hint = MenuAnimationHints().frame(width: 380).fixedSize(horizontal: false, vertical: true)
        let row = NSHostingView(rootView: hint)
        XCTAssertGreaterThanOrEqual(row.fittingSize.height, 28)
        XCTAssertLessThanOrEqual(row.fittingSize.height, 54)
        let examples = NSHostingView(rootView: MenuAnimationExamples().fixedSize())
        XCTAssertEqual(examples.fittingSize.width, 360)
        XCTAssertLessThanOrEqual(examples.fittingSize.height, 360)
    }
}
