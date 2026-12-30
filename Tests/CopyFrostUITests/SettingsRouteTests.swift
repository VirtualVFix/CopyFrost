// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CryptoKit
import os
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class SettingsRouteTests: XCTestCase {
    private struct DenyingGate: AuthGating {
        func authenticate(reason: String) async -> Bool { false }
    }

    func testCleanupRouteOpensItsOwnSectionAtTheRequestedGroup() async throws {
        XCTAssertEqual(SettingsRoute.cleanUpHistory.section, .cleanup)
        XCTAssertEqual(SettingsRoute.cleanUpHistory.destination, "cleanup.clean")

        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("general", forKey: SettingsSection.selectionDefaultsKey)
        var settings = AppSettings.default
        settings.deniedBundleIDs = []
        settings.requireTouchIDOnOpen = false
        let store = try ClipStore(databasePath: ":memory:",
                                  crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        let lifetime = ContentLifetime()
        let policy = settings
        let cleanup = HistoryCleanupController(host: .init(
            store: { store }, permission: { lifetime.ticket() }, settings: { policy }, gate: DenyingGate()
        ))
        defer { cleanup.disappear() }
        let heading = OSAllocatedUnfairLock(initialState: Optional<String>.none)
        let root = SettingsView(settings: .constant(settings), recordingAccessGranted: { false }, cleanup: cleanup)
            .defaultAppStorage(defaults)
            .onPreferenceChange(SettingsSearchAnchor.self) { value in
                heading.withLock { $0 = value }
            }
        let host = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 908, height: 616),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        host.layoutSubtreeIfNeeded()

        for (destination, group) in [("cleanup.clean", "Filter records"), ("cleanup.clear", "Unpinned records")] {
            if destination == "cleanup.clean" {
                SettingsRoute.cleanUpHistory.reveal()
            } else {
                SettingsView.reveal(destination)
            }
            for _ in 0..<200 {
                host.layoutSubtreeIfNeeded()
                if window.title == "Clean Up History", heading.withLock({ $0 }) == group { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(window.title, "Clean Up History", destination)
            XCTAssertEqual(defaults.string(forKey: SettingsSection.selectionDefaultsKey), "cleanup", destination)
            XCTAssertEqual(heading.withLock { $0 }, group, destination)
            XCTAssertTrue(cleanup.isOpen, destination)
        }
    }

    func testActionsOverrideSiblingPanesInOneSettingsWindow() async throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("capture", forKey: SettingsSection.selectionDefaultsKey)
        var settings = AppSettings.default
        settings.deniedBundleIDs = []
        let permissions = PermissionsViewModel(accessibilityGranted: { false }, clipboardAccess: { .unknown })
        let heading = OSAllocatedUnfairLock(initialState: Optional<String>.none)
        let root = SettingsView(settings: .constant(settings), makePermissionsViewModel: { permissions },
                                recordingAccessGranted: { false })
            .defaultAppStorage(defaults)
            .onPreferenceChange(SettingsSearchAnchor.self) { value in
                heading.withLock { $0 = value }
            }
        let host = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 908, height: 616),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host

        @MainActor
        func expect(_ section: SettingsSection, _ expected: String?,
                    file: StaticString = #filePath, line: UInt = #line) async throws {
            for _ in 0..<100 {
                host.layoutSubtreeIfNeeded()
                if window.title == section.title,
                   defaults.string(forKey: SettingsSection.selectionDefaultsKey) == section.rawValue,
                   heading.withLock({ $0 }) == expected { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(window.title, section.title, file: file, line: line)
            XCTAssertEqual(defaults.string(forKey: SettingsSection.selectionDefaultsKey), section.rawValue,
                           file: file, line: line)
            XCTAssertEqual(heading.withLock { $0 }, expected, file: file, line: line)
        }

        try await expect(.capture, nil)
        SettingsView.reveal("capture.history")
        try await expect(.capture, "History size")
        SettingsView.reveal("part.capture.proxies")
        try await expect(.capture, nil)
        SettingsView.reveal("capture.history")
        try await expect(.capture, "History size")
        let notices: [(UserNotice, String, String)] = [
            (.captureFailed(reason: .originalFileNeeded), "capture.proxy", "Proxy copy"),
            (.oversizedImage(limitBytes: 1024), "capture.limits", "Capture limits"),
            (.captureFailed(reason: .oversizedMedia), "capture.proxy", "Proxy copy"),
            (.oversizedWatchedImage(limitBytes: 1024), "capture.limits", "Capture limits"),
            (.oversizedText(limitBytes: 1024), "capture.limits", "Capture limits")
        ]
        for (notice, destination, title) in notices {
            XCTAssertEqual(notice.actions.first?.id, .raiseLimit)
            let route = SettingsRoute.captureReview(for: notice)
            XCTAssertEqual(route.destination, destination)
            route.reveal()
            try await expect(.capture, title)
        }

        // A direct pane link clears the previous result. A search link highlights its own group.
        let cases: [(SettingsRoute, String, String, String?, String?)] = [
            (.captureSettings, "part.capture.limits", "capture.proxy", "Proxy copy", nil),
            (.numberedShortcuts, "part.keyboard.keys", "keyboard.panel", "In the panel", nil),
            (.raiseLimit, "capture.limits", "capture.ignored", "Never capture from these apps", "Capture limits"),
            (.raiseLimit, "capture.limits", "capture.proxy", "Proxy copy", "Capture limits"),
            (.captureMedia, "capture.mediaGate", "capture.ignored", "Never capture from these apps", "Menu bar"),
            (.reviewPermissions, "part.permissions.macos", "permissions.managed", "Managed by CopyFrost", nil),
            (.recording, "security.recording", "security.lock", "Lock and authentication", "Screen recording"),
            (.viewOptions, "part.view.layout", "view.actions", "On row click", nil),
            (.stripOptions, "view.rows", "part.view.rows", nil, "Quick strip"),
            (.editPins, "part.transforms.pinned", "transforms.terminal", "Terminal copies", nil),
            (.saveToFile, "general.save", "part.general.reset", nil, "Save to File"),
            (.language, "general.language", "part.general.reset", nil, "Get started")
        ]
        for (route, destination, sibling, before, after) in cases {
            if destination == "part.keyboard.keys" {
                SettingsView.reveal("part.keyboard.panel")
                try await expect(.keyboard, nil)
            }
            SettingsView.reveal(sibling)
            try await expect(route.section, before)
            XCTAssertEqual(route.destination, destination)
            route.reveal()
            try await expect(route.section, after)
        }

        SettingsView.reveal("permissions.clipboard")
        try await expect(.permissions, "Managed by macOS")
        SettingsView.reveal("permissions.protections")
        try await expect(.permissions, "App protections")
        SettingsRoute.reviewPermissions.reveal()
        try await expect(.permissions, nil)
    }

    #if COPYFROST_NEW_FILTER && COPYFROST_NEW_TRANSFORM
    /// What's New, the File menu and a search result open the editor itself, not only its pane.
    func testCreationRoutesOpenTheEditorOnceAndNeverWhileSettingsAreHidden() async throws {
        XCTAssertEqual(SettingsSearch.catalog.map(\.id).filter(SettingsRoute.opensEditor), ["filters.new", "transforms.new"])

        _ = NSApplication.shared
        for blocked in [false, true] {
            for (route, section) in [(SettingsRoute.newFilter, "filters"), (.newTransform, "transforms")] {
                let suite = UUID().uuidString
                let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
                defer { defaults.removePersistentDomain(forName: suite) }
                defaults.set("general", forKey: SettingsSection.selectionDefaultsKey)
                let root = SettingsView(settings: .constant(.default), recordingAccessGranted: { false },
                                        contentBlocked: blocked).defaultAppStorage(defaults)
                let host = NSHostingView(rootView: root)
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 908, height: 616),
                                      styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                defer { window.close() }
                window.contentView = host
                window.orderFront(nil)
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(100))
                route.reveal()
                for _ in 0..<(blocked ? 30 : 300) where window.attachedSheet == nil {
                    try await Task.sleep(for: .milliseconds(10))
                }
                XCTAssertEqual(defaults.string(forKey: SettingsSection.selectionDefaultsKey), section)
                XCTAssertEqual(window.attachedSheet == nil, blocked, section)
                if let sheet = window.attachedSheet {
                    XCTAssertEqual(sheet.frame.width, 586, section)
                    let escape = try XCTUnwrap(NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: sheet.windowNumber, context: nil, characters: "\u{1b}",
                        charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
                    XCTAssertTrue(sheet.performKeyEquivalent(with: escape), "Escape is Cancel")
                    try await Task.sleep(for: .milliseconds(600))
                    XCTAssertNil(window.attachedSheet, "One request opens one editor")
                }
            }
        }
    }
    #endif
}
#endif
