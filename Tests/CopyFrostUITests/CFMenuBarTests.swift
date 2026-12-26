// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import Combine
import CopyFrostCore
import XCTest
@testable import CopyFrostUI

@MainActor
final class CFMenuBarTests: XCTestCase {
    func testCopyFrostCommandsInFallbackMenuAndLockedPopover() {
        let fallback = MenuBarPopoverModel.allApplicationCommands
        let locked = MenuBarPopoverModel(isLocked: true).applicationCommands

        XCTAssertEqual(fallback.map(\.action), [.whatsNew, .openSetup, .about, .quit])
        XCTAssertEqual(locked.map(\.action), [.whatsNew, .openSetup, .quit])
        XCTAssertEqual(locked.first?.title, "What’s New")

        XCTAssertEqual(fallback.map(\.title),
                       ["What’s New", "Set Up CopyFrost…", "About CopyFrost", "Quit CopyFrost"])
        XCTAssertEqual(locked.map(\.title), ["What’s New", "Set Up CopyFrost…", "Quit CopyFrost"])
    }

    @MainActor
    private final class Clock {
        var now: TimeInterval = 0
        var reduced = false
        let frames = PassthroughSubject<Void, Never>()
        var delays: [TimeInterval] = []
        var completions: [@MainActor () -> Void] = []
        var cancelled: Set<Int> = []

        func schedule(_ delay: TimeInterval, _ finish: @escaping @MainActor () -> Void) -> AnyCancellable {
            let index = completions.count
            delays.append(delay)
            // Deliberately keep cancelled callbacks so tests can deliver them out of order.
            completions.append(finish)
            return AnyCancellable { [weak self] in
                MainActor.assumeIsolated { _ = self?.cancelled.insert(index) }
            }
        }

        func finish(_ index: Int) throws {
            guard completions.indices.contains(index) else { return XCTFail("Missing pulse \(index)") }
            completions[index]()
        }
    }

    private func withButton(
        _ body: (MenuBarController, NSStatusBarButton, Clock) throws -> Void
    ) throws {
        _ = NSApplication.shared
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        defer { NSStatusBar.system.removeStatusItem(item) }
        let button = try XCTUnwrap(item.button)
        button.appearance = NSAppearance(named: .aqua)
        let clock = Clock()
        let controller = MenuBarController(
            statusItem: item, pulse: { clock.schedule($0, $1) },
            uptime: { clock.now }, reduceMotion: { clock.reduced },
            frames: clock.frames.eraseToAnyPublisher(),
            onAction: { _ in XCTFail("Drawing an icon must never perform a command") }
        )
        try body(controller, button, clock)
        XCTAssertTrue(item.button === button)
        XCTAssertNil(item.menu)
    }

    private func feed(
        _ menu: MenuBarController, preset: MenuIconPreset = .fox, enabled: Bool = true,
        paused: Bool = false, locked: Bool = false, recording: Bool = false, masked: Bool = false,
        notice: NoticeSeverity? = nil, update: Bool = false, count: Int = 0
    ) {
        menu.updateState(
            itemCount: count, paused: paused, isLocked: locked, isMaskedForRecording: masked,
            updateAvailable: update, badgeSeverity: notice, isRecordingDetected: recording,
            menuIconPreset: preset, animationsEnabled: enabled
        )
    }

    func testRestrictedMenuAfterAuthenticationKeepsLockBadgeWithAnAccurateLabel() throws {
        try withButton { menu, button, clock in
            for locked in [true, false, true] {
                menu.updateState(itemCount: 0, paused: false, isLocked: true,
                                 isMaskedForRecording: false, updateAvailable: false, historyLocked: locked)
                try assertIcon(button, state: .locked)
                let expected = locked ? "CopyFrost, History locked" : "CopyFrost, Menu previews locked"
                XCTAssertEqual(button.accessibilityLabel(), expected)
                menu.pulseAction(.unlock)
                XCTAssertEqual(button.accessibilityLabel(), expected)
                XCTAssertTrue(clock.delays.isEmpty)
            }
        }
    }

    func testFullStorageCannotAnnounceCaptureResumedOrKeepAPendingResume() throws {
        try withButton { menu, button, clock in
            @MainActor func full() {
                menu.updateState(itemCount: 0, paused: false, isLocked: false,
                                 isMaskedForRecording: false, updateAvailable: false, historyFull: true)
            }
            feed(menu)
            menu.pulseAction(.resume)
            XCTAssertEqual(button.accessibilityLabel(), "CopyFrost, Capture resumed")
            full()
            XCTAssertNotEqual(button.accessibilityLabel(), "CopyFrost, Capture resumed")
            menu.pulseAction(.resume)
            XCTAssertEqual(clock.delays, [0.52])
            try assertIcon(button)
            try clock.finish(0)
            XCTAssertNotEqual(button.accessibilityLabel(), "CopyFrost, Capture resumed")
            feed(menu)
            menu.pulseAction(.resume)
            XCTAssertEqual(clock.delays, [0.52, 0.52])
        }
    }

    #if COPYFROST_AUTO_PASTE
    func testPasteFeedbackDescribesTheCommandTheAppActuallySent() throws {
        try withButton { menu, button, _ in
            feed(menu)
            menu.pulseAction(.paste)
            XCTAssertEqual(button.accessibilityLabel(), "CopyFrost, Paste command sent")
        }
        let example = try XCTUnwrap(MenuAnimationExample.all.first { $0.activity == .paste })
        XCTAssertEqual(example.hint(for: .fox), "The return arrow means CopyFrost sent the Paste command.")
    }
    #endif

    // Compare the image actually installed by applyIcon against an independently selected
    // renderer request. Artwork geometry and colors are covered by the renderer's tests.
    private func assertIcon(
        _ button: NSStatusBarButton, preset: MenuIconPreset = .fox, state: MenuBarIconState = .idle,
        activity: MenuBarController.Activity? = nil, phase: Double = 1,
        reduced: Bool = false, dark: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let actual = try XCTUnwrap(button.image, file: file, line: line)
        button.effectiveAppearance.performAsCurrentDrawingAppearance {
            let expected = MenuIconRenderer.image(
                preset: preset, state: state, activity: activity, phase: phase,
                reduceMotion: reduced, dark: dark, size: 22
            )
            let pixels = actual.tiffRepresentation
            XCTAssertNotNil(pixels, file: file, line: line)
            XCTAssertEqual(pixels, expected.tiffRepresentation, file: file, line: line)
        }
        XCTAssertEqual(actual.size, NSSize(width: 22, height: 22), file: file, line: line)
        if activity != nil { XCTAssertFalse(actual.isTemplate, file: file, line: line) }
    }

    func testLivePresetsAndActionsUseSharedFramesAndDeadlines() throws {
        try withButton { menu, button, clock in
            try assertIcon(button)
            XCTAssertEqual(button.toolTip, "CopyFrost")
            XCTAssertEqual(button.accessibilityLabel(), "CopyFrost")
            let actions: [(MenuBarController.Activity, String)] = [
                (.capture, "Captured"), (.paste, "Paste command sent"), (.copy, "Copied"), (.pin, "Pinned"),
                (.unpin, "Unpinned"), (.delete, "Deleted"), (.lock, "History locked"),
                (.unlock, "History unlocked"), (.pause, "Capture paused"),
                (.resume, "Capture resumed"), (.warning, "Warning")
            ]
            for preset in [MenuIconPreset.fox, .paws, .clipboard] {
                feed(menu, preset: preset, count: 937)
                try assertIcon(button, preset: preset)
                for (action, status) in actions {
                    clock.now = 0
                    let index = clock.delays.count
                    if action == .capture { menu.pulseCapture() } else { menu.pulseAction(action) }
                    let usual: TimeInterval = action == .capture || action == .copy ? 0.35 : 0.52
                    let duration = preset == .fox && action == .capture ? 0.56 : usual
                    XCTAssertEqual(clock.delays.last, duration)
                    XCTAssertEqual(button.accessibilityLabel(), "CopyFrost, \(status)")
                    let state: MenuBarIconState = action == .capture ? .capturing : .idle
                    try assertIcon(button, preset: preset, state: state, activity: action, phase: 0)
                    clock.now = duration * 0.4
                    clock.frames.send(())
                    try assertIcon(button, preset: preset, state: state, activity: action, phase: 0.4)
                    try clock.finish(index)
                    try assertIcon(button, preset: preset)
                    XCTAssertEqual(button.accessibilityLabel(), "CopyFrost")
                }
            }
            XCTAssertEqual(clock.delays.count, 33)
        }
    }

    func testStaleCallbacksCannotClearRepeatedActionOrRestorePreviousPreset() throws {
        try withButton { menu, button, clock in
            menu.pulseAction(.pin)
            menu.pulseAction(.pin)
            XCTAssertTrue(clock.cancelled.contains(0))
            try clock.finish(0)
            clock.now = 0.26
            clock.frames.send(())
            try assertIcon(button, activity: .pin, phase: 0.5)
            feed(menu, preset: .paws, paused: true)
            XCTAssertTrue(clock.cancelled.contains(1))
            try assertIcon(button, preset: .paws, state: .paused)
            menu.pulseAction(.copy)
            try clock.finish(1)
            try assertIcon(button, preset: .paws, state: .paused, activity: .copy, phase: 0)
            feed(menu, preset: .paws, recording: true, masked: true)
            try clock.finish(2)
            try assertIcon(button, preset: .paws, state: .recording)
            XCTAssertEqual(button.accessibilityLabel(), "CopyFrost, Screen recording detected")
            feed(menu, preset: .paws, masked: true, update: true)
            try assertIcon(button, preset: .paws, state: .masked)
            XCTAssertEqual(button.accessibilityLabel(), "CopyFrost, Records masked")
        }
    }

    func testAnimationGateCancelsAndNeverReplaysSuppressedActions() throws {
        try withButton { menu, button, clock in
            menu.pulseCapture()
            feed(menu, enabled: false, paused: true)
            XCTAssertTrue(clock.cancelled.contains(0))
            for action in MenuBarController.Activity.allCases { menu.pulseAction(action) }
            try assertIcon(button, state: .paused)
            feed(menu, enabled: false, notice: .advisory)
            feed(menu, notice: .advisory)
            try clock.finish(0)
            try assertIcon(button, state: .noticeAdvisory)
            XCTAssertEqual(clock.delays, [0.56])
            feed(menu, update: true)
            try assertIcon(button, state: .updateAvailable)
        }
    }

    func testActiveWarningsDoNotRepeatOrHidePermissionAndLock() throws {
        try withButton { menu, button, clock in
            feed(menu, notice: .advisory)
            feed(menu, notice: .advisory, count: 3)
            feed(menu)
            XCTAssertTrue(clock.delays.isEmpty)
            feed(menu, notice: .advisory)
            feed(menu, notice: .advisory, count: 4)
            XCTAssertEqual(clock.delays, [0.52])
            try assertIcon(button, state: .noticeAdvisory, activity: .warning, phase: 0)
            feed(menu, recording: true, masked: true, notice: .permission)
            menu.pulseAction(.delete)
            try clock.finish(0)
            try assertIcon(button, state: .noticePermission)
            XCTAssertEqual(button.accessibilityLabel(), "CopyFrost, Action needed")
            menu.pulseCapture()
            try assertIcon(button, state: .capturing, activity: .capture, phase: 0)
            feed(menu, locked: true, notice: .permission)
            menu.pulseAction(.unlock)
            try clock.finish(1)
            try assertIcon(button, state: .locked)
            XCTAssertEqual(button.accessibilityLabel(), "CopyFrost, History locked")
            XCTAssertEqual(clock.delays, [0.52, 0.56])
        }
    }

    func testActionOwnerSendsLockPauseAndTheirInversesOnce() throws {
        try withButton { menu, button, clock in
            feed(menu)
            menu.pulseAction(.lock)
            feed(menu, locked: true)
            try assertIcon(button, state: .locked, activity: .lock, phase: 0)
            try clock.finish(0)
            try assertIcon(button, state: .locked)
            feed(menu)
            menu.pulseAction(.unlock)
            try assertIcon(button, activity: .unlock, phase: 0)
            menu.pulseAction(.pause)
            feed(menu, paused: true)
            try clock.finish(1)
            try assertIcon(button, state: .paused, activity: .pause, phase: 0)
            try clock.finish(2)
            try assertIcon(button, state: .paused)
            menu.pulseAction(.resume)
            feed(menu)
            try assertIcon(button, activity: .resume, phase: 0)
            try clock.finish(3)
            try assertIcon(button)
            XCTAssertEqual(clock.delays, [0.52, 0.52, 0.52, 0.52])
        }
    }

    func testWarningReturnsToActiveNoticeAndClearingItCancelsTheMark() throws {
        try withButton { menu, button, clock in
            feed(menu, notice: .permission)
            feed(menu, notice: .advisory)
            clock.now = 0.52
            clock.frames.send(())
            try assertIcon(button, state: .noticeAdvisory, activity: .warning)
            try clock.finish(0)
            feed(menu, notice: .advisory, count: 8)
            try assertIcon(button, state: .noticeAdvisory)
            XCTAssertEqual(button.accessibilityLabel(), "CopyFrost, Notice")
            feed(menu)
            feed(menu, notice: .advisory)
            feed(menu, masked: true)
            XCTAssertEqual(clock.delays, [0.52, 0.52])
            XCTAssertTrue(clock.cancelled.contains(1))
            try clock.finish(1)
            try assertIcon(button, state: .masked)
        }
    }

    func testDisplayChangesKeepDeadlineAndButtonRouting() throws {
        try withButton { menu, button, clock in
            let selector = try XCTUnwrap(button.action)
            let key = button.keyEquivalent
            let modifiers = button.keyEquivalentModifierMask
            menu.pulseAction(.paste)
            clock.now = 0.26
            clock.frames.send(())
            try assertIcon(button, activity: .paste, phase: 0.5)
            button.appearance = NSAppearance(named: .darkAqua)
            clock.reduced = true
            menu.refreshIconDisplay()
            try assertIcon(button, activity: .paste, reduced: true, dark: true)
            let held = button.image
            clock.frames.send(())
            XCTAssertTrue(button.image === held)
            clock.reduced = false
            menu.refreshIconDisplay()
            try assertIcon(button, activity: .paste, phase: 0.5, dark: true)
            XCTAssertTrue(button.target === menu)
            XCTAssertEqual(button.action, selector)
            XCTAssertEqual(button.keyEquivalent, key)
            XCTAssertEqual(button.keyEquivalentModifierMask, modifiers)
            XCTAssertTrue(button.isEnabled)
            let clicks: NSEvent.EventTypeMask = [.leftMouseUp, .rightMouseUp]
            XCTAssertEqual(UInt64(button.sendAction(on: clicks)), clicks.rawValue)
            XCTAssertFalse(menu.isPopoverShown)
            XCTAssertEqual(clock.delays, [0.52])
            try clock.finish(0)
            try assertIcon(button, dark: true)
        }
    }
}
#endif
