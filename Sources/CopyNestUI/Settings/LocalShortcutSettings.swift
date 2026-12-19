// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyNestCore

struct LocalShortcutSettings: View {
    @Binding var preferences: ShortcutPreferences
    @State private var changing: LocalCommand?
    @State private var confirmingReset = false

    var body: some View {
        Section("In History and Quick strip") {
            ForEach(LocalCommand.allCases, id: \.self) { command in
                LabeledContent(command.title) {
                    Button {
                        changing = command
                    } label: {
                        Text(preferences[command].label)
                            .monospacedDigit()
                            .frame(minWidth: 84)
                    }
                    .accessibilityLabel("Change shortcut for " + command.title)
                }
            }
            Text("Only items with a number respond to numbered paste. Quick strip also accepts 1–9 without modifiers. Escape closes the panel.").preferenceNote()
            Button("Restore Default Shortcuts…") { confirmingReset = true }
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
}

private struct ShortcutEditor: View {
    let command: LocalCommand
    @Binding var preferences: ShortcutPreferences
    @State private var draft: LocalShortcut
    @Environment(\.dismiss) private var dismiss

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
        VStack(alignment: .leading, spacing: 15) {
            Text(command.title).font(.headline)
            Text(command.usesNumbers ? "Choose modifiers for all nine numbered slots." : "Press the new shortcut below or choose the keys.").preferenceNote()
            LocalKeyRecorder(value: $draft, numbered: command.usesNumbers)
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
                }
                if command.usesNumbers { Text("1–9").frame(minWidth: 70) }
                else {
                    Picker("Key", selection: $draft.key) {
                        ForEach(LocalShortcut.choices, id: \.self) { key in
                            Text(LocalShortcut(key: key, modifiers: []).label).tag(key)
                        }
                    }.labelsHidden().frame(width: 94)
                }
            }
            if let issue {
                Text(issue).font(.callout).foregroundStyle(.red)
            }
            HStack {
                Button("Use Default") { draft = command.standard }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    guard issue == nil, proposed.isValid else { return }
                    preferences = proposed
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(issue != nil)
            }
        }.frame(width: 350).padding(20)
    }
}

/// A focused view only. There is no global event monitor and no access outside the sheet.
private struct LocalKeyRecorder: NSViewRepresentable {
    @Binding var value: LocalShortcut
    let numbered: Bool

    final class Field: NSButton {
        var onPress: ((NSEvent) -> Bool)?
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
        field.setAccessibilityLabel("Record shortcut")
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        field.title = value.label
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
