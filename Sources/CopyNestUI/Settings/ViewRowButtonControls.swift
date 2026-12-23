// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

struct ViewRowButtonControls: View {
    @Binding var settings: AppSettings

    var historyTools: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("History row buttons").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                ForEach(RowButton.allCases, id: \.self) { button in
                    let enabled = settings.historyRowButtons[button]
                    Toggle(isOn: choice(button, in: $settings.historyRowButtons)) {
                        Group {
                            if button == .pin { RecordPinGlyph(filled: false) }
                            else { Image(systemName: button.symbol) }
                        }
                        .font(.system(size: 13))
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .foregroundStyle(enabled ? Color.accentColor : Color.secondary)
                        .background((enabled ? Color.accentColor : Color.secondary).opacity(0.13),
                                    in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }
                    .toggleStyle(.button)
                    .buttonStyle(.plain)
                    .help(button.title)
                    .accessibilityLabel(button.title)
                    .accessibilityIdentifier("view.row-buttons.history.\(button.rawValue)")
                }
            }
        }
    }

    var body: some View {
        SettingsGroup(String(localized: "Row buttons"), note: note, compact: true) {
            Grid(horizontalSpacing: 8, verticalSpacing: 0) {
                GridRow {
                    Text("Action").frame(maxWidth: .infinity, alignment: .leading)
                    Text("History").frame(width: 50)
                    Text("Menu").frame(width: 50)
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(height: 24)
                ForEach(RowButton.allCases, id: \.self) { button in
                    Divider().gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        Text(button.title).frame(maxWidth: .infinity, alignment: .leading)
                        checkbox(button, menu: false, choices: $settings.historyRowButtons)
                        checkbox(button, menu: true, choices: $settings.menuRowButtons)
                    }
                    .frame(height: 26)
                }
            }
            HStack {
                Spacer()
                Button("Restore defaults") { settings.restoreRowButtons() }
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .accessibilityLabel("Restore row button defaults")
                    .accessibilityIdentifier("view.row-buttons.restore")
            }
        }
    }

    private var note: String {
        String(localized: "Choose buttons for eligible rows in each list. Turn on Inline actions for the full set in History. Paste on click hides Paste. Control-click a row for other actions.")
    }

    private func choice(_ button: RowButton, in choices: Binding<RowButtonPreferences>) -> Binding<Bool> {
        Binding(get: { choices.wrappedValue[button] }, set: { choices.wrappedValue[button] = $0 })
    }

    private func checkbox(_ button: RowButton, menu: Bool, choices: Binding<RowButtonPreferences>) -> some View {
        let label = menu ? String(localized: "\(button.title) in Menu") : String(localized: "\(button.title) in History")
        return Toggle(label, isOn: choice(button, in: choices))
            .toggleStyle(.checkbox)
            .controlSize(.small)
            .labelsHidden()
            .accessibilityLabel(label)
            .accessibilityIdentifier("view.row-buttons.\(menu ? "menu" : "history").\(button.rawValue)")
    }
}

private extension RowButton {
    var symbol: String {
        switch self {
        case .transform: "wand.and.stars"
        case .edit: "pencil"
        case .moveToSecrets: "lock.shield"
        case .reveal: "eye"
        case .paste: "return"
        case .pin: "pin"
        case .delete: "trash"
        case .location: "folder"
        case .more: "ellipsis"
        }
    }

    var title: String {
        switch self {
        case .transform: String(localized: "Transform")
        case .edit: String(localized: "Edit")
        case .moveToSecrets: String(localized: "Move to Secrets")
        case .reveal: String(localized: "Reveal")
        case .paste: String(localized: "Paste")
        case .pin: String(localized: "Pin")
        case .delete: String(localized: "Delete")
        case .location: String(localized: "Go to Folder / Locate original")
        case .more: String(localized: "More when masked")
        }
    }
}
#endif
