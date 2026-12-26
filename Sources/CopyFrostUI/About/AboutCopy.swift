// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

public enum AboutCopy {
    static let productName = "CopyFrost"
    static let description = "Private clipboard history for your Mac."
    static let protection = "Saved content is encrypted on this Mac. Keychain protects the encryption key."
    static let setup = "Set Up CopyFrost…"
    static let license = "© 2026 CopyFrost · GNU GPL v3 or later"
    static let attribution = "Copyright 2026 CopyFrost contributors"
    static let acknowledgements = "CopyFrost uses the GNU GPL v3 or later. Bundled libraries retain their own licenses."

    /// "Version 0.1.0 (build 1)" from the two bundle strings. A missing build drops the
    /// "(build …)" suffix; a missing short version uses the same "0.0.0" fallback as
    /// AppDelegate.currentVersion, so the window never shows an empty or "(null)" version.
    public static func versionLine(short: String?, build: String?) -> String {
        let version = short.flatMap { $0.isEmpty ? nil : $0 } ?? "0.0.0"
        if let build, !build.isEmpty { return "Version \(version) (build \(build))" }
        return "Version \(version)"
    }
}
