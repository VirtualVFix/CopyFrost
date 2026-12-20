// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyNestCore

struct LocalShortcutSettings: View {
    @Binding var preferences: ShortcutPreferences
    let peekEnabled: Bool
    @State private var changing: LocalCommand?
    @State private var confirmingReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            SettingsGroup("Numbered paste", note: "The first nine slots keep their numbers when you scroll or filter. In Quick strip, bare 1–9 also paste. Plain digits stay in the search field while typing.") {
                shortcutRows(numbered: true)
            }
            SettingsGroup("In the panel", note: "Escape closes the current layer. When all records are masked, use the eye button on the item.") {
                shortcutRows(numbered: false)
            }
            Button("Restore default shortcuts…") { confirmingReset = true }
                .buttonStyle(ReviewButtonStyle())
                .accessibilityIdentifier("keyboard.reset")
        }
        .sheet(item: $changing) { command in
            ShortcutEditor(command: command, preferences: $preferences)
        }
        .alert("Restore default shortcuts?", isPresented: $confirmingReset) {
            Button("Cancel", role: .cancel) {}
            Button("Restore Defaults") {
                preferences = ShortcutPreferences()
                GlobalHotkey.restoreDefaults()
            }
        } message: {
            Text("This restores both global shortcuts and all History and Quick strip shortcuts.")
        }
    }

    private func shortcutRows(numbered: Bool) -> some View {
        ForEach(LocalCommand.allCases.filter { $0.usesNumbers == numbered }) { command in
            SettingsRow(command.title, note: command == .peek && !peekEnabled
                        ? "Enable Space peek in View with Paste button selected and the preview pane off." : nil) {
                Button { changing = command } label: {
                    HStack(spacing: 8) {
                        Text(preferences[command].label)
                            .monospacedDigit()
                            .frame(minWidth: 48, minHeight: 22)
                            .padding(.horizontal, 4)
                            .background(.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 4))
                            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color(nsColor: .separatorColor)) }
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 27)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Change shortcut for " + command.title)
                .accessibilityValue(preferences[command].label)
                .accessibilityIdentifier("keyboard." + command.id)
            }
        }
    }
}

private struct ShortcutEditor: View {
    let command: LocalCommand
    @Binding var preferences: ShortcutPreferences
    @State private var draft: LocalShortcut
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(command: LocalCommand, preferences: Binding<ShortcutPreferences>) {
        self.command = command
        _preferences = preferences
        _draft = State(initialValue: preferences.wrappedValue[command])
    }

    private var proposed: ShortcutPreferences {
        var next = preferences
        next.bindings[command] = draft
        return next
    }

    private var issue: String? {
        if let message = proposed.issue(for: command) { return message }
        if GlobalHotkey.overlapsGlobal(draft) { return "A global shortcut already uses these keys." }
        return nil
    }

    var body: some View {
        if command.usesNumbers {
            VStack(alignment: .leading, spacing: 0) {
                Text(command.title).font(.system(size: 16, weight: .bold)).frame(minHeight: 20)
                Text("Choose the modifier keys for all nine slots.")
                    .foregroundStyle(.secondary).frame(minHeight: 16).padding(.top, 6)
                NumberedShortcutControls(draft: $draft).padding(.top, 17)
                Text(issue ?? "Applies to history and Quick strip.")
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
            Text(command.title).font(.headline)
            Text("Press the new shortcut below or choose the keys.").preferenceNote()
            LocalKeyRecorder(value: $draft, numbered: false)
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
                    .accessibilityValue(draft.modifiers.contains(flag) ? "On" : "Off")
                    .accessibilityIdentifier("keyboard.editor.modifier." + flag.label)
                }
                Picker("Key", selection: $draft.key) {
                    ForEach(LocalShortcut.choices, id: \.self) { key in
                        Text(LocalShortcut(key: key, modifiers: []).label).tag(key)
                    }
                }
                .labelsHidden().frame(width: 94)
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
    static let recorderSize = CGSize(width: 344, height: 77)

    private let modifiers: [(flag: ShortcutModifiers, name: String)] = [
        (.control, "Control"), (.option, "Option"), (.shift, "Shift"), (.command, "Command")
    ]

    var body: some View {
        VStack(spacing: 17) {
            LocalKeyRecorder(value: $draft, numbered: true)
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
                    .accessibilityValue(selected ? "On" : "Off")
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
        field.setAccessibilityLabel("Record shortcut")
        field.setAccessibilityIdentifier("keyboard.editor.recorder")
        return field
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Field, context: Context) -> CGSize? {
        numbered ? NumberedShortcutControls.recorderSize : nil
    }

    func updateNSView(_ field: Field, context: Context) {
        field.title = numbered ? "" : value.label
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
