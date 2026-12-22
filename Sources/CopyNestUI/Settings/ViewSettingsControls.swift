// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

enum HistoryLayoutChoice: String, CaseIterable {
    case side, peek, list, strip

    init(_ settings: AppSettings, showingFullHistory: Bool = false) {
        if settings.quickStripMode && !showingFullHistory { self = .strip }
        else if settings.previewPaneEnabled { self = .side }
        else if settings.peekOnClick { self = .peek }
        else { self = .list }
    }

    var title: String {
        switch self {
        case .side: "Side preview"
        case .peek: "Space peek"
        case .list: "List only"
        case .strip: "Quick strip"
        }
    }

    var symbol: String {
        switch self {
        case .side: "rectangle.split.2x1"
        case .peek: "eye"
        case .list: "list.bullet"
        case .strip: "rectangle.grid.1x2"
        }
    }

    var identifier: String {
        switch self {
        case .side: "view.preview-pane"
        case .peek: "view.space-peek"
        case .list: "view.list-only"
        case .strip: "view.quick-strip"
        }
    }

    func applying(to settings: AppSettings) -> AppSettings {
        var next = settings
        next.quickStripMode = self == .strip
        // Full history reopens the last list layout from the strip.
        if self != .strip {
            next.previewPaneEnabled = self == .side
            next.peekOnClick = self == .peek
        }
        return next
    }
}

struct HistoryLayoutChoices: View {
    @Binding var settings: AppSettings
    var showingFullHistory = false
    var onSelection: ((HistoryLayoutChoice) -> Void)?

    private var current: HistoryLayoutChoice {
        HistoryLayoutChoice(settings, showingFullHistory: showingFullHistory)
    }

    func choose(_ choice: HistoryLayoutChoice) {
        guard choice != .peek || !settings.pasteOnSelect else { return }
        settings = choice.applying(to: settings)
        onSelection?(choice)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                card(.side)
                card(.peek)
            }
            HStack(spacing: 6) {
                card(.list)
                card(.strip)
            }
            Text(hint).settingsNote()
        }
    }

    private var hint: String {
        if settings.pasteOnSelect { return "Choose Paste button to enable Space peek." }
        switch current {
        case .side: return "Drag the divider to adjust the preview."
        case .peek: return "Click a row or press \(settings.shortcuts[.peek].label) to expand or collapse it."
        case .list: return "Use ↑ and ↓ to select an item."
        case .strip: return "Drag either side to adjust the width. Empty rows take no space."
        }
    }

    func card(_ choice: HistoryLayoutChoice) -> some View {
        let selected = current == choice
        let shape = RoundedRectangle(cornerRadius: 8)
        return Toggle(isOn: Binding(get: { current == choice }, set: { _ in choose(choice) })) {
            HStack(spacing: 7) {
                Image(systemName: choice.symbol).frame(width: 16)
                Text(choice.title).fontWeight(selected ? .semibold : .regular)
            }
            .font(.system(size: 12.5))
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 68)
            .background(selected ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.04), in: shape)
            .overlay { shape.strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.25)) }
            .contentShape(shape)
        }
        .toggleStyle(.button)
        .buttonStyle(.plain)
        .disabled(choice == .peek && settings.pasteOnSelect)
        .accessibilityLabel(choice.title)
        .accessibilityIdentifier(choice.identifier)
    }
}

/// Settings and the panel popover commit each interdependent change in one write.
struct ViewSettingsControls: View {
    @Binding var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    var appearancePicker: some View {
        Picker("Appearance", selection: $settings.appAppearance) {
            Text("System").tag(CopyNestAppearance.system)
            Text("Light").tag(CopyNestAppearance.light)
            Text("Dark").tag(CopyNestAppearance.dark)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityLabel("App appearance")
        .accessibilityIdentifier("view.appearance")
    }

    private var appearanceNote: String {
        switch settings.appAppearance {
        case .system:
            scheme == .dark ? "Follows macOS. Currently using Paper Nest dark colors." : "Follows macOS. Currently Light."
        case .dark: "Always dark with the original colors."
        case .light: "CopyNest stays Light when macOS changes."
        }
    }

    var markdownPicker: PreviewModePicker {
        PreviewModePicker(title: "Markdown", preview: $settings.renderMarkdown)
    }

    var wrapSwitch: SettingsSwitch {
        SettingsSwitch("Wrap filters", isOn: $settings.wrapFilters)
    }

    var appearanceRows: some View {
        Group {
            SettingsRow("Row density") {
                Picker("Row density", selection: $settings.rowDensity) {
                    Text("Compact").tag(RowDensity.compact)
                    Text("Comfortable").tag(RowDensity.comfortable)
                    Text("Rich").tag(RowDensity.rich)
                }.labelsHidden()
            }
            SettingsRow("Type indicator") {
                Picker("Type indicator", selection: $settings.typeIndicator) {
                    Text("Icon chip").tag(TypeIndicator.chip)
                    Text("Color bar").tag(TypeIndicator.bar)
                    Text("None").tag(TypeIndicator.none)
                }.labelsHidden()
            }
            wrapSwitch.accessibilityIdentifier("view.wrap-filters")
            SettingsSwitch("Image thumbnails", isOn: $settings.showImageThumbnails)
                .accessibilityIdentifier("view.thumbnails")
            SettingsSwitch("Inline actions", isOn: $settings.inlineActions)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            SettingsGroup("App appearance", note: appearanceNote) {
                SettingsRow("Appearance") { appearancePicker }
                SettingsRow("Paper Nest icon") {
                    Picker("Icon appearance", selection: $settings.iconAppearance) {
                        Text("Match app").tag(CopyNestAppearance.system)
                        Text("Light").tag(CopyNestAppearance.light)
                        Text("Dark").tag(CopyNestAppearance.dark)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Icon appearance")
                    .accessibilityIdentifier("view.iconAppearance")
                }
            }
            SettingsGroup("Open History in") {
                HistoryLayoutChoices(settings: $settings)
            }
            SettingsGroup("Row actions", note: "Paste button lets you select a row first. Paste on click hides the button and pastes immediately. Pins and other actions stay separate.") {
                actionPicker("History", selection: historyAction, id: "view.history-action")
                actionPicker("Menu", selection: $settings.menuPasteOnSelect, id: "view.menu-action")
            }
            ViewRowButtonControls(settings: $settings)
            SettingsGroup("History appearance", note: "These settings also apply to History layout. Quick strip keeps its own previews.") {
                appearanceRows
                SettingsRow("Markdown", note: "Show the original text or a formatted preview.") {
                    markdownPicker
                        .accessibilityIdentifier("view.markdown")
                }
            }
            SettingsGroup("Quick strip", note: "The window grows only when more rows are needed. Scroll sideways in one row or vertically in multiple rows. A faded edge shows more clips.") {
                SettingsRow("Row limit") {
                    Picker("Row limit", selection: $settings.quickStripRows) {
                        Text("One row").tag(1)
                        ForEach(2...4, id: \.self) { Text("Up to \($0) rows").tag($0) }
                    }.labelsHidden()
                }
                SettingsSwitch("Show item icons", note: "Hide type icons for more text. Keep media previews and actions.",
                               isOn: $settings.quickStripShowsIcons)
            }
            ContentFontControls(settings: $settings)
        }
        .paperNestAppearance(settings.appAppearance)
    }

    private func actionPicker(_ title: String, selection: Binding<Bool>, id: String) -> some View {
        SettingsRow(title) {
            Picker(title, selection: selection) {
                Text("Paste button").tag(false)
                Text("Paste on click").tag(true)
            }.labelsHidden().accessibilityIdentifier(id)
        }
    }

    var historyAction: Binding<Bool> {
        Binding(get: { settings.pasteOnSelect }, set: { enabled in
            var next = settings
            next.pasteOnSelect = enabled
            if enabled { next.peekOnClick = false }
            settings = next
        })
    }
}

struct ViewTab: View {
    @Binding var settings: AppSettings
    let onRestoreSize: (() -> Void)?
    let onOpenHistory: (() -> Void)?

    var body: some View {
        SettingsPage {
            ViewSettingsControls(settings: $settings)
            if let onRestoreSize {
                SettingsGroup("Window layout") {
                    SettingsRow("History and preview", note: "Drag any outside edge to resize History. Drag the border between the list and preview to adjust their widths.") {
                        Button("Restore size", action: onRestoreSize)
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .accessibilityIdentifier("view.restore-size")
                    }
                }
            }
            if let onOpenHistory {
                SettingsGroup("Preview") {
                    SettingsRow("Try the current appearance", note: "Preview the current history layout.") {
                        Button("Open history", action: onOpenHistory)
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .accessibilityIdentifier("view.open-history")
                    }
                }
            }
        }
    }
}
#endif
