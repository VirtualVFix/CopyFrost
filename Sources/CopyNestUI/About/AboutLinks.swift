// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Every outside address the app knows. Nil means it is not published yet: a page then opens the
/// "Link coming soon" window, and the support forms offer Copy and Save only (Debug) or stay
/// hidden (Release). Only the constant addresses below are ever opened, never one with user text.
public enum AboutLinks {
    public static let sourceRepo = URL(string: "https://github.com/VirtualVFix/CopyNest")!
    public static let website: URL? = nil
    static let guide: URL? = nil
    static let faq: URL? = nil
    static let appStore: URL? = nil
    /// Receives feedback and bug reports.
    static let supportEmail: String? = nil
    /// Takes feature suggestions.
    static let suggestionsPage: URL? = nil
}
