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
final class LibrarySettingsPaneTests: XCTestCase {
    func testPinnedHeadingMovesTabsBelowHintAndKeepsKeyboardResponder() async throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("transforms", forKey: SettingsSection.selectionDefaultsKey)

        func responder(in view: NSView) -> SettingsPartResponder? {
            if let bar = view as? SettingsPartResponder { return bar }
            for child in view.subviews {
                if let bar = responder(in: child) { return bar }
            }
            return nil
        }

        for size in [CGSize(width: 908, height: 616), CGSize(width: 680, height: 460)] {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            let host = NSHostingView(rootView: SettingsView(settings: .constant(.default))
                .defaultAppStorage(defaults))
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            let bar = try XCTUnwrap(responder(in: host))
            XCTAssertTrue(window.makeFirstResponder(bar))
            func centerFromTop() -> CGFloat {
                host.layoutSubtreeIfNeeded()
                let y = host.convert(bar.bounds, from: bar).midY
                return host.isFlipped ? y : host.bounds.height - y
            }
            let pinned = centerFromTop()
            bar.move?(1)
            for _ in 0..<50 where centerFromTop() == pinned {
                try await Task.sleep(for: .milliseconds(10))
            }
            let recipes = centerFromTop()
            XCTAssertTrue(window.firstResponder === bar)
            XCTAssertTrue((40...85).contains(recipes), "Recipes keeps its single-line heading")
            XCTAssertGreaterThanOrEqual(pinned - recipes, 14, "The hint must take space above the tabs")
            if size.width == 908 { XCTAssertLessThanOrEqual(pinned - recipes, 26) }
        }
    }

    func testLibraryPagesPublishTheirSearchDestinations() throws {
        for (mode, id) in [(ActivitySelectionPane.Mode.activities, "activities.sets"),
                           (.filters, "filters.multiple"), (.transforms, "transforms.pinned")] {
            let pane = LibrarySettingsPane(settings: .constant(.default), transforms: .constant(.empty),
                                           mode: mode)
            try assertDestination(id, in: pane)
        }
    }

    func testStandaloneTransformOptionsPublishTerminalDestination() throws {
        try assertDestination("transforms.terminal", in: TransformsSettingsPane(config: .constant(.empty)))
    }

    private func assertDestination(_ id: String, in pane: some View) throws {
        let target = try XCTUnwrap(SettingsSearch.catalog.first { $0.id == id })
        let found = expectation(description: id)
        found.assertForOverFulfill = false
        let host = NSHostingView(rootView: pane
            .environment(\.settingsSearchTarget, target)
            .onPreferenceChange(SettingsSearchAnchor.self) { heading in
                if heading == target.group { found.fulfill() }
            })
        host.frame = NSRect(x: 0, y: 0, width: 660, height: 480)
        host.layoutSubtreeIfNeeded()
        withExtendedLifetime(host) { wait(for: [found], timeout: 1) }
    }
}
#endif
