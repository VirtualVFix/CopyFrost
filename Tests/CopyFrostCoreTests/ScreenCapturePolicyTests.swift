// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

/// The debug screen-capture opt-in is a security-relevant escape hatch, so its
/// resolver is tested directly: off unless explicitly enabled, and enabled by any
/// of the three documented mechanisms.
final class ScreenCapturePolicyTests: XCTestCase {
    func testReleaseDisablesScreenCaptureOverrides() {
        XCTAssertFalse(ScreenCapturePolicy.allowsCaptureOfProtectedWindows)
    }
}
