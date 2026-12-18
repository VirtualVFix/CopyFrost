// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import XCTest
import AppKit
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class PopoverCaptureExclusionTests: XCTestCase {

    // Recomputed independently of ScreenCaptureExclusion so the tests below cross-check the
    // production mapping rather than restate it as a shared constant.
    private var expectedSharingType: NSWindow.SharingType {
        ScreenCapturePolicy.allowsCaptureOfProtectedWindows ? .readOnly : .none
    }

    // The exclusion's sharingType is derived from ScreenCapturePolicy, so debug automation's opt-in
    // still flips it to .readOnly and release stays .none -- it is never a hard-coded constant that
    // ignores the policy. Matches the panel's `testPanelWindowFlagsLockTheGhostingFix` discipline.
    func testSharingTypeRoutesThroughScreenCapturePolicy() {
        XCTAssertEqual(ScreenCaptureExclusion.sharingType, expectedSharingType,
                       "the capture exclusion must follow ScreenCapturePolicy, not hard-code .none")
    }

    // Applying the exclusion to a window sets its sharingType to the policy-derived value, so any
    // window path (panel, popover, or a future one) routes through this ONE helper.
    func testApplyExcludesWindowFromCapture() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
            styleMask: [.borderless], backing: .buffered, defer: true
        )
        ScreenCaptureExclusion.apply(to: window)

        XCTAssertEqual(window.sharingType, expectedSharingType,
                       "apply(to:) excludes the window from screen capture via the policy-derived type")
    }

    func testDebugOptInFlipsSharingTypeElseReleaseStaysProtected() {
        let key = "CopyNestDebugAllowScreenCapture"
        let prior = UserDefaults.standard.object(forKey: key)
        addTeardownBlock {
            if let prior {
                UserDefaults.standard.set(prior, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }

        // ScreenCapturePolicy also ORs in COPYNEST_DEBUG_ALLOW_SCREEN_CAPTURE, so a ui-automation
        // environment that happens to export it would make the "cleared opt-in restores protection"
        // assertions below fail spuriously. Neutralize it for this test only, restored after.
        let envKey = "COPYNEST_DEBUG_ALLOW_SCREEN_CAPTURE"
        let priorEnv = ProcessInfo.processInfo.environment[envKey]
        unsetenv(envKey)
        addTeardownBlock {
            if let priorEnv {
                setenv(envKey, priorEnv, 1)
            } else {
                unsetenv(envKey)
            }
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
            styleMask: [.borderless], backing: .buffered, defer: true
        )

        #if DEBUG
        UserDefaults.standard.set(true, forKey: key)
        XCTAssertTrue(ScreenCapturePolicy.allowsCaptureOfProtectedWindows,
                      "the UserDefaults opt-in enables capture in a debug build")
        XCTAssertEqual(ScreenCaptureExclusion.sharingType, .readOnly,
                       "with the debug opt-in on, the exclusion resolves to .readOnly")
        ScreenCaptureExclusion.apply(to: window)
        XCTAssertEqual(window.sharingType, .readOnly, "apply(to:) honors the debug opt-in")

        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertFalse(ScreenCapturePolicy.allowsCaptureOfProtectedWindows,
                       "clearing the opt-in restores protection")
        XCTAssertEqual(ScreenCaptureExclusion.sharingType, .none,
                       "with no opt-in, the exclusion resolves to .none")
        ScreenCaptureExclusion.apply(to: window)
        XCTAssertEqual(window.sharingType, .none, "apply(to:) re-excludes once the opt-in is cleared")
        #else
        UserDefaults.standard.set(true, forKey: key)
        XCTAssertFalse(ScreenCapturePolicy.allowsCaptureOfProtectedWindows,
                       "release has no opt-in: the flag cannot enable capture")
        XCTAssertEqual(ScreenCaptureExclusion.sharingType, .none,
                       "release protection is hard-wired to .none")
        ScreenCaptureExclusion.apply(to: window)
        XCTAssertEqual(window.sharingType, .none, "release apply(to:) is always .none")
        #endif
    }
}
#endif
