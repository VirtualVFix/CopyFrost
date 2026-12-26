// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

public enum MenuIconPreset: String, Codable, Hashable, CaseIterable, Sendable {
    case fox, paws, clipboard

    public var title: String {
        switch self {
        case .fox: "Fox"
        case .paws: "Paws"
        case .clipboard: "Clipboard"
        }
    }
}
