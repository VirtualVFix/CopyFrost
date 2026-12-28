// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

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
        case .text:         return String(localized: "Text")
        case .link:         return String(localized: "Links")
        case .image:        return String(localized: "Images")
        case .file:         return String(localized: "Files")
        case .color:        return String(localized: "Colors")
        case .code:         return String(localized: "Code")
        case .data:         return String(localized: "Data")
        case .video:        return String(localized: "Videos")
        case .music:        return String(localized: "Music")
        case .credential:   return String(localized: "Secrets")
        case .personalInfo: return String(localized: "Personal")
        case .other:        return String(localized: "Other")
        }
    }

    /// The per-category controls are interactive only while the master animation is on; greyed
    /// otherwise (ui-14 decision 5). The single home of the "disabled when master off" rule, so the
    /// view's `.disabled(...)` reads a tested predicate rather than owning the logic.
    static func controlsEnabled(_ settings: AppSettings) -> Bool { settings.captureAnimationEnabled }
}
