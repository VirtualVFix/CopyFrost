// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import CopyFrostCore

enum TransformSettingsReview {
    case restore(TransformConfig)
    case delete(TransformRecipe)

    var title: String {
        switch self {
        case .restore: String(localized: "Restore transform defaults?")
        case .delete: String(localized: "Delete transform?")
        }
    }

    var message: String {
        switch self {
        case .restore:
            String(localized: "This removes all source app rules, turns on all built-in transforms and turns off your custom recipes without deleting them. It also resets formatting options and turns off “Restore layout on copy” for Terminal.")
        case .delete:
            String(localized: "This also removes its source app rules and any pin in your Custom transform list.")
        }
    }

    var action: String {
        switch self {
        case .restore: String(localized: "Restore defaults")
        case .delete: String(localized: "Delete")
        }
    }

    var identifier: String {
        switch self {
        case .restore: "transforms.reset"
        case .delete: "transforms.delete"
        }
    }

    func change(over current: TransformConfig, confirmed: Bool) -> TransformConfig? {
        guard confirmed else { return nil }
        var next = current
        switch self {
        case .restore(let reviewed):
            guard current == reviewed else { return nil }
            next.restoreDefaults()
        case .delete(let recipe):
            guard current.recipes.contains(recipe) else { return nil }
            next.removeRecipe(id: recipe.transformID)
        }
        return next
    }
}

public struct TransformsSettingsPane: View {
    @Binding private var config: TransformConfig
    private let onReviewTerminal: (() -> Void)?
    let onOpenHistory: (() -> Void)?
    private let onPinNewTransform: ((TransformID) -> Void)?
    /// Set when the window heading shows "New transform…" and counts its clicks.
    private let newTransformRequest: Int?
    /// The key that repeats a transform, as the built-ins note names it.
    private let repeatKey: String?
    private let pastes: Bool
    @Environment(\.settingsPart) private var part
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.paperNestPalette) private var palette
    @State private var draft: TransformDraft?
    @State private var review: TransformSettingsReview?
    @State private var addingRule = false
    @State private var showingSample = false
    @State private var example = BuiltinTransform.jsonPretty

    public init(config: Binding<TransformConfig>, onReviewTerminal: (() -> Void)? = nil,
                onOpenHistory: (() -> Void)? = nil, onPinNewTransform: ((TransformID) -> Void)? = nil,
                newTransformRequest: Int? = nil, repeatKey: String? = nil, pastes: Bool = false) {
        _config = config
        self.onReviewTerminal = onReviewTerminal
        self.onOpenHistory = onOpenHistory
        self.onPinNewTransform = onPinNewTransform
        self.newTransformRequest = newTransformRequest
        self.repeatKey = repeatKey
        self.pastes = pastes
    }

    private func enabled(_ id: TransformID) -> Binding<Bool> {
        Binding(get: { config.transform(withID: id) != nil },
                set: { config.setEnabled($0, for: id) })
    }

    public var body: some View {
        SettingsPage {
            #if COPYFROST_NEW_TRANSFORM
            if newTransformRequest == nil, let part, part != "recipes" && part != "pinned" {
                HStack {
                    Spacer()
                    newTransform
                }
            }
            #endif
            if part == nil || part == "recipes" {
                custom
                examples
            }
            if part == nil || part == "format" {
                terminal
                color
            }
            if part == nil || part == "rules" {
                rules
            }
            if part == nil || part == "builtins" {
                builtins
                HStack {
                    Button("Restore defaults") { review = restoreReview }
                        .buttonStyle(.link)
                        .accessibilityIdentifier("transforms.reset")
                    Spacer()
                    if let onOpenHistory {
                        Button("Try in history", action: onOpenHistory)
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .accessibilityIdentifier("transforms.history")
                    }
                }
            }
        }
        .id(part)
        .toggleStyle(.switch)
        #if COPYFROST_NEW_TRANSFORM
        .onChange(of: newTransformRequest) { _, request in
            if request != nil, part != "recipes", draft == nil { draft = TransformExample.newDraft(in: config) }
        }
        #endif
        .sheet(item: $draft) { item in
            TransformEditor(config: $config, initial: item, onPinNewTransform: onPinNewTransform)
        }
        .question($review, ask: { item in
            let alert = NSAlert.question(item.title, item.message, choices: [item.action], removing: item.action)
            for (button, role) in zip(alert.buttons, [".cancel", ".confirm"]) {
                button.setAccessibilityIdentifier(item.identifier + role)
            }
            return alert
        }, onConfirm: { finish($0, confirmed: true) })
    }

    var restoreReview: TransformSettingsReview { .restore(config) }

    func finish(_ item: TransformSettingsReview, confirmed: Bool) {
        if let next = item.change(over: config, confirmed: confirmed) { config = next }
    }

    static func repeatKey(_ shortcuts: ShortcutPreferences) -> String? {
        shortcuts.issue(for: .repeatTransform) == nil ? shortcuts[.repeatTransform].label : nil
    }

    static func builtinsNote(repeatKey: String?) -> String {
        let note = String(localized: "Turn off a transform to hide it and pause its rules.")
        guard let repeatKey else { return note }
        return [note, String(localized: "Use \(repeatKey) to repeat your last successful transform.")].asSentences
    }

    private var builtins: some View {
        SettingsGroup(String(localized: "In the Transform menu"), note: Self.builtinsNote(repeatKey: repeatKey), compact: true) {
            // Keep the text actions together in Settings. The active preset controls menu order.
            builtinRows(BuiltinTransform.basic.filter { $0 != .colorFormat } + [.colorFormat])
            DisclosureGroup("More built-in transforms") {
                VStack(spacing: 10) {
                    builtinRows(BuiltinTransform.allCases.filter { !BuiltinTransform.basic.contains($0) })
                }.padding(.vertical, 6)
            }
            .accessibilityIdentifier("transforms.more")
        }
    }

    private func builtinRows(_ values: [BuiltinTransform]) -> some View {
        ForEach(values, id: \.id) { builtin in
            HStack(spacing: 12) {
                HStack(spacing: 9) {
                    TransformIcon(builtin).foregroundStyle(contrast == .increased ? Color.primary : PreviewText.Ink.dim)
                    Text(builtin.title).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(builtin.title)
                .accessibilityAddTraits(.isStaticText)
                Spacer(minLength: 0)
                Toggle(builtin.title, isOn: enabled(builtin.id))
                    .labelsHidden()
                    .tint(.green)
                    .accessibilityLabel(builtin.title)
                    .accessibilityIdentifier("transforms.enabled.\(builtin.id.rawValue)")
            }
        }
    }

    #if COPYFROST_NEW_TRANSFORM
    private var newTransform: some View {
        Self.newButton(primary: part != nil && part != "recipes") { draft = TransformExample.newDraft(in: config) }
    }

    static func newButton(primary: Bool, compact: Bool = true, action: @escaping () -> Void) -> some View {
        NewTransformButton(primary: primary, compact: compact, action: action)
            .accessibilityIdentifier("transforms.new")
    }

    private static let customNote: String? = "Enter sample text and run a test before saving. The editor shows limits, results and errors in place."
    #else
    private static let customNote: String? = nil
    #endif

    private var custom: some View {
        SettingsGroup(String(localized: "My transforms"), note: Self.customNote) {
            ForEach(config.recipes) { recipe in
                SettingsRow(recipe.name) {
                    if TransformEditorSession.allows(recipe.mode) {
                        #if DEBUG && COPYFROST_CODE_TOOLS
                        if recipe.mode == .code {
                            SettingsBadge(text: "Debug", color: .orange)
                        }
                        #endif
                        Button("Edit & test") { draft = TransformDraft(editing: recipe) }
                            .buttonStyle(.link)
                            .accessibilityIdentifier("transforms.edit.\(recipe.id.uuidString)")
                    } else {
                        Text("Code").foregroundStyle(.secondary)
                            .accessibilityLabel("Code transform, editing unavailable")
                    }
                    Button { review = .delete(recipe) } label: { Image(systemName: "trash") }
                        .buttonStyle(ReviewIconStyle())
                        .accessibilityLabel("Delete transform")
                        .accessibilityIdentifier("transforms.delete.\(recipe.id.uuidString)")
                    Toggle(recipe.name, isOn: enabled(recipe.transformID)).labelsHidden()
                }
            }
            #if COPYFROST_NEW_TRANSFORM
            SettingsRow(TransformEditorSession.allows(.code) ? "Steps or code" : "Steps") {
                newTransform
            }
            #else
            if config.recipes.isEmpty {
                Text("No custom transforms").foregroundStyle(.secondary)
                    .accessibilityIdentifier("transforms.empty")
            }
            #endif
            if !config.userScripts.isEmpty {
                Text("Legacy JavaScript is inactive. Create and test a text recipe to replace it.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var terminal: some View {
        let disabled = config.disabledBuiltins.contains(BuiltinTransform.terminalLayout.id)
        return SettingsGroup(String(localized: "Terminal copies"), note: disabled
            ? String(localized: "Enable Restore terminal layout in the Transform menu first.")
            : String(localized: "Separate list items, indent wrapped text and keep URLs intact. Missing breaks are estimated. The system clipboard stays unchanged.")) {
            SettingsSwitch(String(localized: "Restore layout on copy"),
                           note: String(localized: "For new plain text from Terminal. Skip secrets, code and commands."),
                           isOn: $config.restoreTerminalOnCopy)
                .disabled(disabled)
                .accessibilityIdentifier("transforms.terminal.auto")
            SettingsRow(String(localized: "Line width")) {
                TerminalWidthPicker(width: $config.options.terminalWidth)
            }
            SettingsRow(String(localized: "Sample output")) {
                Button("Simulate Terminal copy") { showingSample.toggle() }
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .accessibilityIdentifier("transforms.terminal.simulate")
            }
            if showingSample {
                let address = "https://example.invalid/reference"
                let sample = String(localized: "To do: 1. Review the list. 2. Open \(address) for more information.",
                                    comment: "Made-up sample text. Keep line breaks, tabs and markers.")
                let output = config.restoredTerminalText(sample, sourceBundleID: "com.apple.Terminal") ?? sample
                TransformPreviewText(text: output, maxHeight: 138, terminal: true)
                    .accessibilityIdentifier("transforms.terminal.sample")
            }
            if let onReviewTerminal {
                SettingsRow(String(localized: "Existing item"), note: String(localized: "Compare both versions before replacing stored text.")) {
                    Button("Review & replace…", action: onReviewTerminal)
                        .buttonStyle(ReviewButtonStyle(compact: true))
                        .disabled(disabled)
                        .accessibilityIdentifier("transforms.terminal.review")
                }
            }
        }
    }

    private var color: some View {
        SettingsGroup(String(localized: "Color format"), note: String(localized: "CMYK uses an approximate conversion without a printer profile. The color preview lets you change the format for one item.")) {
            SettingsRow(String(localized: "Default output")) {
                ColorFormatPicker(format: $config.options.colorFormat, title: String(localized: "Default output"),
                                  height: 25, fill: \.chrome)
            }
            HStack(spacing: 9.5) {
                TransformSwatch(source: "#0A84FF")
                Text(verbatim: "#0A84FF")
                Spacer()
                Text(verbatim: (try? config.options.colorFormat.convert("#0A84FF")) ?? "")
                    .font(.system(size: 11.5, design: .monospaced))
            }
            #if COPYFROST_NEW_TRANSFORM
            SettingsRow("Save a custom format") {
                NewTransformButton(title: "New color transform…", primary: false, compact: true) {
                    let format = config.options.colorFormat.rawValue
                    var preset = TransformDraft()
                    preset.name = "Color to \(format)"
                    preset.source = "color(\"\(format)\")"
                    preset.sample = "#0A84FF"
                    draft = preset
                }
                .accessibilityIdentifier("transforms.color.new")
            }
            #endif
        }
    }

    private var examples: some View {
        let sample = Self.sample(for: example)
        return SettingsGroup(String(localized: "Built-in examples"),
                             note: String(localized: "Examples use sample text. The original clip stays unchanged.")) {
            SettingsRow(String(localized: "Sample")) {
                MenuField(String(localized: "Preview transform"), selection: $example,
                          choices: BuiltinTransform.allCases.map { ($0, $0.title) }, height: 25, fill: \.chrome)
                    .fixedSize().accessibilityIdentifier("transforms.example")
            }
            if example == .jsonPretty {
                SettingsRow(String(localized: "Indentation")) {
                    MenuField(String(localized: "JSON indentation"), selection: $config.options.jsonIndent,
                              choices: JSONIndent.allCases.map { ($0, $0.title) }, height: 25, fill: \.chrome)
                        .fixedSize().accessibilityIdentifier("transforms.indent")
                }
            } else if example == .trimWhitespace {
                SettingsRow(String(localized: "Collapse repeated spaces")) {
                    Toggle("Collapse spaces and tabs", isOn: $config.options.collapseWhitespace)
                        .labelsHidden().accessibilityIdentifier("transforms.collapse")
                }
            }
            VStack(spacing: 0) {
                exampleText(String(localized: "Original"), text: sample.replacingOccurrences(of: "\u{1B}", with: #"\u001B"#))
                Divider()
                exampleText(String(localized: "Result"),
                            text: (try? example.apply(sample, options: config.options)) ?? String(localized: "No valid result"),
                            tint: palette.link)
                    .background(palette.preview)
            }
            // The cells reach the group's edges, past the padding of an ordinary row.
            .padding(.horizontal, -12).padding(.vertical, -6)
        }
    }

    private func exampleText(_ label: String, text: String, tint: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).font(.system(size: 11.5, weight: .medium)).foregroundStyle(tint ?? palette.dim)
                .frame(height: 16)
            Text(verbatim: text).font(.system(size: 11.7, design: .monospaced)).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .padding(.vertical, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    static func sample(for example: BuiltinTransform) -> String {
        switch example {
        case .terminalLayout: String(localized: "- Done. Reviewed the design. - Next. Verify the menu and shortcuts.", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .trimWhitespace: "  Meet   at  noon.  "
        case .stripRichText, .base64Encode: "CopyFrost"
        case .straightQuotes: "“" + String(localized: "A fresh start", comment: "Made-up sample text. Keep line breaks, tabs and markers.") + "”"
        case .jsonPretty: #"{"tabs":3,"view":"list"}"#
        case .jsonMinify: "{\n  \"tabs\": 3,\n  \"view\": \"list\"\n}"
        case .base64Decode: "Q29weUZyb3N0"
        case .urlDecode: "Field%20notes%20%26%20ideas"
        case .colorFormat, .cssToken: "#0A84FF"
        case .fence: "let open = true"
        case .ansi: "\u{1B}[32m" + String(localized: "Build succeeded", comment: "Made-up sample text. Keep line breaks, tabs and markers.") + "\u{1B}[0m"
        case .prompt: String(localized: "Prompt: Summarize\n## Format\nThree points", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .context: String(localized: "Harbor notes", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .extract: String(localized: "Sample", comment: "Made-up sample text. Keep line breaks, tabs and markers.") + "\n~~~swift\nlet open = true\n~~~"
        case .cleanmd: String(localized: "## Review **captions**", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .unwrap: String(localized: "Check the first\nclip today.", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .hyphens: String(localized: "sub-\ntitles", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .bullets: String(localized: "Intro\nCredits", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .quote: String(localized: "Review at noon", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .linkmd: "https://example.org"
        case .cite: String(localized: "Coastlines.pdf", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .dedupe, .sort: String(localized: "Pier\nPier\nBay", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .csv, .tablemd: String(localized: "Name\tTime\nHarbor\t02:14", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .imageMd: String(localized: "Evening sail.jpg", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .fileName: "Movies/" + String(localized: "Harbor cut.mp4", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .duration: "8 seconds"
        case .timecode: "00:00:02.400"
        case .srt: "1\n00:00:02,400 --> 00:00:04,500\n" + String(localized: "Hello", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        case .untimed, .cueList: "00:02.400 --> 00:04.500\n" + String(localized: "Welcome.", comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        }
    }

    private var rules: some View {
        let rows = SourceAppRule.rows(in: config)
        let note = pastes
            ? String(localized: "A rule previews the result on Paste. A manual choice takes priority. Secrets and items without text are skipped.")
            : String(localized: "A rule previews the result on Copy. A manual choice takes priority. Secrets and items without text are skipped.")
        return SettingsGroup(String(localized: "Rules by source app"), note: note) {
            ForEach(rows) { rule in
                SettingsRow(rule.name, note: rule.note) {
                    MenuField(title: String(localized: "Transform for \(rule.name)"), value: title(of: rule.transform), height: 25,
                              fill: \.chrome) {
                        ForEach(config.availableTransforms(), id: \.id) { transform in
                            Button(transform.displayTitle) { config.setRule(transform.id, for: rule.id) }
                        }
                    }
                    .fixedSize()
                    Button { config.removeRule(for: rule.id) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(ReviewIconStyle())
                        .accessibilityLabel(String(localized: "Remove rule for \(rule.name)"))
                }
            }
            SettingsRow(rows.isEmpty ? String(localized: "No automatic rules") : String(localized: "Source apps")) {
                Button("+ Add rule…") { addingRule = true }
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .disabled(config.availableTransforms().isEmpty)
                    .accessibilityLabel("Add rule…")
                    .accessibilityIdentifier("transforms.rule.add")
                    .sheet(isPresented: $addingRule) { TransformRulePrompt(config: $config) }
            }
        }
    }

    /// A paused rule still names its transform.
    private func title(of id: TransformID) -> String {
        config.transform(withID: id)?.displayTitle
            ?? BuiltinTransform.allCases.first { $0.id == id }?.title
            ?? config.recipes.first { $0.transformID == id }?.name ?? String(localized: "Unavailable")
    }
}
