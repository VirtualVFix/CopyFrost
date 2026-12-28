// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum MenuIconPreset: String, Codable, Hashable, CaseIterable, Sendable {
    case fox, paws, clipboard

    public var title: String {
        switch self {
        case .fox: String(localized: "Fox")
        case .paws: String(localized: "Paws")
        case .clipboard: String(localized: "menuIcon.clipboard", defaultValue: "Clipboard",
                                comment: "Name of a menu bar icon that shows a clipboard, beside Fox and Paws. Room for about 14 letters")
        }
    }
}
