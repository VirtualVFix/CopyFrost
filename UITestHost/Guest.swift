// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

enum Guest {
    static let variable = "COPYFROST_UI_GUEST"
    static let name = ProcessInfo.processInfo.environment[variable] ?? ""
    static let hostID = "ai.copyfrost.CopyFrost.UITestHost"

    /// Change the fixture's effective macOS appearance without changing the guest
    /// desktop. In System mode the application preference must remain automatic.
    static func fixtureArguments(_ scene: String, _ appearance: String) -> [String] {
        let arguments = ["--fixture-scene", scene, "--fixture-appearance", appearance]
        if ProcessInfo.processInfo.environment["COPYFROST_UI_SYSTEM"] == "1" {
            return arguments + ["--fixture-system-theme"]
        }
        return arguments
    }

    static var isEnabled: Bool {
        #if DEBUG
        guard ["copyfrost-mac-test", "copyfrost-mac-ui"].contains(name) else { return false }
        var model = [UInt8](repeating: 0, count: 256)
        var size = model.count
        return sysctlbyname("hw.model", &model, &size, nil, 0) == 0
            && model.starts(with: "VirtualMac".utf8)
        #else
        return false
        #endif
    }
}
