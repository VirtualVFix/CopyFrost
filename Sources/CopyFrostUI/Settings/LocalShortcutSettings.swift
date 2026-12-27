// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import Combine
import SwiftUI
import CopyFrostCore
import KeyboardShortcuts

struct LocalShortcutSettings: View {
    @Binding var preferences: ShortcutPreferences
    let peekEnabled: Bool
    var autoPasteEnabled = true
    @Environment(\.settingsPart) private var part
    @State private var changing: LocalCommand?
    @State private var confirmingReset = false

    private var wording: DeliveryWording { DeliveryWording(autoPasteEnabled: autoPasteEnabled) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if part == nil || part == "keys" {
                numberedShortcuts
                    .accessibilityElement(children: .contain)
            }
            if part == nil || part == "panel" {
                SettingsGroup(String(localized: "In the panel"),
                              note: String(localized: "When all records are masked, use the eye button on the item."), compact: true) {
                    shortcutRows(numbered: false)
                    SettingsRow(String(localized: "Undo an edit"), note: String(localized: "Add Shift to redo.")) {
                        HStack(spacing: 12) {
                            ShortcutKeycap("⌘Z", bright: true)
                            ShortcutKeycap("⌃Z", bright: true)
                        }
                    }
                    SettingsRow(String(localized: "Move a focused item"), note: String(localized: "Press Option and an arrow key, or drag the whole row.")) {
                        HStack(spacing: 12) {
                            ShortcutKeycap("⌥", bright: true)
                            ShortcutKeycap("↑ ↓ ← →", bright: true)
                        }
                    }
                    SettingsRow(String(localized: "Close the current layer")) { ShortcutKeycap("Esc", bright: true) }
                }
            }
            Button("Restore default shortcuts…") { confirmingReset = true }
                .buttonStyle(ReviewButtonStyle())
                .accessibilityIdentifier("keyboard.reset")
            if part == nil || part == "keys" {
                SettingsGroup(String(localized: "File"), compact: true) {
                    SettingsRow(String(localized: "Save to File…"), note: String(localized: "Select an eligible record in History.")) { ShortcutKeycap("⇧⌘S") }
                    SettingsRow(String(localized: "Save editor changes")) { ShortcutKeycap("⌘S") }
                }
                // A narrow window has no spacing of its own, and its groups stay compact.
                .transformEnvironment(\.settingsFormSpacing) { if $0 != nil { $0 = .form } }
            }
        }
        .sheet(item: $changing) { command in
            ShortcutEditor(command: command, wording: wording, preferences: $preferences)
        }
        .question(isPresented: $confirmingReset, ask: {
            .question(String(localized: "Restore default shortcuts?"),
                      String(localized: "This restores both global shortcuts and all History and Quick strip shortcuts."),
                      choices: [String(localized: "Restore Defaults")])
        }, onConfirm: {
            preferences = ShortcutPreferences()
            GlobalHotkey.restoreDefaults()
        })
    }

    @ViewBuilder private var numberedShortcuts: some View {
        if autoPasteEnabled {
            SettingsGroup(String(localized: "Numbered paste"),
                          note: String(localized: "The first nine slots keep their numbers when you scroll or filter. In Quick strip, bare 1–9 also paste. Plain digits stay in the search field while typing."),
                          compact: true, textIdentifier: "keyboard.numbered") {
                shortcutRows(numbered: true)
            }
        } else {
            SettingsGroup(String(localized: "Numbered copy"),
                          note: String(localized: "The first nine slots keep their numbers when you scroll or filter. In Quick strip, bare 1–9 also copy. Plain digits stay in the search field while typing."),
                          compact: true, textIdentifier: "keyboard.numbered") {
                shortcutRows(numbered: true)
            }
            .modifier(SettingsSearchDestination(heading: String(localized: "Numbered paste")))
        }
    }

    private var peekNote: String {
        peekEnabled
            ? String(localized: "Use this shortcut in List only, Space peek or Quick strip.")
            : String(localized: "Side preview shows the selected item. Switch to List only or Quick strip to peek.")
    }

    private func shortcutRows(numbered: Bool) -> some View {
        ForEach(LocalCommand.allCases.filter { $0.usesNumbers == numbered }) { command in
            let title = wording.shortcutTitle(command)
            SettingsRow(title, note: command == .peek ? peekNote : nil) {
                Button { changing = command } label: { ShortcutChangeLabel(keys: preferences[command].label) }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Change shortcut for \(title)"))
                .accessibilityValue(preferences[command].label)
                .accessibilityIdentifier("keyboard." + command.id)
            }
            .accessibilityElement(children: .contain)
        }
    }
}

private struct ShortcutChangeLabel: View {
    let keys: String

    var body: some View {
        HStack(spacing: 8) {
            ShortcutKeycap(keys, editable: true)
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 14)).foregroundStyle(.secondary)
        }
        .frame(minHeight: 25)
        .contentShape(Rectangle())
    }
}

/// A system-wide shortcut as a key cap. The package stores it and records it in the sheet.
struct GlobalShortcutControl: View {
    let name: KeyboardShortcuts.Name
    let history: ShortcutPreferences
    @State private var keys = ""
    @State private var recording = false

    private var title: String { GlobalHotkey.title(name) }

    static func keys(_ shortcut: KeyboardShortcuts.Shortcut?) -> String {
        shortcut.map { "\($0)" } ?? String(localized: "None")
    }

    var body: some View {
        Button { recording = true } label: { ShortcutChangeLabel(keys: keys) }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Change shortcut for \(title)"))
            .accessibilityValue(keys)
            .onAppear(perform: read)
            // The package writes to UserDefaults, both from its recorder and from Restore.
            .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
                .receive(on: RunLoop.main)) { _ in read() }
            .sheet(isPresented: $recording, onDismiss: read) {
                GlobalShortcutSheet(name: name, title: title, history: history)
            }
    }

    private func read() { keys = Self.keys(KeyboardShortcuts.getShortcut(for: name)) }
}

private struct GlobalShortcutSheet: View {
    let name: KeyboardShortcuts.Name
    let title: String
    let history: ShortcutPreferences
    @State private var issue: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(title).font(.headline)
            Text("Press the new shortcut. Delete removes it and Escape stops recording.").preferenceNote()
            GlobalShortcutRecorder(name: name, label: String(localized: "Record shortcut for \(title)"),
                                   history: history, issue: $issue)
                .frame(maxWidth: .infinity)
            if let issue {
                Text(issue).font(.callout).foregroundStyle(.red)
                    .accessibilityIdentifier("keyboard.global.issue")
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(ReviewButtonStyle(primary: true))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("keyboard.global.done")
            }
        }
        .frame(width: 350)
        .padding(20)
    }
}

/// The package saves a shortcut before it reports it, so one that is in use is taken back.
@MainActor
final class GlobalShortcutCheck {
    private let name: KeyboardShortcuts.Name
    private let history: ShortcutPreferences
    private var accepted: KeyboardShortcuts.Shortcut?

    init(name: KeyboardShortcuts.Name, history: ShortcutPreferences) {
        self.name = name
        self.history = history
        accepted = KeyboardShortcuts.getShortcut(for: name)
    }

    /// Why the shortcut was refused, or nil when it stays.
    func recorded(_ shortcut: KeyboardShortcuts.Shortcut?) -> String? {
        let issue = shortcut.flatMap(refusal)
        if issue == nil { accepted = shortcut } else { KeyboardShortcuts.setShortcut(accepted, for: name) }
        GlobalHotkey.registerAll()
        return issue
    }

    private func refusal(_ shortcut: KeyboardShortcuts.Shortcut) -> String? {
        if GlobalHotkey.overlapsHistory(shortcut, history) { return String(localized: "A History shortcut already uses these keys.") }
        return GlobalHotkey.names.first { $0 != name && KeyboardShortcuts.getShortcut(for: $0) == shortcut }
            .map { DeliveryWording.inUse(GlobalHotkey.title($0)) }
    }
}

/// The package's recorder, already recording when the sheet opens. It checks the system and the app's menus itself
/// and shows its own alerts.
private struct GlobalShortcutRecorder: NSViewRepresentable {
    let name: KeyboardShortcuts.Name
    let label: String
    let history: ShortcutPreferences
    @Binding var issue: String?

    func makeNSView(context: Context) -> KeyboardShortcuts.RecorderCocoa {
        _ = GlobalHotkey.recordingObserver
        let check = GlobalShortcutCheck(name: name, history: history)
        let recorder = KeyboardShortcuts.RecorderCocoa(for: name) { issue = check.recorded($0) }
        recorder.setAccessibilityLabel(label)
        recorder.setAccessibilityIdentifier("keyboard.global.recorder")
        // The recorder refuses initial focus until the run loop turns once after it reaches a window.
        DispatchQueue.main.async {
            DispatchQueue.main.async { recorder.window?.makeFirstResponder(recorder) }
        }
        return recorder
    }

    func updateNSView(_ recorder: KeyboardShortcuts.RecorderCocoa, context: Context) {
        recorder.shortcutName = name
    }
}

/// A raised key can be changed. A small flat one is fixed, and dim unless it stands in a list of keys.
struct ShortcutKeycap: View {
    let keys: String
    let editable: Bool
    let bright: Bool
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme

    init(_ keys: String, editable: Bool = false, bright: Bool = false) {
        self.keys = keys
        self.editable = editable
        self.bright = bright
    }

    var body: some View {
        if editable { raised } else { fixed }
    }

    private var raised: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        let colors: [Color] = scheme == .dark
            ? [.white.opacity(0.155), .white.opacity(0.095)]
            : [.white, Color(red: 0.973, green: 0.973, blue: 0.985)]
        return Text(keys)
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .padding(.horizontal, 6)
            .frame(minWidth: 50, minHeight: 23)
            .background {
                shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(scheme == .dark ? 0.23 : 0.12), radius: 1, y: 1)
            }
            .overlay { shape.strokeBorder(palette.edge) }
    }

    private var fixed: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        return Text(keys)
            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
            .foregroundStyle(bright ? Color.primary : palette.dim)
            .padding(.horizontal, 6)
            .frame(minHeight: 17)
            .background(palette.subtle, in: shape)
            .overlay { shape.strokeBorder(palette.edge) }
    }
}

private struct ShortcutEditor: View {
    let command: LocalCommand
    let wording: DeliveryWording
    @Binding var preferences: ShortcutPreferences
    @State private var draft: LocalShortcut
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(command: LocalCommand, wording: DeliveryWording, preferences: Binding<ShortcutPreferences>) {
        self.command = command
        self.wording = wording
        _preferences = preferences
        _draft = State(initialValue: preferences.wrappedValue[command])
    }

    private var title: String { wording.shortcutTitle(command) }
    private var recorderLabel: String { String(localized: "Record shortcut for \(title)") }

    private var proposed: ShortcutPreferences {
        var next = preferences
        next.bindings[command] = draft
        return next
    }

    private var issue: String? { wording.shortcutIssue(proposed, for: command) }

    var body: some View {
        if command.usesNumbers {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 16, weight: .bold)).frame(minHeight: 20)
                Text("Choose the modifier keys for all nine slots.")
                    .foregroundStyle(.secondary).frame(minHeight: 16).padding(.top, 6)
                NumberedShortcutControls(draft: $draft, recorderLabel: recorderLabel).padding(.top, 17)
                Text(issue ?? String(localized: "Applies to history and Quick strip."))
                    .foregroundStyle(issue == nil ? Color.secondary : .red)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 16).padding(.top, 13)
                    .accessibilityIdentifier("keyboard.editor.status")
                footer.padding(.top, 16)
            }
            .font(.system(size: 12))
            .frame(width: NumberedShortcutControls.recorderSize.width).padding(21)
            .background(plate)
        } else {
            singleKeyEditor
        }
    }

    private var plate: Color {
        if contrast == .increased { return Color(nsColor: .windowBackgroundColor) }
        return scheme == .dark
            ? Color(red: 34/255, green: 34/255, blue: 40/255)
            : Color(red: 244/255, green: 244/255, blue: 247/255)
    }

    private var singleKeyEditor: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(title).font(.headline)
            Text("Press the new shortcut below or choose the keys.").preferenceNote()
            LocalKeyRecorder(value: $draft, numbered: false, label: recorderLabel)
                .frame(maxWidth: .infinity, minHeight: 40)
            HStack(spacing: 5) {
                ForEach([ShortcutModifiers.control, .option, .shift, .command], id: \.self) { flag in
                    Button(flag.label) {
                        if draft.modifiers.contains(flag) { draft.modifiers.remove(flag) }
                        else { draft.modifiers.insert(flag) }
                    }
                    .frame(minWidth: 38)
                    .tint(draft.modifiers.contains(flag) ? Color.accentColor : Color.gray)
                    .buttonStyle(.borderedProminent)
                    .accessibilityValue(draft.modifiers.contains(flag) ? String(localized: "On") : String(localized: "Off"))
                    .accessibilityIdentifier("keyboard.editor.modifier." + flag.label)
                }
                MenuField(String(localized: "Key"), selection: $draft.key,
                          choices: LocalShortcut.choices.map { ($0, LocalShortcut(key: $0, modifiers: []).label) })
                    .frame(width: 94)
                    .accessibilityIdentifier("keyboard.editor.key")
            }
            if let issue {
                Text(issue).font(.callout).foregroundStyle(.red)
            }
            footer
        }.frame(width: 350).padding(20)
    }

    private var footer: some View {
        HStack(spacing: 9) {
            if command.usesNumbers {
                Button { draft = command.standard } label: {
                    Text("Use default")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.accentColor)
                        .frame(height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("keyboard.editor.default")
            } else {
                Button("Use Default") { draft = command.standard }.buttonStyle(ReviewButtonStyle())
                    .accessibilityIdentifier("keyboard.editor.default")
            }
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(ReviewButtonStyle(width: 64)).keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("keyboard.editor.cancel")
            Button("Save") {
                guard issue == nil, proposed.isValid else { return }
                preferences = proposed
                dismiss()
            }
            .buttonStyle(ReviewButtonStyle(primary: true, width: 51))
            .keyboardShortcut(.defaultAction)
            .disabled(issue != nil)
            .accessibilityIdentifier("keyboard.editor.save")
        }
    }
}

struct NumberedShortcutControls: View {
    @Binding var draft: LocalShortcut
    var recorderLabel = String(localized: "Record shortcut")
    static let recorderSize = CGSize(width: 344, height: 77)

    private let modifiers: [(flag: ShortcutModifiers, name: String)] = [
        (.control, String(localized: "Control")), (.option, String(localized: "Option")),
        (.shift, String(localized: "Shift")), (.command, String(localized: "Command"))
    ]

    var body: some View {
        VStack(spacing: 17) {
            LocalKeyRecorder(value: $draft, numbered: true, label: recorderLabel)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 9))
                .overlay {
                    RoundedRectangle(cornerRadius: 9).strokeBorder(Color.accentColor).allowsHitTesting(false)
                    Text(draft.label)
                        .font(.system(size: 18, weight: .medium)).tracking(1)
                        .padding(.horizontal, 12).frame(minWidth: 76, minHeight: 35)
                        .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
                        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color(nsColor: .separatorColor)) }
                        .accessibilityHidden(true).allowsHitTesting(false)
                }
            HStack(spacing: 6) {
                ForEach(modifiers, id: \.flag) { modifier in
                    let selected = draft.modifiers.contains(modifier.flag)
                    Button {
                        draft.modifiers.formSymmetricDifference(modifier.flag)
                    } label: {
                        Text(modifier.flag.label)
                            .font(.system(size: 16))
                            .foregroundStyle(selected ? Color.accentColor : .primary)
                            .frame(width: 38, height: 32)
                            .background(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.055),
                                        in: RoundedRectangle(cornerRadius: 6))
                            .overlay {
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(selected ? Color.accentColor : Color(nsColor: .separatorColor))
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(modifier.name)
                    .accessibilityValue(selected ? String(localized: "On") : String(localized: "Off"))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("keyboard.editor.modifier." + modifier.flag.label)
                }
                Spacer()
                Text("1–9").font(.system(size: 11, weight: .medium))
                    .frame(width: 67, height: 30)
                    .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 4))
                    .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color(nsColor: .separatorColor)) }
                    .accessibilityIdentifier("keyboard.editor.slots")
            }
        }
        .frame(width: Self.recorderSize.width)
    }
}

/// A focused view only. There is no global event monitor and no access outside the sheet.
private struct LocalKeyRecorder: NSViewRepresentable {
    @Binding var value: LocalShortcut
    let numbered: Bool
    let label: String

    final class Field: NSButton {
        var onPress: ((NSEvent) -> Bool)?
        override var focusRingMaskBounds: NSRect { isBordered ? super.focusRingMaskBounds : bounds }
        override func drawFocusRingMask() {
            if isBordered { super.drawFocusRingMask() }
            else { NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill() }
        }
        override var acceptsFirstResponder: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self) }
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            if window?.firstResponder === self, onPress?(event) == true { return true }
            return super.performKeyEquivalent(with: event)
        }
        override func keyDown(with event: NSEvent) {
            if onPress?(event) != true { super.keyDown(with: event) }
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { window.makeFirstResponder(self) }
        }
    }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.bezelStyle = .rounded
        field.isBordered = !numbered
        field.setAccessibilityIdentifier("keyboard.editor.recorder")
        return field
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Field, context: Context) -> CGSize? {
        numbered ? NumberedShortcutControls.recorderSize : nil
    }

    func updateNSView(_ field: Field, context: Context) {
        field.title = numbered ? "" : value.label
        field.setAccessibilityLabel(label)
        field.setAccessibilityValue(value.label)
        field.onPress = { event in
            guard event.keyCode != 53, event.keyCode != 48,
                  let key = LocalShortcut.eventKey(code: event.keyCode, characters: event.charactersIgnoringModifiers),
                  LocalShortcut.choices.contains(key) else { return false }
            value = LocalShortcut(key: numbered ? "1–9" : key, modifiers: .init(event.modifierFlags))
            return true
        }
    }
}
#endif
