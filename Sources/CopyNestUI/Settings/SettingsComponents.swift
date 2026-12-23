// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyNestCore
import SwiftUI

extension EnvironmentValues {
    @Entry var settingsSearchTarget: SettingsSearch.Item? = nil
}

struct SettingsSearchAnchor: PreferenceKey {
    static var defaultValue: String? { nil }
    static func reduce(value: inout String?, nextValue: () -> String?) {
        value = value ?? nextValue()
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
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(Color.accentColor, lineWidth: 1.5)
                        .padding(-5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .id(heading)
            .preference(key: SettingsSearchAnchor.self, value: matched ? heading : nil)
    }
}

struct SettingsPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 19)
                .padding(.top, 17)
                .padding(.bottom, 24)
        }
        .accessibilityIdentifier("settings.page")
    }
}

struct SettingsGroup<Content: View>: View {
    let title: String
    let note: String?
    let badge: String?
    let compact: Bool
    let content: Content

    init(_ title: String, note: String? = nil, badge: String? = nil, compact: Bool = false,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.badge = badge
        self.compact = compact
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Text(title).font(.system(size: 12, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                if let badge { SettingsBadge(text: badge, color: .orange) }
            }
            .frame(minHeight: 16)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Divider() }
                        row
                            .frame(maxWidth: .infinity, minHeight: compact ? 24 : 20, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, compact ? 5 : 10)
                    }
                }
            }
            .background(.primary.opacity(0.055))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(Color(nsColor: .separatorColor))
                    .allowsHitTesting(false)
            }
            if let note {
                Text(note).settingsNote().lineSpacing(2).padding(.horizontal, 3)
            }
        }
        .font(.system(size: 12.5))
        .modifier(SettingsSearchDestination(heading: title))
    }
}

struct SettingsRow<Control: View>: View {
    let title: String
    let note: String?
    let control: Control

    init(_ title: String, note: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.note = note
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fixedSize(horizontal: false, vertical: true)
                if let note { Text(note).settingsNote() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) { control }
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

struct SettingsSwitch: View {
    let title: String
    let note: String?
    @Binding var isOn: Bool

    init(_ title: String, note: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.note = note
        _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fixedSize(horizontal: false, vertical: true)
                if let note { Text(note).settingsNote() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .font(.system(size: 12.5))
        }
        .toggleStyle(.switch)
        .controlSize(.large)
        .tint(.green)
        .accessibilityLabel(title)
        .accessibilityHint(note ?? "")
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
        .init(value: true, identifier: "general.delivery.paste", title: "Paste on click",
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
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ForEach(choices, id: \.value) { choice in
                if choice.value != choices.first?.value { Divider() }
                option(choice)
            }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .overlay {
            if focused {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .onKeyPress(keys: [.upArrow, .leftArrow, .downArrow, .rightArrow], phases: .down) { press in
            guard isEnabled, press.modifiers.intersection([.command, .option, .control, .shift]).isEmpty else {
                return .ignored
            }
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
        .padding(.horizontal, -12)
        .padding(.vertical, -10)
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
            focused = true
            if !selected { selection = choice.value }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(choice.title).fontWeight(.semibold)
                        if choice.isDefault { SettingsBadge(text: "Default", color: .blue) }
                    }
                    Text(choice.note).settingsNote()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(selected ? Color.accentColor.opacity(0.17) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}

struct SettingsBadge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text).font(.system(size: 10.5, weight: .semibold))
            .fixedSize()
            .foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 5))
    }
}

extension Text {
    func settingsNote() -> some View {
        font(.system(size: 11.5)).foregroundStyle(.secondary)
            .lineSpacing(1).fixedSize(horizontal: false, vertical: true)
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
