// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Every outside address the app knows. Nil means it is not published yet: a page then opens the
/// "Link coming soon" window, and the support forms, where a build has them, can't send.
/// Only the constant addresses below are ever opened, never one with user text.
public enum AboutLinks {
    public static let sourceRepo = URL(string: "https://github.com/VirtualVFix/CopyFrost")!
    /// Every build has both pages. App review asks for them.
    static let support = URL(string: "https://github.com/VirtualVFix/CopyFrost/blob/main/SUPPORT.md")!
    static let privacyPolicy = URL(string: "https://github.com/VirtualVFix/CopyFrost/blob/main/PRIVACY.md")!
    public static let website: URL? = nil
    static let guide: URL? = nil
    static let faq: URL? = nil
    static let appStore: URL? = nil
    /// Receives feedback and bug reports.
    static let supportEmail: String? = nil
    /// Takes feature suggestions.
    static let suggestionsPage: URL? = nil
}
