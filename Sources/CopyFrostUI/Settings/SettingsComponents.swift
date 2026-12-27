// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI

extension EnvironmentValues {
    @Entry var settingsSearchTarget: SettingsSearch.Item? = nil
    @Entry fileprivate var settingsGroupStyle: SettingsGroupStyle? = nil
    @Entry var settingsFormSpacing: SettingsFormSpacing? = nil
}

/// The buttons inside a settings row, at the two sizes of the design.
extension ReviewButtonStyle.Metrics {
    static let settingsRow = Self(height: 28, fontSize: 12, padding: 12, radius: 7)
    static let settingsSmall = Self(height: 24, fontSize: 12, padding: 10, radius: 6)
}

/// Row heights and text sizes of the design, chosen by the settings part.
enum SettingsFormSpacing {
    case controls, actions, captioned, form, list, shortcuts, transforms

    init?(part: String?) {
        switch part {
        case "setup", "layout", "content", "strip", "font": self = .controls
        case "rows": self = .actions
        case "startup", "delivery", "reset", "limits", "media", "proxies", "excluded", "recording", "lock",
             "history", "macos", "app", "protection":
            self = .captioned
        case "expiration": self = .list
        case "recipes", "format", "rules": self = .transforms
        case "keys", "panel": self = .shortcuts
        default: return nil
        }
    }

    var padding: CGFloat {
        switch self {
        case .controls, .transforms: 6
        case .actions: 5
        case .captioned: 10
        case .form: 8.75
        case .list: 6.5
        case .shortcuts: 2
        }
    }

    var minHeight: CGFloat {
        switch self {
        case .controls, .actions: 36
        case .captioned: 38
        case .form: 42
        case .list: 34
        case .transforms: 32
        case .shortcuts: 28
        }
    }

    var labelSize: CGFloat {
        switch self {
        case .controls, .actions, .form: 13
        case .captioned, .list, .shortcuts, .transforms: 12.5
        }
    }
    var noteWidth: CGFloat? { labelSize == 13 ? 400 : nil }

    var titleHeight: CGFloat {
        switch self {
        case .controls, .actions, .form, .list: 16
        case .captioned, .shortcuts, .transforms: 17
        }
    }
}

/// The rows of a group outside the Settings window. The text inside decides their height.
struct SettingsRowMetrics {
    let padding: CGFloat
    var titleWeight = Font.Weight.medium
    /// The separators touch both edges of the box.
    var wideSeparators = false
    /// The room of the box's own outline.
    var border: CGFloat = 1
    var headingHeight: CGFloat = 15
}

private struct SettingsGroupStyle {
    let compact: Bool
    let spacing: SettingsFormSpacing?
    var rows: SettingsRowMetrics?
    static let inset: CGFloat = 12
    var padding: CGFloat { rows?.padding ?? spacing?.padding ?? (compact ? 5 : 6) }
    var minHeight: CGFloat { rows == nil ? spacing?.minHeight ?? (compact ? 34 : 40) : 0 }
    var labelSize: CGFloat { spacing?.labelSize ?? (compact ? 12.5 : 13) }
}

/// For group content that draws its own rows, down to the edges of the box.
struct SettingsFlushRows: ViewModifier {
    @Environment(\.settingsGroupStyle) private var style

    func body(content: Content) -> some View {
        content.padding(.vertical, -(style?.padding ?? 0))
    }
}

extension View {
    /// The design's number box. Its ring stands in for the one the plain field style drops.
    func settingsNumberBox(width: CGFloat, focus: FocusState<Bool>.Binding) -> some View {
        modifier(SettingsNumberBox(width: width, focus: focus))
    }
}

private struct SettingsNumberBox: ViewModifier {
    let width: CGFloat
    let focus: FocusState<Bool>.Binding
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        content.labelsHidden().textFieldStyle(.plain).multilineTextAlignment(.trailing)
            .font(.system(size: 13)).monospacedDigit()
            .focused(focus)
            .padding(.horizontal, 8)
            .frame(width: width, height: 25)
            .background(palette.field, in: shape)
            .overlay {
                shape.strokeBorder(focus.wrappedValue ? Color(nsColor: .keyboardFocusIndicatorColor) : palette.edge,
                                   lineWidth: focus.wrappedValue ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .onTapGesture { focus.wrappedValue = true }
    }
}

private struct SettingsSeparator: View {
    var wide = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(contrast == .increased ? 0.55 : 0.13))
            .frame(height: 1)
            .padding(.horizontal, wide ? 0 : SettingsGroupStyle.inset)
            .accessibilityHidden(true)
    }
}

struct SettingsSearchAnchor: PreferenceKey {
    static var defaultValue: String? { nil }
    static func reduce(value: inout String?, nextValue: () -> String?) {
        value = value ?? nextValue()
    }
}

/// A group or a control label a pane shows. The inventory test compares them with the search catalog.
struct SettingsDeclaration: Equatable, Sendable {
    /// Innermost first. Empty for a control outside every group.
    let groups: [String]
    let control: String?
}

struct SettingsDeclarations: PreferenceKey {
    static var defaultValue: [SettingsDeclaration] { [] }
    static func reduce(value: inout [SettingsDeclaration], nextValue: () -> [SettingsDeclaration]) {
        value.append(contentsOf: nextValue())
    }
}

extension View {
    func settingsControl(_ title: String) -> some View {
        transformPreference(SettingsDeclarations.self) { $0.append(.init(groups: [], control: title)) }
    }

    /// Names the group around the controls inside this view.
    func settingsGroupName(_ title: String) -> some View {
        transformPreference(SettingsDeclarations.self) { declarations in
            declarations = declarations.map { .init(groups: $0.groups + [title], control: $0.control) }
                + [.init(groups: [title], control: nil)]
        }
    }
}

struct SettingsSearchDestination: ViewModifier {
    let heading: String
    @Environment(\.settingsSearchTarget) private var target

    func body(content: Content) -> some View {
        let matched = target?.targets(heading) == true
        content
            .overlay {
                if matched {
                    SettingsSearchOutline()
                        .padding(-5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        // A historical alias can wrap a current group. An unmatched alias
                        // must not overwrite the anchor published by its visible child.
                        .preference(key: SettingsSearchAnchor.self, value: heading)
                }
            }
            .settingsGroupName(heading)
            // Scrolling here leaves 12 points above the group.
            .background(alignment: .top) {
                Color.clear.frame(height: 13).id(heading).padding(.top, -12)
            }
    }
}

/// Shows which group a search result opened, then gets out of the way.
private struct SettingsSearchOutline: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var faded = false

    var body: some View {
        RoundedRectangle(cornerRadius: 9)
            .strokeBorder(Color.accentColor, lineWidth: 2)
            .opacity(faded ? 0 : 1)
            .task {
                if reduceMotion {
                    try? await Task.sleep(for: .seconds(1.3))
                    if !Task.isCancelled { faded = true }
                } else {
                    withAnimation(.easeIn(duration: 1.3)) { faded = true }
                }
            }
    }
}

struct SettingsPage<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.settingsPart) private var part

    var body: some View {
        GeometryReader { viewport in
            let compact = viewport.size.width + SettingsLayout.sidebarWidth <= 820
            let spacing = compact ? nil : SettingsFormSpacing(part: part)
            let topInset: CGFloat = ["setup", "startup", "delivery", "reset"].contains(part) ? 11 : 15
            ScrollView {
                VStack(alignment: .leading, spacing: 13) { content }
                    .environment(\.settingsFormSpacing, spacing)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, compact ? 8 : topInset)
                    .padding(.bottom, 18)
            }
            .accessibilityIdentifier("settings.page")
        }
    }
}

/// The box behind a settings group. In Dark it is translucent and needs `WindowPlate` below it.
struct SettingsSurface: ViewModifier {
    var radius: CGFloat = 10
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var fill: Color {
        if contrast == .increased { return Color(nsColor: .controlBackgroundColor) }
        if scheme == .dark { return palette.subtle }
        return Color(.sRGB, red: 233/255, green: 233/255, blue: 238/255)
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(fill)
            .clipShape(shape)
            .overlay { shape.strokeBorder(palette.edge).allowsHitTesting(false) }
    }
}

struct SettingsGroup<Content: View>: View {
    let title: String
    let note: String?
    let badge: String?
    let compact: Bool
    let textIdentifier: String?
    let rows: SettingsRowMetrics?
    let content: Content
    @Environment(\.settingsFormSpacing) private var spacing

    init(_ title: String, note: String? = nil, badge: String? = nil, compact: Bool = false,
         textIdentifier: String? = nil, rows: SettingsRowMetrics? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.badge = badge
        self.compact = compact
        self.textIdentifier = textIdentifier
        self.rows = rows
        self.content = content()
    }

    var body: some View {
        let style = SettingsGroupStyle(compact: compact, spacing: spacing, rows: rows)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                let heading = Text(title).font(.system(size: 12.5, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let textIdentifier { heading.accessibilityIdentifier(textIdentifier + ".heading") }
                else { heading }
                if let badge { SettingsBadge(text: badge, color: .orange) }
            }
            .frame(minHeight: rows?.headingHeight ?? 16)
            VStack(spacing: 0) {
                Group(subviews: content) { items in
                    ForEach(items) { row in
                        if row.id != items.first?.id { SettingsSeparator(wide: rows?.wideSeparators == true) }
                        row
                            .padding(.horizontal, SettingsGroupStyle.inset)
                            .padding(.vertical, style.padding)
                            .frame(maxWidth: .infinity, minHeight: style.minHeight, alignment: .leading)
                    }
                }
            }
            .font(.system(size: style.labelSize))
            .padding(rows?.border ?? 0)
            .modifier(SettingsSurface())
            if let note {
                // The design leaves four more points under a note in these panes.
                let help = Text(note).settingsNote().padding(.horizontal, 2)
                    .padding(.bottom, spacing == .captioned ? 4 : 0)
                if let textIdentifier { help.accessibilityIdentifier(textIdentifier + ".note") }
                else { help }
            }
        }
        .environment(\.settingsGroupStyle, style)
        .modifier(SettingsSearchDestination(heading: title))
    }
}

private struct SettingsRowLabel: View {
    let title: String
    let note: String?
    var noteIsError = false
    var warning: String? = nil
    var symbol: String? = nil
    var titleWeight: Font.Weight? = nil
    @Environment(\.settingsFormSpacing) private var spacing
    @Environment(\.settingsGroupStyle) private var style
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let guide = style?.rows
        let titleHeight = spacing?.titleHeight ?? (guide == nil ? nil : 16)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 15)).accessibilityHidden(true)
                }
                Text(title).fontWeight(titleWeight ?? guide?.titleWeight).fixedSize(horizontal: false, vertical: true)
                if let warning { SettingsBadge(text: warning, color: NoticeTone.warning(scheme)) }
            }
            .frame(minHeight: titleHeight)
            if let note {
                Text(note).settingsNote(error: noteIsError)
                    .frame(maxWidth: spacing?.noteWidth, minHeight: guide == nil ? nil : 15, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Keep one live control when a wide action moves below its label during resizing.
private struct SettingsRowLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width, origin: nil)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = arrange(subviews, width: bounds.width, origin: bounds.origin)
    }

    private func arrange(_ items: Subviews, width proposed: CGFloat?, origin: CGPoint?) -> CGSize {
        let label = items[0], control = items[1]
        let ideal = control.sizeThatFits(.unspecified)
        let gap: CGFloat = 12
        let width = proposed.flatMap { $0.isFinite ? $0 : nil }
            ?? (label.sizeThatFits(.unspecified).width + gap + ideal.width)
        let stacked = ideal.width > width * 0.62
        let labelProposal = ProposedViewSize(width: stacked ? width : max(0, width - ideal.width - gap), height: nil)
        let controlProposal = ProposedViewSize(width: min(ideal.width, width), height: nil)
        let labelHeight = label.sizeThatFits(labelProposal).height
        let controlHeight = control.sizeThatFits(controlProposal).height
        let height = stacked ? labelHeight + 6 + controlHeight : max(labelHeight, controlHeight)
        if let origin {
            let labelY = stacked ? 0 : (height - labelHeight) / 2
            let controlY = stacked ? height - controlHeight : (height - controlHeight) / 2
            label.place(at: CGPoint(x: origin.x, y: origin.y + labelY),
                        anchor: .topLeading, proposal: labelProposal)
            control.place(at: CGPoint(x: origin.x + width, y: origin.y + controlY),
                          anchor: .topTrailing, proposal: controlProposal)
        }
        return CGSize(width: width, height: height)
    }
}

struct SettingsRow<Control: View>: View {
    let title: String
    let note: String?
    let noteIsError: Bool
    let control: Control
    @Environment(\.settingsGroupStyle) private var style

    init(_ title: String, note: String? = nil, noteIsError: Bool = false, @ViewBuilder control: () -> Control) {
        self.title = title
        self.note = note
        self.noteIsError = noteIsError
        self.control = control()
    }

    var body: some View {
        row.settingsControl(title)
    }

    @ViewBuilder private var row: some View {
        let label = SettingsRowLabel(title: title, note: note, noteIsError: noteIsError)
        let actions = HStack(spacing: 6) { control }
        if style?.compact == false {
            SettingsRowLayout {
                label
                actions.font(.system(size: 12)).controlSize(.regular)
            }
        } else {
            HStack(spacing: 12) {
                label
                actions.fixedSize(horizontal: true, vertical: false)
            }
        }
    }
}

struct SettingsSwitch: View {
    let title: String
    let note: String?
    /// A state the user has to act on, shown beside the title.
    let warning: String?
    var symbol: String? = nil
    var titleWeight: Font.Weight? = nil
    @Binding var isOn: Bool
    @Environment(\.settingsGroupStyle) private var style
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ title: String, note: String? = nil, warning: String? = nil, titleWeight: Font.Weight? = nil,
         isOn: Binding<Bool>) {
        self.titleWeight = titleWeight
        self.title = title
        self.note = note
        self.warning = warning
        _isOn = isOn
    }

    static func tint(_ scheme: ColorScheme, _ contrast: ColorSchemeContrast) -> Color {
        if contrast == .increased { return .green }
        return scheme == .dark
            ? Color(.sRGB, red: 41/255, green: 189/255, blue: 87/255)
            : Color(.sRGB, red: 40/255, green: 189/255, blue: 81/255)
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            SettingsRowLabel(title: title, note: note, warning: warning, symbol: symbol, titleWeight: titleWeight)
                .font(.system(size: style?.labelSize ?? 12.5))
                .padding(.trailing, style?.rows == nil ? 0 : 2)
        }
        .toggleStyle(.switch)
        .controlSize(.large)
        .tint(Self.tint(scheme, contrast))
        .accessibilityLabel(title)
        .accessibilityHint(note ?? warning ?? "")
        .settingsControl(title)
    }
}

struct SettingsChoice<Value: Hashable & Sendable>: Sendable {
    let value: Value
    let identifier: String
    let title: String
    let note: String
    var isDefault = false
}

enum SettingsChoices {
    #if COPYFROST_AUTO_PASTE
    static let delivery: [SettingsChoice<Bool>] = [
        .init(value: true, identifier: "general.delivery.paste", title: String(localized: "Paste into active app"),
              note: String(localized: "Send Paste actions to the previous app. Requires Accessibility. If unavailable, press ⌘V after copying.")),
        .init(value: false, identifier: "general.delivery.copy", title: String(localized: "Copy to the clipboard"),
              note: String(localized: "I’ll press ⌘V myself."))
    ]
    #endif

    static let reveal: [SettingsChoice<CredentialRevealPolicy>] = [
        .init(value: .onceUntilLock, identifier: "security.reveal.once", title: String(localized: "Once until locked"),
              note: String(localized: "Ask on the first reveal after launch or lock. Then reveal any secret without another prompt."),
              isDefault: true),
        .init(value: .everyTime, identifier: "security.reveal.every", title: String(localized: "Every reveal"),
              note: String(localized: "Ask each time you reveal a secret, even if you just hid the same item."))
    ]

    static let recording: [SettingsChoice<RecordingMode>] = [
        .init(value: .exclude, identifier: "security.recording.exclude", title: String(localized: "Exclude from recordings"),
              note: String(localized: "Keep all windows open on your Mac. Ask compatible recorders to exclude CopyFrost."), isDefault: true),
        .init(value: .manualMask, identifier: "security.recording.manual", title: String(localized: "Manual masking"),
              note: String(localized: "Start with all records masked, even without detection. Use Mask records in the menu to turn it on or off.")),
        .init(value: .excludeAndMask, identifier: "security.recording.combined", title: String(localized: "Exclude and mask on detection"),
              note: String(localized: "Request exclusion and start masking when recording is detected. The menu switch can override masking for that recording."))
    ]
}

struct SettingsRadioGroup<Value: Hashable & Sendable>: View {
    let title: String
    @Binding var selection: Value
    let choices: [SettingsChoice<Value>]
    var titleWeight: Font.Weight = .semibold
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.settingsGroupStyle) private var style
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var focused: Bool
    @State private var pointerFocus = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(choices, id: \.value) { choice in
                if choice.value != choices.first?.value { SettingsSeparator() }
                option(choice)
            }
        }
        .focusable(isEnabled)
        .focused($focused)
        .focusEffectDisabled()
        .onChange(of: focused) { _, hasFocus in
            if !hasFocus { pointerFocus = false }
        }
        .overlay {
            if focused && !pointerFocus {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onKeyPress(keys: [.upArrow, .leftArrow, .downArrow, .rightArrow], phases: .down) { press in
            guard isEnabled, press.modifiers.intersection([.command, .option, .control, .shift]).isEmpty else {
                return .ignored
            }
            pointerFocus = false
            move(by: press.key == .upArrow || press.key == .leftArrow ? -1 : 1, enabled: isEnabled)
            return .handled
        }
        .accessibilityRepresentation {
            Picker(title, selection: $selection) {
                ForEach(choices, id: \.value) { choice in
                    Text(choice.title)
                        .accessibilityHint(choice.note)
                        .accessibilityIdentifier(choice.identifier)
                        .tag(choice.value)
                }
            }
            .pickerStyle(.radioGroup)
            .disabled(!isEnabled)
        }
        // Selection extends to the group edges. Standalone radios have no inset to cancel.
        .padding(.horizontal, style == nil ? 0 : -SettingsGroupStyle.inset)
        .padding(.vertical, -(style?.padding ?? 0))
        .settingsControl(title)
    }

    /// The row lies on the grey group. In light the palette's opaque tint is paler than the design's.
    private var selectionFill: Color {
        scheme == .light ? Color(.sRGB, red: 0, green: 122/255, blue: 1, opacity: 0.128) : palette.selection
    }

    // Read the committed selection again after every key. Authentication can reject a change.
    func move(by offset: Int, enabled: Bool) {
        guard enabled, let index = choices.firstIndex(where: { $0.value == selection }) else { return }
        let next = (index + offset + choices.count) % choices.count
        if next != index { selection = choices[next].value }
    }

    private func option(_ choice: SettingsChoice<Value>) -> some View {
        let selected = selection == choice.value
        return Button {
            pointerFocus = true
            focused = true
            if !selected { selection = choice.value }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                SettingsRadioMark(selected: selected)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(choice.title).font(.system(size: 12.5, weight: titleWeight))
                            .fixedSize(horizontal: false, vertical: true)
                        if choice.isDefault { SettingsBadge(text: String(localized: "Default"), color: .blue) }
                    }
                    .frame(minHeight: 17)
                    Text(choice.note).settingsNote()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, SettingsGroupStyle.inset)
            .padding(.vertical, 9)
            .background(selected ? selectionFill : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}

/// The design's radio button. The white dot, not the color, says which one is chosen.
struct SettingsRadioMark: View {
    let selected: Bool
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let strong = contrast == .increased
        let on = strong ? Color.primary : Color(.sRGB, red: 7/255, green: 133/255, blue: 1)
        // The design's own colors: a box color or the thin edge does not show on the grey group.
        let off = scheme == .dark ? Color(.sRGB, red: 72/255, green: 73/255, blue: 79/255)
            : Color(.sRGB, red: 252/255, green: 252/255, blue: 253/255)
        let ring = scheme == .dark ? Color(.sRGB, red: 104/255, green: 104/255, blue: 109/255)
            : Color(.sRGB, red: 201/255, green: 205/255, blue: 213/255)
        Circle()
            .fill(selected ? on : off)
            .overlay {
                if selected {
                    Circle().fill(strong ? palette.panel : .white).frame(width: 5, height: 5)
                } else {
                    Circle().strokeBorder(strong ? Color.primary : ring)
                }
            }
            .frame(width: 14, height: 14)
            .accessibilityHidden(true)
    }
}

/// The frame shared by every search field in Settings.
struct SettingsSearchChrome: ViewModifier {
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        content
            .padding(.horizontal, 7)
            .frame(height: 28)
            .background(palette.field, in: shape)
            .overlay { shape.strokeBorder(palette.edge).allowsHitTesting(false) }
    }
}

/// The search field of a pane, with the magnifier.
struct SettingsSearchField: View {
    let prompt: LocalizedStringKey
    var label: LocalizedStringKey? = nil
    @Binding var text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").font(.system(size: 13))
                .foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .labelsHidden()
                .mutedPlaceholder(prompt, shown: text.isEmpty)
                .accessibilityLabel(label ?? prompt)
        }
        .font(.system(size: 12))
        .modifier(SettingsSearchChrome())
    }
}

struct SettingsBadge: View {
    let text: String
    let color: Color
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5)
        let ink = color.mix(with: .primary, by: scheme == .light ? 0.4 : 0.28)
        Text(text).font(.system(size: 10.5, weight: .medium))
            .fixedSize()
            .foregroundStyle(contrast == .increased ? Color.primary : ink)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .frame(minHeight: 17)
            .background(palette.usesMaterial ? color.opacity(0.13) : palette.plate.mix(with: color, by: 0.13), in: shape)
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(Color.secondary).allowsHitTesting(false)
                }
            }
    }
}

private struct SettingsNoteStyle: ViewModifier {
    let error: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.settingsGroupStyle) private var style

    func body(content: Content) -> some View {
        let dim = scheme == .dark
            ? Color(.sRGB, red: 177/255, green: 177/255, blue: 187/255)
            : Color(.sRGB, red: 103/255, green: 107/255, blue: 115/255)
        let form = style != nil && style?.rows == nil
        content.font(.system(size: 11.5))
            .foregroundStyle(error ? .red : contrast == .increased ? Color.primary : (style == nil ? .secondary : dim))
            // A line in a Settings group takes 15.5 points, as in the design. Setup's lines take 15.
            .lineSpacing(form ? 2 : 1)
            .padding(.vertical, form ? 0.75 : 0)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension Text {
    func settingsNote(error: Bool = false) -> some View {
        modifier(SettingsNoteStyle(error: error))
    }
}

// Settings is hosted in an AppKit window without a SwiftUI navigation scene.
struct SettingsWindowTitle: NSViewRepresentable {
    let title: String

    final class TitleView: NSView {
        var title = "" {
            didSet { if window?.title != title { window?.title = title } }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // The host can still assign its initial title while it attaches the view.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.window?.title = self.title
            }
        }
    }

    func makeNSView(context: Context) -> TitleView { TitleView() }
    func updateNSView(_ view: TitleView, context: Context) { view.title = title }
}
#endif
