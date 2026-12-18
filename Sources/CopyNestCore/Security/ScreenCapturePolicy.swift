// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Requests restrictive AppKit window sharing. Some recording APIs ignore that hint.
public enum ScreenCapturePolicy {
    #if DEBUG
    public static let userDefaultsKey = "CopyNestDebugAllowScreenCapture"
    public static let environmentKey = "COPYNEST_DEBUG_ALLOW_SCREEN_CAPTURE"
    public static let launchFlag = "--debug-allow-screen-capture"
    #endif

    public static var allowsCaptureOfProtectedWindows: Bool {
        #if DEBUG
        return resolve(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment,
            userDefaultsFlag: UserDefaults.standard.bool(forKey: userDefaultsKey)
        )
        #else
        return false
        #endif
    }

    #if DEBUG
    static func resolve(arguments: [String], environment: [String: String], userDefaultsFlag: Bool) -> Bool {
        if userDefaultsFlag { return true }
        if arguments.contains(launchFlag) { return true }
        if let value = environment[environmentKey], isTruthy(value) { return true }
        return false
    }

    private static func isTruthy(_ value: String) -> Bool {
        ["1", "yes", "true", "y", "on"].contains(value.lowercased())
    }
    #endif
}
