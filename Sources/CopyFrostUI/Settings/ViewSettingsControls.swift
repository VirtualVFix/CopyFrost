// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

extension AppSettings {
    func rowClickTitle(allowed: Bool) -> String {
        pastes(allowed: allowed) ? String(localized: "Paste on click") : String(localized: "Copy on click")
    }

    func deferredRowClickTitle(menu: Bool, allowed: Bool) -> String {
        guard (menu ? menuRowButtons : historyRowButtons)[.paste] else { return String(localized: "Select on click") }
        return pastes(allowed: allowed) ? String(localized: "Paste button") : String(localized: "Copy button")
    }

    fileprivate func peekRestriction(allowed: Bool) -> String {
        pastes(allowed: allowed) ? String(localized: "Turn off Paste on click to enable Space peek.")
                                 : String(localized: "Turn off Copy on click to enable Space peek.")
    }
}

/// The three states of the strip's two exclusive click switches.
enum StripClickChoice: CaseIterable {
    case select, paste, peek

    init(_ settings: AppSettings) {
        self = settings.stripAutomaticPeek ? .peek : settings.stripPasteOnClick ? .paste : .select
    }

    func title(in settings: AppSettings, allowed: Bool) -> String {
        switch self {
        case .select: String(localized: "Select only")
        case .paste: settings.rowClickTitle(allowed: allowed)
        case .peek: String(localized: "Automatic Peek")
        }
    }
}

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
        case .side: String(localized: "Side preview")
        case .peek: String(localized: "Space peek")
        case .list: String(localized: "List only")
        case .strip: String(localized: "Quick strip")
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

    func settingsDescription(in settings: AppSettings, allowed: Bool = true) -> String {
        switch self {
        case .side: String(localized: "Select a row to read it beside the list.")
        case .peek: settings.pasteOnSelect ? settings.peekRestriction(allowed: allowed)
            : String(localized: "Click or use ↑ ↓ to expand one item at a time.")
        case .list: String(localized: "Press \(settings.shortcuts[.peek].label) when you want a preview.")
        case .strip: String(localized: "Browse cards and press \(settings.shortcuts[.peek].label) to peek.")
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
    var canPaste = true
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
            cards
            Text(hint).settingsNote()
        }
    }

    var cards: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                card(.side)
                card(.peek)
            }
            HStack(spacing: 6) {
                card(.list)
                card(.strip)
            }
        }
    }

    private var hint: String {
        if settings.pasteOnSelect { return settings.peekRestriction(allowed: canPaste) }
        switch current {
        case .side: return String(localized: "Drag the divider to adjust the preview.")
        case .peek: return String(localized: "Click a row or press \(settings.shortcuts[.peek].label) to expand or collapse it.")
        case .list: return String(localized: "Use ↑ and ↓ to select an item.")
        case .strip: return String(localized: "Use the arrow keys to select. \(settings.shortcuts[.peek].label) opens or closes the preview.")
        }
    }

    func card(_ choice: HistoryLayoutChoice) -> some View {
        option(choice) {
            HistoryLayoutCard(choice: choice, selected: current == choice, appearance: settings.appAppearance)
        }
    }

    var settingsCards: some View {
        ViewThatFits(in: .horizontal) {
            Grid(horizontalSpacing: 7, verticalSpacing: 7) {
                GridRow {
                    settingsCard(.side)
                    settingsCard(.peek)
                }
                GridRow {
                    settingsCard(.list)
                    settingsCard(.strip)
                }
            }
            // At 691 pt the sidebar, page and group insets leave 455 pt for the grid.
            .frame(minWidth: 455, idealWidth: 455, maxWidth: .infinity)
            VStack(spacing: 7) {
                ForEach(HistoryLayoutChoice.allCases, id: \.self) { settingsCard($0) }
            }
        }
    }

    private func settingsCard(_ choice: HistoryLayoutChoice) -> some View {
        option(choice) {
            SettingsLayoutCard(choice: choice, selected: current == choice, settings: settings, canPaste: canPaste)
        }
        .accessibilityHint(choice.settingsDescription(in: settings, allowed: canPaste))
    }

    private func option<Label: View>(_ choice: HistoryLayoutChoice, @ViewBuilder label: () -> Label) -> some View {
        Toggle(isOn: Binding(get: { current == choice }, set: { _ in choose(choice) }), label: label)
        .toggleStyle(.button)
        .buttonStyle(.plain)
        .disabled(choice == .peek && settings.pasteOnSelect)
        .accessibilityLabel(choice.title)
        .accessibilityIdentifier(choice.identifier)
    }
}

struct SettingsLayoutCard: View {
    let choice: HistoryLayoutChoice
    let selected: Bool
    let settings: AppSettings
    var canPaste = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    var body: some View {
        let colors = LayoutCardColors(appearance: settings.appAppearance, scheme: scheme)
        let edge = contrast == .increased ? Color.secondary : colors.edge
        let shape = RoundedRectangle(cornerRadius: 10)
        HStack(spacing: 8) {
            HistoryLayoutGlyph(choice: choice)
                .frame(width: 18, height: 18)
                .foregroundStyle(contrast == .increased ? Color.primary : colors.link)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(choice.title).font(.system(size: 12.5, weight: .semibold))
                Text(choice.settingsDescription(in: settings, allowed: canPaste))
                    .font(.system(size: 11))
                    .foregroundStyle(contrast == .increased ? Color.primary : colors.dim)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Circle()
                .fill(selected ? colors.blue : Color.primary.opacity(0.035))
                .overlay {
                    if selected {
                        Circle().fill(.white).frame(width: 6, height: 6)
                    } else {
                        Circle().strokeBorder(edge)
                    }
                }
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: 53, maxHeight: .infinity)
        .background(selected ? colors.tint : colors.panel, in: shape)
        .overlay {
            shape.strokeBorder(selected || (hovered && enabled) ? colors.blue : edge,
                               lineWidth: selected ? 1.5 : 1)
        }
        .contentShape(shape)
        .onHover { hovered = $0 }
        .opacity(enabled ? 1 : 0.48)
    }
}

private struct HistoryLayoutCard: View {
    let choice: HistoryLayoutChoice
    let selected: Bool
    let appearance: AppearanceChoice
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        let colors = LayoutCardColors(appearance: appearance, scheme: scheme)
        let edge = contrast == .increased ? Color.secondary : colors.edge
        let active = contrast == .increased ? Color.primary : colors.link
        let icon = contrast == .increased ? Color.primary : colors.dim
        let title = contrast == .increased ? Color.primary : colors.ink
        return VStack(spacing: 6) {
            HistoryLayoutGlyph(choice: choice)
                .frame(width: 21, height: 21)
                .foregroundStyle(selected ? active : icon)
                .accessibilityHidden(true)
            Text(choice.title)
                .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? active : title)
                .frame(height: 16)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 68)
        .background(selected ? colors.tint : colors.panel, in: shape)
        .overlay {
            shape.strokeBorder(selected || (hovered && enabled) ? colors.blue : edge,
                               lineWidth: selected ? 1.25 : 1)
        }
        .contentShape(shape)
        .onHover { hovered = $0 }
        .opacity(enabled ? 1 : 0.48)
    }
}

private struct LayoutCardColors {
    let panel, edge, ink, dim, blue, link, tint: Color

    init(appearance: AppearanceChoice, scheme: ColorScheme) {
        if appearance == .dark {
            panel = Color(.sRGB, red: 46/255, green: 46/255, blue: 52/255)
            edge = .white.opacity(0.105)
            ink = .white.opacity(0.92)
            dim = Color(.sRGB, red: 173/255, green: 176/255, blue: 188/255)
            blue = HistorySelection.accent
            link = Color(.sRGB, red: 67/255, green: 164/255, blue: 1)
            tint = blue.opacity(0.208)
        } else if appearance == .system && scheme == .dark {
            panel = Color(.sRGB, red: 53/255, green: 54/255, blue: 59/255)
            edge = Color(.sRGB, red: 240/255, green: 240/255, blue: 1, opacity: 36/255)
            ink = Color(.sRGB, red: 243/255, green: 244/255, blue: 248/255)
            dim = Color(.sRGB, red: 177/255, green: 177/255, blue: 187/255)
            blue = HistorySelection.accent
            link = Color(.sRGB, red: 97/255, green: 175/255, blue: 1)
            tint = Color(.sRGB, red: 49/255, green: 143/255, blue: 1, opacity: 39/255)
        } else {
            panel = .white
            edge = Color(.sRGB, red: 25/255, green: 27/255, blue: 38/255, opacity: 31/255)
            ink = Color(.sRGB, red: 32/255, green: 33/255, blue: 39/255)
            dim = Color(.sRGB, red: 103/255, green: 107/255, blue: 115/255)
            blue = Color(.sRGB, red: 0, green: 122/255, blue: 1)
            link = Color(.sRGB, red: 7/255, green: 104/255, blue: 206/255)
            tint = blue.opacity(22/255)
        }
    }
}

// Keep the Paper Nest paths in their original 24-unit coordinate space.
private struct HistoryLayoutGlyph: Shape {
    let choice: HistoryLayoutChoice

    func path(in rect: CGRect) -> Path {
        var path = Path()
        func line(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) {
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: endX, y: endY))
        }
        switch choice {
        case .side:
            path.addRoundedRect(in: CGRect(x: 2.5, y: 4, width: 19, height: 16),
                                cornerSize: CGSize(width: 3, height: 3))
            line(13, 4, 13, 20)
            for y: CGFloat in [9, 12, 15] { line(6, y, 10, y) }
        case .peek:
            path.move(to: CGPoint(x: 2.5, y: 12))
            path.addCurve(to: CGPoint(x: 12, y: 6), control1: CGPoint(x: 2.5, y: 12), control2: CGPoint(x: 6, y: 6))
            path.addCurve(to: CGPoint(x: 21.5, y: 12), control1: CGPoint(x: 18, y: 6), control2: CGPoint(x: 21.5, y: 12))
            path.addCurve(to: CGPoint(x: 12, y: 18), control1: CGPoint(x: 21.5, y: 12), control2: CGPoint(x: 18, y: 18))
            path.addCurve(to: CGPoint(x: 2.5, y: 12), control1: CGPoint(x: 6, y: 18), control2: CGPoint(x: 2.5, y: 12))
            path.closeSubpath()
            path.addEllipse(in: CGRect(x: 9.4, y: 9.4, width: 5.2, height: 5.2))
        case .list:
            for y: CGFloat in [7, 12, 17] { line(9, y, 19, y) }
        case .strip:
            path.addRoundedRect(in: CGRect(x: 2, y: 5, width: 20, height: 14),
                                cornerSize: CGSize(width: 3, height: 3))
            line(9, 5, 9, 19)
            line(15, 5, 15, 19)
        }
        var glyph = path.strokedPath(StrokeStyle(lineWidth: choice == .peek ? 1.6 : 1.7,
                                                lineCap: .round, lineJoin: .round))
        if choice == .list {
            for y: CGFloat in [7, 12, 17] {
                glyph.addEllipse(in: CGRect(x: 3.9, y: y - 1.1, width: 2.2, height: 2.2))
            }
        }
        let scale = min(rect.width, rect.height) / 24
        return glyph.applying(CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: scale).translatedBy(x: -12, y: -12))
    }
}

/// Its own view, so the keyboard focus lives as long as the control does.
private struct AppearanceSegments: View {
    @Binding var appearance: AppearanceChoice
    @State private var focus = SettingsPartFocus()

    var body: some View {
        SettingsSegments(values: [.system, .light, .dark], selection: appearance,
                         label: Text("App appearance"), focus: focus, compact: true,
                         identifier: { "view.appearance." + $0.rawValue },
                         choose: { appearance = $0 }) { value in
            switch value {
            case .system: Text("System")
            case .light: Text("Light")
            case .dark: Text("Dark")
            }
        }
        .accessibilityIdentifier("view.appearance")
    }
}

/// Settings and the panel popover commit each interdependent change in one write.
struct ViewSettingsControls: View {
    @Binding var settings: AppSettings
    /// macOS allows the key press. Without it every label here says Copy.
    var canPaste = true
    var onOpenQuickStrip: (() -> Void)? = nil
    @Environment(\.settingsPart) private var part
    @Environment(\.colorScheme) private var scheme

    var appearancePicker: some View {
        AppearanceSegments(appearance: $settings.appAppearance)
    }

    private var appearanceNote: String {
        switch settings.appAppearance {
        case .system:
            scheme == .dark ? String(localized: "Follows macOS. Currently Dark.") : String(localized: "Follows macOS. Currently Light.")
        case .dark: String(localized: "CopyFrost stays Dark when macOS changes.")
        case .light: String(localized: "CopyFrost stays Light when macOS changes.")
        }
    }

    var markdownPicker: PreviewModePicker {
        PreviewModePicker(title: "Markdown", preview: $settings.renderMarkdown)
    }

    var wrapSwitch: SettingsSwitch {
        SettingsSwitch(String(localized: "Wrap filters"), isOn: $settings.wrapFilters)
    }

    private func stylePickers(pickerWidth: CGFloat) -> some View {
        let densities: [(value: RowDensity, name: String)] = [
            (.compact, String(localized: "Compact")), (.comfortable, String(localized: "Comfortable")), (.rich, String(localized: "Rich"))
        ]
        let indicators: [(value: TypeIndicator, name: String)] = [
            (.chip, String(localized: "Icon chip")), (.bar, String(localized: "Color bar")), (.none, String(localized: "None"))
        ]
        return Group {
            SettingsRow(String(localized: "Row density")) {
                MenuField(String(localized: "Row density"), selection: $settings.rowDensity,
                          choices: densities, alsoFits: indicators.map(\.name))
                    .popupWidth(pickerWidth)
                    .accessibilityIdentifier("view.density")
            }
            SettingsRow(String(localized: "Type indicator")) {
                MenuField(String(localized: "Type indicator"), selection: $settings.typeIndicator,
                          choices: indicators, alsoFits: densities.map(\.name))
                    .popupWidth(pickerWidth)
                    .accessibilityIdentifier("view.typeIndicator")
            }
        }
    }

    func appearanceRows(pickerWidth: CGFloat) -> some View {
        Group {
            stylePickers(pickerWidth: pickerWidth)
            wrapSwitch.accessibilityIdentifier("view.wrap-filters")
            SettingsSwitch(String(localized: "Image thumbnails"), isOn: $settings.showImageThumbnails)
                .accessibilityIdentifier("view.thumbnails")
            SettingsSwitch(String(localized: "Inline actions"), isOn: $settings.inlineActions)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if part == nil || part == "layout" { layout }
            if part == nil || part == "rows" { rowActions }
            if part == nil || part == "content" { content }
            if part == nil || part == "strip" { strip }
            if part == nil || part == "font" { ContentFontControls(settings: $settings) }
        }
        .paperNestAppearance(settings.appAppearance)
    }

    @ViewBuilder private var layout: some View {
        SettingsGroup(String(localized: "App appearance"), compact: true) {
            SettingsRow(appearanceNote) {
                appearancePicker.frame(minWidth: 181).fixedSize(horizontal: true, vertical: false)
            }
        }
        // The design gives this single row the taller inset of a captioned one.
        .transformEnvironment(\.settingsFormSpacing) { if $0 != nil { $0 = .captioned } }
        SettingsGroup(String(localized: "Open History in"), note: layoutHint, compact: true) {
            HistoryLayoutChoices(settings: $settings, canPaste: canPaste).settingsCards
                .padding(.vertical, 5)
            if settings.quickStripMode {
                HStack {
                    stripRows.accessibilityIdentifier("view.layout.rows")
                    Spacer(minLength: 8)
                    SettingsSwitch(String(localized: "Show icons"), isOn: $settings.quickStripShowsIcons)
                        .accessibilityIdentifier("view.layout.icons")
                }
            }
            // Each surface owns its click choice. Showing the strip's here must not write History's.
            if settings.quickStripMode {
                stripClickRow(symbol: deliverySymbol).accessibilityIdentifier("view.layout.strip-paste")
                automaticPeekSwitch().accessibilityIdentifier("view.layout.strip-peek")
            } else {
                clickRow(symbol: deliverySymbol)
                    .accessibilityIdentifier("view.layout.paste")
            }
        }
        // The layout tiles already have ten points of inset including the compact group padding.
        .environment(\.settingsFormSpacing, nil)
        SettingsGroup(String(localized: "History filters"), compact: true) {
            SettingsSwitch(String(localized: "Wrap filters"), note: String(localized: "Use multiple lines to show every filter. With this off, scroll horizontally."),
                           isOn: $settings.wrapFilters)
                .accessibilityIdentifier("view.wrap-filters")
        }
        .modifier(SettingsSearchDestination(heading: String(localized: "History appearance")))
        SettingsGroup(String(localized: "Ice Fold"), compact: true) {
            SettingsRow(String(localized: "Icon appearance")) {
                MenuField(String(localized: "Icon appearance"), selection: $settings.iconAppearance,
                          choices: [(.system, String(localized: "Match app")), (.light, String(localized: "Light")), (.dark, String(localized: "Dark"))])
                    .accessibilityIdentifier("view.iconAppearance")
            }
            SettingsRow(String(localized: "Compare Light and Dark")) {
                ViewIconComparison()
            }
        }
    }

    var layoutHint: String {
        let hint: String
        switch HistoryLayoutChoice(settings) {
        case .side: hint = String(localized: "Drag the divider to adjust the preview.")
        case .peek: hint = String(localized: "Click or use ↑ and ↓ to expand a row. \(settings.shortcuts[.peek].label) opens or closes it.")
        case .list: hint = String(localized: "Use ↑ and ↓ to select. \(settings.shortcuts[.peek].label) opens or closes the preview.")
        case .strip: hint = String(localized: "Use the arrow keys to select. \(settings.shortcuts[.peek].label) opens or closes the preview.")
        }
        if settings.quickStripMode { return [hint, stripClickHint].asSentences }
        let peekHelp = settings.pasteOnSelect ? [settings.peekRestriction(allowed: canPaste)] : []
        return ([hint, clickHint] + peekHelp).asSentences
    }

    private var pastes: Bool { settings.pastes(allowed: canPaste) }
    private var deliverySymbol: String { RowDeliveryLabels(autoPasteEnabled: pastes).symbol }

    var clickSwitch: some View { clickRow(symbol: nil) }

    private func clickRow(symbol: String?) -> some View {
        var row = SettingsSwitch(settings.rowClickTitle(allowed: canPaste), isOn: historyAction)
        row.symbol = symbol
        return row.accessibilityHint(clickHint)
    }

    var clickHint: String {
        let key = pasteKeyName
        if settings.pasteOnSelect {
            return pressHint(key)
        }
        return selectHint(key)
    }

    private func pressHint(_ key: String) -> String {
        pastes
            ? String(localized: "Click or press \(key) to paste into the last app. Arrows only select.")
            : String(localized: "Click or press \(key) to copy for ⌘V. Arrows only select.")
    }

    private func selectHint(_ key: String) -> String {
        pastes
            ? String(localized: "Click to select. \(key) pastes into the last app.")
            : String(localized: "Click to select. \(key) copies for ⌘V.")
    }

    private func stripClickRow(symbol: String?) -> some View {
        var row = SettingsSwitch(settings.rowClickTitle(allowed: canPaste), isOn: $settings.stripPasteOnClick)
        row.symbol = symbol
        return row.accessibilityHint(stripClickHint)
    }

    func automaticPeekSwitch(note: String? = nil) -> some View {
        SettingsSwitch(String(localized: "Automatic Peek"), note: note, isOn: $settings.stripAutomaticPeek)
    }

    /// A sentence names the Return key, its glyph belongs on a key cap.
    private var pasteKeyName: String {
        settings.shortcuts[.paste].label.replacingOccurrences(
            of: "↩", with: String(localized: "Return", comment: "The Return key, named in a sentence"))
    }

    var stripClickHint: String {
        let key = pasteKeyName
        if settings.stripAutomaticPeek {
            return pastes
                ? String(localized: "Click or use arrow keys to preview. \(key) pastes into the last app.")
                : String(localized: "Click or use arrow keys to preview. \(key) copies for ⌘V.")
        }
        return settings.stripPasteOnClick ? pressHint(key) : selectHint(key)
    }

    var stripAction: Binding<StripClickChoice> {
        Binding(get: { StripClickChoice(settings) }, set: { choice in
            var next = settings
            next.stripPasteOnClick = choice == .paste
            next.stripAutomaticPeek = choice == .peek
            settings = next
        })
    }

    @ViewBuilder private var rowActions: some View {
        SettingsGroup(String(localized: "On row click"), compact: true) {
            actionPicker(String(localized: "History"), selection: historyAction,
                         deferredTitle: settings.deferredRowClickTitle(menu: false, allowed: canPaste), id: "view.history-action")
            SettingsRow(String(localized: "Quick strip")) {
                MenuField(String(localized: "Quick strip click action"), selection: stripAction,
                          choices: StripClickChoice.allCases.map { ($0, $0.title(in: settings, allowed: canPaste)) },
                          alsoFits: clickTitles)
                    .popupWidth(150)
                    .accessibilityIdentifier("view.strip-action")
            }
            actionPicker(String(localized: "Menu"), selection: $settings.menuPasteOnSelect,
                         deferredTitle: settings.deferredRowClickTitle(menu: true, allowed: canPaste), id: "view.menu-action")
            SettingsSwitch(String(localized: "Inline actions"), note: String(localized: "Show eligible commands on History rows."), isOn: $settings.inlineActions)
                .accessibilityIdentifier("view.inline")
                .modifier(SettingsSearchDestination(heading: String(localized: "History appearance")))
        }
        .modifier(SettingsSearchDestination(heading: String(localized: "Row actions")))
        ViewRowButtonControls(settings: $settings, canPaste: canPaste)
    }

    @ViewBuilder private var content: some View {
        SettingsGroup(String(localized: "History appearance"), compact: true) {
            stylePickers(pickerWidth: 150)
            SettingsSwitch(String(localized: "Image thumbnails"), note: String(localized: "Show images, video and PDFs at every density."),
                           isOn: $settings.showImageThumbnails)
                .accessibilityIdentifier("view.thumbnails")
            SettingsRow("Markdown", note: String(localized: "View original text or a formatted preview.")) {
                markdownPicker.accessibilityIdentifier("view.markdown")
            }
        }
        SettingsGroup(String(localized: "Full History"), compact: true) {
            SettingsSwitch(String(localized: "Preview pane"), note: String(localized: "Read the selected item beside the list."), isOn: fullLayout(.side))
                .accessibilityIdentifier("view.content.preview-pane")
            SettingsSwitch(String(localized: "Space peek"), note: peekNote, isOn: fullLayout(.peek))
                .disabled(settings.pasteOnSelect)
                .accessibilityIdentifier("view.content.space-peek")
        }
        ViewRowPreview(settings: $settings)
    }

    private var peekNote: String {
        if settings.pasteOnSelect { return settings.peekRestriction(allowed: canPaste) }
        return String(localized: "Click or use ↑ and ↓ to expand a row. Without a side preview, \(settings.shortcuts[.peek].label) opens or closes it.")
    }

    // Changing the full list layout must leave the preferred startup mode intact.
    func fullLayout(_ choice: HistoryLayoutChoice) -> Binding<Bool> {
        Binding(get: {
            HistoryLayoutChoice(settings, showingFullHistory: true) == choice
        }, set: { enabled in
            guard !enabled || choice != .peek || !settings.pasteOnSelect else { return }
            var next = (enabled ? choice : .list).applying(to: settings)
            next.quickStripMode = settings.quickStripMode
            settings = next
        })
    }

    private var stripRows: some View {
        MenuField(String(localized: "Quick strip rows"), selection: $settings.quickStripRows,
                  choices: [(1, String(localized: "One row"))] + (2...4).map { ($0, String(localized: "Up to \($0) rows")) })
            .fixedSize()
    }

    @ViewBuilder private var strip: some View {
        SettingsGroup(String(localized: "Quick strip"),
                      note: String(localized: "Only occupied rows take space. Scroll sideways with one row and vertically with multiple rows. A faded edge indicates more items."),
                      compact: true) {
            SettingsSwitch(String(localized: "Open as Quick strip"), note: String(localized: "Press the History shortcut again to open the full list."),
                           isOn: $settings.quickStripMode)
                .accessibilityIdentifier("view.strip.open")
            SettingsRow(String(localized: "Row limit")) {
                stripRows.accessibilityIdentifier("view.strip.rows")
            }
            SettingsSwitch(settings.rowClickTitle(allowed: canPaste), note: stripClickHint, isOn: $settings.stripPasteOnClick)
                .accessibilityIdentifier("view.strip.paste")
            automaticPeekSwitch(note: String(localized: "Preview a card when you click it or move to it with the arrow keys. This turns off \(settings.rowClickTitle(allowed: canPaste))."))
                .accessibilityIdentifier("view.strip.peek")
            SettingsSwitch(String(localized: "Show item icons"), note: String(localized: "Media previews and numbers remain visible."),
                           isOn: $settings.quickStripShowsIcons)
                .accessibilityIdentifier("view.strip.icons")
        }
        ViewStripPreview(settings: settings, canPaste: canPaste, onOpenQuickStrip: onOpenQuickStrip)
    }

    private var clickTitles: [String] {
        StripClickChoice.allCases.map { $0.title(in: settings, allowed: canPaste) }
            + [false, true].map { settings.deferredRowClickTitle(menu: $0, allowed: canPaste) }
    }

    private func actionPicker(_ title: String, selection: Binding<Bool>, deferredTitle: String, id: String) -> some View {
        SettingsRow(title) {
            MenuField(title, selection: selection,
                      choices: [(false, deferredTitle), (true, settings.rowClickTitle(allowed: canPaste))],
                      alsoFits: clickTitles)
                .popupWidth(150)
                .accessibilityIdentifier(id)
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
    var onOpenQuickStrip: (() -> Void)? = nil
    var canPaste = true
    @Environment(\.settingsPart) private var part

    var body: some View {
        SettingsPage {
            ViewSettingsControls(settings: $settings, canPaste: canPaste, onOpenQuickStrip: onOpenQuickStrip)
            if part == nil || part == "font" {
                if let onRestoreSize {
                    SettingsGroup(String(localized: "Window layout"), compact: true) {
                        SettingsRow(String(localized: "History and preview"),
                                    note: String(localized: "Drag an edge of History or the preview divider. Quick strip resizes from the left or right.")) {
                            Button("Restore size", action: onRestoreSize)
                                .buttonStyle(ReviewButtonStyle(.settingsRow))
                                .accessibilityIdentifier("view.restore-size")
                        }
                    }
                }
                if let onOpenHistory {
                    SettingsGroup(String(localized: "Preview"), compact: true) {
                        SettingsRow(String(localized: "Try the current appearance")) {
                            Button("Open History", action: onOpenHistory)
                                .buttonStyle(ReviewButtonStyle(.settingsRow))
                                .accessibilityIdentifier("view.open-history")
                        }
                    }
                }
            }
        }
    }
}
#endif
