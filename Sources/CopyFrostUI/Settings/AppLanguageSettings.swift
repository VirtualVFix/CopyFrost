// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyFrostCore
import SwiftUI

/// The language popup in General. A new language is in use after a restart.
@MainActor
public final class AppLanguageModel: ObservableObject {
    @Published public private(set) var choice: String?
    /// The name of the language that waits for a restart.
    @Published private(set) var pending: String?
    /// The popup's list: macOS first, then every language by its own name.
    let choices: [(value: String?, name: String)]
    private let language: AppLanguage
    private let running: String
    private let onChoose: (String?) -> Void
    let restart: () -> Void

    public init(_ language: AppLanguage = AppLanguage(), onChoose: @escaping (String?) -> Void = { _ in },
                restart: @escaping () -> Void) {
        self.language = language
        self.onChoose = onChoose
        self.restart = restart
        choice = language.choice
        running = language.used(with: language.choice)
        // The same order in every language, so the names stay where they are after a restart.
        let order = Locale(identifier: "en")
        choices = [(nil, String(localized: "Same as macOS"))] + language.available
            .map { ($0, AppLanguage.name(of: $0)) }
            .sorted { $0.1.compare($1.1, locale: order) == .orderedAscending }
    }

    func choose(_ value: String?) {
        guard value != choice else { return }
        language.choice = value
        refresh()
        onChoose(value)
    }

    /// Language & Region in System Settings can change the choice and the language of the Mac while CopyFrost runs.
    public func refresh() {
        let current = language.choice
        if current != choice { choice = current }
        let next = language.used(with: current)
        let name = next == running ? nil : AppLanguage.name(of: next)
        if name != pending { pending = name }
    }
}

struct LanguageRows: View {
    @ObservedObject var model: AppLanguageModel

    var body: some View {
        SettingsRow(String(localized: "Language")) {
            MenuField(String(localized: "Language"),
                      selection: Binding(get: { model.choice }, set: { model.choose($0) }), choices: model.choices)
                .accessibilityIdentifier("general.language")
        }
        if let name = model.pending {
            SettingsRow(String(localized: "Restart CopyFrost to use \(name)")) {
                Button("Restart Now", action: model.restart)
                    .buttonStyle(ReviewButtonStyle(.settingsSmall))
                    .accessibilityIdentifier("general.restart")
            }
        }
    }
}
#endif
