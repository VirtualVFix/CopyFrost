// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

enum Guest {
    static let variable = "COPYNEST_UI_GUEST"
    static let name = ProcessInfo.processInfo.environment[variable] ?? ""
    static let hostID = "ai.copynest.CopyNest.UITestHost"

    static var isEnabled: Bool {
        #if DEBUG
        guard ["copynest-mac-test", "copynest-mac-ui"].contains(name) else { return false }
        var model = [UInt8](repeating: 0, count: 256)
        var size = model.count
        return sysctlbyname("hw.model", &model, &size, nil, 0) == 0
            && model.starts(with: "VirtualMac".utf8)
        #else
        return false
        #endif
    }
}
