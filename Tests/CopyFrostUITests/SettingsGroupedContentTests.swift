// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import os
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class SettingsGroupedContentTests: XCTestCase {
    func testCaptureOpensWithLimitsAndWithoutOtherPanes() throws {
        try checkInitial(.capture, "limits", showing: ["History size", "History storage"],
                         hiding: ["Proxy copy", "Menu bar", "Never capture from these apps"])
    }

    func testCaptureOffersNoCleanupEntryWithoutAController() {
        var settings = AppSettings.default
        settings.deniedBundleIDs = []
        let pane = SettingsView(settings: .constant(settings), recordingAccessGranted: { false })
            .detail(for: .capture)
            .environment(\.settingsPart, "limits")
        checkHeading("History size", in: pane)
        checkHeading("History storage", in: pane, visible: false)
    }

    func testGeneralOpensWithSetupAndFilesOnly() throws {
        try checkInitial(.general, "setup", showing: ["Get started", "Save to File"],
                         hiding: ["General", "Menu bar", "Reset"])
    }

    func testSecurityOpensWithRecordingOnly() throws {
        try checkInitial(.security, "recording", showing: ["Screen recording"],
                         hiding: ["Lock and authentication", "Expiration by type", "Protected items"])
    }

    func testKeyboardOpensWithGlobalAndNumberedShortcutsOnly() throws {
        try checkInitial(.keyboard, "keys", showing: ["Global shortcuts", "Numbered copy"],
                         hiding: ["In the panel"])
    }

    #if COPYFROST_AUTO_PASTE
    func testNumberedShortcutHelpFollowsDeliveryAndKeepsReboundKeys() throws {
        for (switchedOn, allowed) in [(true, true), (true, false), (false, true)] {
            let automatic = switchedOn && allowed
            var settings = AppSettings.default
            settings.autoPasteEnabled = switchedOn
            settings.shortcuts.bindings[.numbered] = LocalShortcut(key: "1–9", modifiers: .control)
            let pane = SettingsView(settings: .constant(settings), recordingAccessGranted: { false },
                                    pasteAccessGranted: { allowed })
                .detail(for: .keyboard)
                .environment(\.settingsPart, "keys")
                .environment(\.locale, Locale(identifier: "zz"))
            checkHeading("Global shortcuts", in: pane)
            // Search still leads here by this name while the heading says Copy.
            checkHeading("Numbered paste", in: pane)
            checkHeading("Numbered copy", in: pane, visible: !automatic)
            XCTAssertEqual(settings.shortcuts[.numbered].label, "⌃1–9")
            XCTAssertTrue(settings.shortcuts.matches(.numbered, key: "9", modifiers: .control))
            XCTAssertFalse(settings.shortcuts.matches(.numbered, key: "9", modifiers: .command))
            let wording = DeliveryWording(autoPasteEnabled: automatic)
            let verb = automatic ? "Paste" : "Copy"
            XCTAssertEqual(wording.shortcutTitle(.numbered), "\(verb) items 1–9")
            XCTAssertEqual(wording.shortcutTitle(.numberedPlain), "\(verb) items 1–9 as text")
        }
    }
    #endif

    func testPeekGuidanceDescribesLayoutsAndKeepsTheReboundShortcut() {
        var preferences = ShortcutPreferences()
        preferences.bindings[.peek] = LocalShortcut(key: "space", modifiers: .shift)
        for locale in ["en", "zz"] {
            for enabled in [true, false] {
                let pane = LocalShortcutSettings(preferences: .constant(preferences), peekEnabled: enabled)
                    .environment(\.settingsPart, "panel")
                    .environment(\.locale, Locale(identifier: locale))
                checkHeading("In the panel", in: pane)
                checkHeading("Numbered paste", in: pane, visible: false)
                XCTAssertEqual(preferences[.peek].label, "⇧Space")
                XCTAssertTrue(preferences.matches(.peek, key: "space", modifiers: .shift))
                XCTAssertFalse(preferences.matches(.peek, key: "space", modifiers: []))
            }
        }
    }

    func testStandaloneContentKeepsOtherPanesAvailable() {
        var settings = AppSettings.default
        settings.deniedBundleIDs = []
        let capture = CaptureTab(settings: .constant(settings))
        for heading in ["History size", "Proxy copy", "Menu bar", "Never capture from these apps"] {
            checkHeading(heading, in: capture)
        }
        let shortcuts = LocalShortcutSettings(preferences: .constant(settings.shortcuts), peekEnabled: true)
        for heading in ["Numbered paste", "In the panel", "File"] {
            checkHeading(heading, in: shortcuts)
        }

        // The two panes share only the reset button. Standalone content shows it once.
        func height(_ part: String?) -> CGFloat {
            let content = shortcuts.environment(\.settingsPart, part)
                .frame(width: 690).fixedSize(horizontal: false, vertical: true)
            return NSHostingView(rootView: content).fittingSize.height
        }
        let shared = height("keys") + height("panel") - height(nil)
        XCTAssertEqual(shared, 28, accuracy: 2)
    }

    private struct DenyingGate: AuthGating {
        func authenticate(reason: String) async -> Bool { false }
    }

    private func checkInitial(_ section: SettingsSection, _ slug: String,
                              showing: [String], hiding: [String]) throws {
        var settings = AppSettings.default
        settings.deniedBundleIDs = []
        let cleanup = HistoryCleanupController(host: .init(
            store: { nil }, permission: { nil }, settings: { .default }, gate: DenyingGate()
        ))
        let view = SettingsView(settings: .constant(settings), onReset: {},
                                recordingAccessGranted: { false }, onSetup: {}, onUpdates: {},
                                cleanup: cleanup)
        let initial = try XCTUnwrap(SettingsPartSelection().current(in: section))
        XCTAssertEqual(initial.slug, slug)
        let detail = view.detail(for: section)
        let pane = detail.environment(\.settingsPart, initial.slug)
        for heading in showing { checkHeading(heading, in: pane) }
        for heading in hiding {
            checkHeading(heading, in: pane, visible: false)
            checkHeading(heading, in: detail)
        }
    }

    // Settings groups publish their scroll anchor only when the matching heading is mounted.
    private func checkHeading(_ title: String, in pane: some View, visible: Bool = true,
                              file: StaticString = #filePath, line: UInt = #line) {
        let target = SettingsSearch.Item(.general, "heading", title, title)
        let heading = OSAllocatedUnfairLock(initialState: Optional<String>.none)
        let host = NSHostingView(rootView: pane
            .environment(\.settingsSearchTarget, target)
            .onPreferenceChange(SettingsSearchAnchor.self) { value in
                heading.withLock { $0 = value }
            })
        host.frame = NSRect(x: 0, y: 0, width: 690, height: 1100)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(heading.withLock { $0 }, visible ? title : nil, title, file: file, line: line)
    }
}
#endif
