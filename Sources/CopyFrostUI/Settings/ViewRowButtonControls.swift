// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

struct ViewRowButtonControls: View {
    @Binding var settings: AppSettings
    var canPaste = true
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme

    private var pastes: Bool { settings.pastes(allowed: canPaste) }

    var historyTools: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("History row buttons").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
            HStack(spacing: 8.6) {
                ForEach(RowButton.allCases, id: \.self) { button in
                    let enabled = settings.historyRowButtons[button]
                    let title = button.title(pastes: pastes)
                    Toggle(isOn: choice(button, in: $settings.historyRowButtons)) {
                        Group {
                            if button == .pin { RecordPinGlyph(filled: false) }
                            else { Image(systemName: button.symbol(pastes: pastes)) }
                        }
                        .font(.system(size: 13))
                        .frame(width: 29, height: 26)
                        .modifier(RowToolTint(on: enabled))
                        .contentShape(Rectangle())
                    }
                    .toggleStyle(.button)
                    .buttonStyle(.plain)
                    .help(title)
                    .accessibilityLabel(title)
                    .accessibilityIdentifier("view.row-buttons.history.\(button.rawValue)")
                }
            }
        }
    }

    var body: some View {
        SettingsGroup(String(localized: "Row buttons"), note: note, compact: true) {
            VStack(spacing: 0) {
                table
                Divider()
                HStack {
                    Spacer()
                    Button("Restore defaults") { settings.restoreRowButtons() }
                        .buttonStyle(.link)
                        .font(.system(size: 11.5, weight: .medium))
                        .accessibilityLabel("Restore row button defaults")
                        .accessibilityIdentifier("view.row-buttons.restore")
                }
                .padding(.vertical, 7)
            }
            .modifier(SettingsFlushRows())
        }
    }

    private var table: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 0) {
            GridRow {
                Text("Action").fontWeight(.regular).frame(maxWidth: .infinity, alignment: .leading)
                Text("History").fixedSize().frame(minWidth: 68)
                Text("Menu").fixedSize().frame(minWidth: 68)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(height: 24)
            ForEach(RowButton.allCases, id: \.self) { button in
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    HStack(spacing: 8) {
                        Image(systemName: button.symbol(pastes: pastes))
                            .font(.system(size: 11))
                            .frame(width: 14)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(button.title(pastes: pastes)).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    checkbox(button, menu: false, choices: $settings.historyRowButtons)
                    checkbox(button, menu: true, choices: $settings.menuRowButtons)
                }
                .frame(minHeight: 24)
            }
        }
        .font(.system(size: 12))
    }

    private var note: String {
        pastes
            ? String(localized: "Paste on click hides the Paste button. Arrow keys select without pasting. Masked items allow safe actions only. Control-click a row for other actions.")
            : String(localized: "Copy on click hides the Copy button. Arrow keys select without copying. Masked items allow safe actions only. Control-click a row for other actions.")
    }

    private func choice(_ button: RowButton, in choices: Binding<RowButtonPreferences>) -> Binding<Bool> {
        Binding(get: { choices.wrappedValue[button] }, set: { choices.wrappedValue[button] = $0 })
    }

    private func checkbox(_ button: RowButton, menu: Bool, choices: Binding<RowButtonPreferences>) -> some View {
        let title = button.title(pastes: pastes)
        let label = menu ? String(localized: "rowButton.menu", defaultValue: "\(title) in Menu", comment: "VoiceOver label of a checkbox: the button, such as Delete, is shown on the rows there")
            : String(localized: "rowButton.history", defaultValue: "\(title) in History", comment: "VoiceOver label of a checkbox: the button, such as Delete, is shown on the rows there")
        return Toggle(label, isOn: choice(button, in: choices))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .overlay {
                // The native empty box has almost no outline on the grey group in light.
                if scheme == .light && !choice(button, in: choices).wrappedValue {
                    RoundedRectangle(cornerRadius: 3.5).strokeBorder(palette.dim)
                        .frame(width: 14, height: 14).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .accessibilityLabel(label)
            .accessibilityIdentifier("view.row-buttons.\(menu ? "menu" : "history").\(button.rawValue)")
    }
}

/// Reads the palette where the glyph is drawn: `historyTools` is built outside a view body.
private struct RowToolTint: ViewModifier {
    let on: Bool
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View {
        content.foregroundStyle(on ? palette.link : palette.dim)
            .background(on ? palette.selection : palette.subtle, in: RoundedRectangle(cornerRadius: 6))
    }
}

extension RowButton {
    func symbol(pastes: Bool) -> String {
        switch self {
        case .transform: "wand.and.stars"
        case .edit: "pencil"
        case .moveToSecrets: "checkmark.shield"
        case .reveal: "eye"
        case .paste: RowDeliveryLabels(autoPasteEnabled: pastes).symbol
        case .pin: "pin"
        case .delete: "trash"
        case .location: "folder"
        case .more: "ellipsis"
        }
    }

    func title(pastes: Bool) -> String {
        switch self {
        case .transform: String(localized: "Transform")
        case .edit: String(localized: "Edit")
        case .moveToSecrets: String(localized: "Move to Secrets")
        case .reveal: String(localized: "Reveal")
        case .paste: RowDeliveryLabels(autoPasteEnabled: pastes).title
        case .pin: String(localized: "Pin")
        case .delete: String(localized: "Delete")
        case .location: String(localized: "Go to Folder / Locate original")
        case .more: String(localized: "More when masked")
        }
    }
}
#endif
