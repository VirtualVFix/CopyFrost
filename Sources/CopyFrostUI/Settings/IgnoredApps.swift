// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit

/// One row of the ignore list. Only the known identifiers of one app share a row: two apps that
/// merely show the same name must be removed one at a time.
struct IgnoredApp: Identifiable, Equatable {
    let name: String
    let identifiers: [String]
    let note: String?
    var id: String { identifiers[0] }

    /// Names for the default list, whose apps are mostly not installed.
    static let knownNames = [
        "com.1password.1password": "1Password",
        "com.agilebits.onepassword7": "1Password",
        "com.agilebits.onepassword-osx-helper": "1Password",
        "com.bitwarden.desktop": "Bitwarden",
        "com.dashlane.dashlanephonefinal": "Dashlane",
        "org.keepassxc.keepassxc": "KeePassXC",
        "com.apple.Passwords": "Passwords",
        "com.apple.keychainaccess": "Keychain Access",
        "com.lastpass.lastpassmacdesktop": "LastPass",
        "com.lastpass.LastPass": "LastPass"
    ]

    @MainActor
    static func rows(_ denied: Set<String>,
                     lookup: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    ) -> [IgnoredApp] {
        Dictionary(grouping: denied.sorted(), by: app)
        .map { key, identifiers in
            let known = knownNames[identifiers[0]]
            let name = known ?? CaptureTab.appDisplayName(forBundleID: key, lookup: lookup)
            return IgnoredApp(name: name, identifiers: identifiers,
                              note: known == nil && name == key ? String(localized: "Not installed") : nil)
        }
        .sorted {
            let order = $0.name.localizedCaseInsensitiveCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    static func count(_ denied: Set<String>) -> Int {
        Set(denied.map(app)).count
    }

    private static func app(_ bundleID: String) -> String { knownNames[bundleID] ?? bundleID }

    /// Ignoring one identifier of a known app brings its other identifiers with it.
    static func identifiers(for bundleID: String) -> Set<String> {
        guard let name = knownNames[bundleID] else { return [bundleID] }
        return Set(knownNames.filter { $0.value == name }.keys)
    }
}
#endif
