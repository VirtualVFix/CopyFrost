// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore

/// The settings-facing category labels + the checklist's enabled-state, shared by the General-tab
/// capture-animation checklist, the Security-tab TTL list, and the Sync-tab list so the same names
/// aren't typed three times (ui-14). Pure; unit-tested. The panel's `CategoryFilter` keeps its own
/// wording ("Secrets", "Personal") on purpose, so it stays separate.
enum CaptureAnimationCategoryList {
    /// Legacy .other remains decodable but isn't a separate user-selected capture format.
    static let displayTypes: [PrimaryType] = [.text, .link, .image, .code, .data, .credential, .personalInfo,
                                               .file, .color, .video, .music]
    static let categories: [PrimaryType] = PrimaryType.allCases

    static func settingsLabel(for type: PrimaryType) -> String {
        switch type {
        case .text:         return "Text"
        case .link:         return "Links"
        case .image:        return "Images"
        case .file:         return "Files"
        case .color:        return "Colors"
        case .code:         return "Code"
        case .data:         return "Data"
        case .video:        return "Videos"
        case .music:        return "Music"
        case .credential:   return "Secrets"
        case .personalInfo: return "Personal"
        case .other:        return "Other"
        }
    }

    /// The per-category controls are interactive only while the master animation is on; greyed
    /// otherwise (ui-14 decision 5). The single home of the "disabled when master off" rule, so the
    /// view's `.disabled(...)` reads a tested predicate rather than owning the logic.
    static func controlsEnabled(_ settings: AppSettings) -> Bool { settings.captureAnimationEnabled }
}
