// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyNestCore
import SwiftUI

extension EnvironmentValues {
    @Entry var settingsSearchTarget: SettingsSearch.Item? = nil
    @Entry fileprivate var settingsGroupStyle: SettingsGroupStyle? = nil
    @Entry var settingsFormSpacing: SettingsFormSpacing? = nil
}

enum SettingsFormSpacing {
    case controls, captioned, shortcuts

    init?(part: String?) {
        switch part {
        case "layout", "content", "strip", "font": self = .controls
        case "delivery", "reset", "limits", "media", "proxies", "lock", "history", "macos", "app":
            self = .captioned
        case "panel": self = .shortcuts
        default: return nil
        }
    }

    var isForm: Bool { self != .shortcuts }

    var padding: CGFloat {
        switch self {
        case .controls: 6
        case .captioned: 10
        case .shortcuts: 2
        }
    }

    var minHeight: CGFloat {
        switch self {
        case .controls: 40
        case .captioned: 38
        case .shortcuts: 28
        }
    }
}

private struct SettingsGroupStyle {
    let compact: Bool
    let spacing: SettingsFormSpacing?
    static let inset: CGFloat = 12
    var padding: CGFloat { spacing?.padding ?? (compact ? 5 : 6) }
    var minHeight: CGFloat { spacing?.minHeight ?? (compact ? 34 : 40) }
    var labelSize: CGFloat { compact ? 12.5 : 13 }
}

private struct SettingsSeparator: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(contrast == .increased ? 0.55 : 0.13))
            .frame(height: 1)
            .padding(.horizontal, SettingsGroupStyle.inset)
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
            let topInset: CGFloat = spacing?.isForm == true ? 19 : 15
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
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var fill: Color {
        if contrast == .increased { return Color(nsColor: .controlBackgroundColor) }
        if scheme == .dark { return palette.subtle }
        return Color(.sRGB, red: 233/255, green: 233/255, blue: 238/255)
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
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
    let content: Content
    @Environment(\.settingsFormSpacing) private var spacing

    init(_ title: String, note: String? = nil, badge: String? = nil, compact: Bool = false,
         textIdentifier: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.badge = badge
        self.compact = compact
        self.textIdentifier = textIdentifier
        self.content = content()
    }

    var body: some View {
        let style = SettingsGroupStyle(compact: compact, spacing: spacing)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                let heading = Text(title).font(.system(size: 12.5, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let textIdentifier { heading.accessibilityIdentifier(textIdentifier + ".heading") }
                else { heading }
                if let badge { SettingsBadge(text: badge, color: .orange) }
            }
            .frame(minHeight: 16)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { SettingsSeparator() }
                        row
                            .padding(.horizontal, SettingsGroupStyle.inset)
                            .padding(.vertical, style.padding)
                            .frame(maxWidth: .infinity, minHeight: style.minHeight, alignment: .leading)
                    }
                }
            }
            .font(.system(size: style.labelSize))
            .modifier(SettingsSurface())
            if let note {
                let help = Text(note).settingsNote().padding(.horizontal, 2)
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
    @Environment(\.settingsFormSpacing) private var spacing
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let form = spacing?.isForm == true
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(title).fixedSize(horizontal: false, vertical: true)
                if let warning { SettingsBadge(text: warning, color: NoticeTone.warning(scheme)) }
            }
            .frame(minHeight: form ? 17 : nil)
            if let note {
                Text(note).settingsNote(error: noteIsError)
                    .frame(maxWidth: spacing == .controls ? 400 : nil, minHeight: form ? 15 : nil,
                           alignment: .leading)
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
    @Binding var isOn: Bool
    @Environment(\.settingsGroupStyle) private var style
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ title: String, note: String? = nil, warning: String? = nil, isOn: Binding<Bool>) {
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
            SettingsRowLabel(title: title, note: note, warning: warning)
                .font(.system(size: style?.labelSize ?? 12.5))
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
    static let delivery: [SettingsChoice<Bool>] = [
        .init(value: true, identifier: "general.delivery.paste", title: "Paste into active app",
              note: "Send Paste actions to the previous app. Requires Accessibility. If unavailable, press ⌘V after copying."),
        .init(value: false, identifier: "general.delivery.copy", title: "Copy to the clipboard",
              note: "I’ll press ⌘V myself.")
    ]

    static let reveal: [SettingsChoice<CredentialRevealPolicy>] = [
        .init(value: .onceUntilLock, identifier: "security.reveal.once", title: "Once until locked",
              note: "Ask on the first reveal after launch or lock. Then reveal any secret without another prompt.",
              isDefault: true),
        .init(value: .everyTime, identifier: "security.reveal.every", title: "Every reveal",
              note: "Ask each time you reveal a secret, even if you just hid the same item.")
    ]

    static let recording: [SettingsChoice<RecordingMode>] = [
        .init(value: .exclude, identifier: "security.recording.exclude", title: "Exclude from recordings",
              note: "Keep all windows open on your Mac. Ask compatible recorders to exclude CopyFrost.", isDefault: true),
        .init(value: .manualMask, identifier: "security.recording.manual", title: "Manual masking",
              note: "Start with all records masked, even without detection. Use Mask records in the menu to turn it on or off."),
        .init(value: .excludeAndMask, identifier: "security.recording.combined", title: "Exclude and mask on detection",
              note: "Request exclusion and start masking when recording is detected. The menu switch can override masking for that recording.")
    ]
}

struct SettingsRadioGroup<Value: Hashable & Sendable>: View {
    let title: String
    @Binding var selection: Value
    let choices: [SettingsChoice<Value>]
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.settingsGroupStyle) private var style
    @Environment(\.paperNestPalette) private var palette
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
                    HStack(spacing: 5) {
                        Text(choice.title).font(.system(size: 12.5, weight: .medium))
                            .fixedSize(horizontal: false, vertical: true)
                        if choice.isDefault { SettingsBadge(text: "Default", color: .blue) }
                    }
                    .frame(minHeight: 17)
                    Text(choice.note).settingsNote()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, SettingsGroupStyle.inset)
            .padding(.vertical, 9)
            .background(selected ? palette.selection : Color.clear)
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
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let on = contrast == .increased ? Color.primary : Color(.sRGB, red: 7/255, green: 133/255, blue: 1)
        Circle()
            .fill(selected ? on : palette.panel)
            .overlay {
                if selected {
                    Circle().fill(contrast == .increased ? palette.panel : .white).frame(width: 5, height: 5)
                } else {
                    Circle().strokeBorder(palette.edge)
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
            .background(palette.panel.opacity(0.7), in: shape)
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
        content.font(.system(size: 11.5))
            .foregroundStyle(error ? .red : contrast == .increased ? Color.primary : (style == nil ? .secondary : dim))
            .lineSpacing(style?.compact == false ? 2 : 1)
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
