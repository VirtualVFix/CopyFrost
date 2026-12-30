// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The language of CopyFrost alone. macOS keeps it in the app's own preferences, where Language & Region
/// in System Settings shows and changes the same value.
public struct AppLanguage {
    public static let key = "AppleLanguages"

    /// The languages the app has, by their identifiers.
    public let available: [String]
    private let defaults: UserDefaults
    private let domain: String
    private let system: () -> [String]

    public init(available: [String] = Bundle.main.localizations.filter { $0 != "Base" },
                defaults: UserDefaults = .standard, domain: String = Bundle.main.bundleIdentifier ?? "",
                system: @escaping () -> [String] = AppLanguage.systemLanguages) {
        self.available = available
        self.defaults = defaults
        self.domain = domain
        self.system = system
    }

    /// Nil follows macOS.
    public var choice: String? {
        get {
            // Reading the key itself would also give the value of macOS.
            guard let own = defaults.persistentDomain(forName: domain)?[Self.key] as? [String], !own.isEmpty else {
                return nil
            }
            return best(for: own)
        }
        nonmutating set {
            if let newValue { defaults.set([newValue], forKey: Self.key) } else { defaults.removeObject(forKey: Self.key) }
        }
    }

    /// The language the app starts in with this choice.
    public func used(with choice: String?) -> String { choice ?? best(for: system()) }

    private func best(for wanted: [String]) -> String {
        Bundle.preferredLocalizations(from: available, forPreferences: wanted).first ?? "en"
    }

    /// Its name in the language itself.
    public static func name(of language: String) -> String {
        let locale = Locale(identifier: language)
        guard let name = locale.localizedString(forIdentifier: language), let first = name.first else { return language }
        return String(first).uppercased(with: locale) + name.dropFirst()
    }

    /// The languages set for the whole Mac, without the choice for this app.
    public static func systemLanguages() -> [String] {
        CFPreferencesCopyValue(key as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser,
                               kCFPreferencesAnyHost) as? [String] ?? []
    }
}
