// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI
import os
import XCTest
@testable import CopyFrostUI

@MainActor
final class SupportSettingsTests: XCTestCase {
    func testStandalonePermissionsIncludesSystemAndFileAccessGroups() {
        for heading in ["Managed by macOS", "Managed by CopyFrost", "App protections", "Save to File"] {
            XCTAssertEqual(permissionHeading(heading, in: standalonePermissions()), heading)
        }
    }
}

@MainActor
func standalonePermissions() -> PermissionsTab {
    let model = PermissionsViewModel(accessibilityGranted: { false }, clipboardAccess: { .unknown })
    return PermissionsTab(settings: .constant(.default), viewModel: model)
}

@MainActor
func permissionHeading(_ heading: String, in pane: some View) -> String? {
    let target = SettingsSearch.Item(.permissions, "test", heading, heading)
    let match = OSAllocatedUnfairLock(initialState: Optional<String>.none)
    let host = NSHostingView(rootView: pane
        .environment(\.settingsSearchTarget, target)
        .onPreferenceChange(SettingsSearchAnchor.self) { value in
            match.withLock { $0 = value }
        })
    host.frame = NSRect(x: 0, y: 0, width: 508, height: 1100)
    host.layoutSubtreeIfNeeded()
    return match.withLock { $0 }
}
#endif
