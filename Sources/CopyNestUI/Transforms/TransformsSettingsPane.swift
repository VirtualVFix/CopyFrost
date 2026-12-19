// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import CopyNestCore

public struct TransformsSettingsPane: View {
    @Binding private var config: TransformConfig
    private let onReviewTerminal: (() -> Void)?
    @State private var draft: TransformDraft?
    @State private var deleting: TransformRecipe?
    @State private var bundleID = ""
    @State private var showingSample = false

    public init(config: Binding<TransformConfig>, onReviewTerminal: (() -> Void)? = nil) {
        _config = config
        self.onReviewTerminal = onReviewTerminal
    }

    private func enabled(_ id: TransformID) -> Binding<Bool> {
        Binding(get: { config.transform(withID: id) != nil },
                set: { config.setEnabled($0, for: id) })
    }

    public var body: some View {
        Form {
            custom
            terminal
            Section("Color format") {
                ColorFormatPicker(format: $config.options.colorFormat)
                LabeledContent("#0A84FF", value: (try? config.options.colorFormat.convert("#0A84FF")) ?? "")
                Button("New color transform…") {
                    let format = config.options.colorFormat.rawValue
                    var preset = TransformDraft()
                    preset.name = "Color to \(format)"
                    preset.source = "color(\"\(format)\")"
                    preset.sample = "#0A84FF"
                    draft = preset
                }
                Text("CMYK is an estimate without a printer profile.").foregroundStyle(.secondary)
            }
            Section("Formatting") {
                Picker("JSON indentation", selection: $config.options.jsonIndent) {
                    ForEach(JSONIndent.allCases, id: \.self) { value in Text(value.rawValue).tag(value) }
                }
                Toggle("Collapse spaces and tabs", isOn: $config.options.collapseWhitespace)
            }
            rules
            Section("In the Transform menu") {
                ForEach(BuiltinTransform.allCases, id: \.id) { builtin in
                    Toggle(builtin.title, isOn: enabled(builtin.id))
                }
            }
            Button("Restore defaults") { config.restoreDefaults() }
        }
        .formStyle(.grouped)
        .sheet(item: $draft) { item in
            TransformEditor(config: $config, initial: item)
        }
        .alert("Delete transform?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { recipe in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { config.removeRecipe(id: recipe.transformID) }
        } message: { _ in
            Text("This also removes its source rules.")
        }
    }

    private var custom: some View {
        Section("Custom transforms") {
            ForEach(config.recipes) { recipe in
                HStack {
                    Toggle(recipe.name, isOn: enabled(recipe.transformID))
                    Spacer()
                    Button("Edit & test") { draft = TransformDraft(editing: recipe) }
                    Button { deleting = recipe } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Delete transform")
                }
            }
            Button("New transform…") { draft = TransformDraft() }
            if !config.userScripts.isEmpty {
                Text("Legacy JavaScript is inactive. Create and test a text recipe to replace it.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var terminal: some View {
        Section("Terminal copies") {
            Toggle("Restore layout on copy", isOn: $config.restoreTerminalOnCopy)
                .disabled(config.disabledBuiltins.contains(BuiltinTransform.terminalLayout.id))
            Text("For new plain text from Terminal. Skip secrets, code and commands.")
                .foregroundStyle(.secondary)
            TerminalWidthPicker(width: $config.options.terminalWidth)
            HStack {
                Button("Simulate Terminal copy") { showingSample.toggle() }
                if let onReviewTerminal {
                    Button("Review & replace…", action: onReviewTerminal)
                        .disabled(config.disabledBuiltins.contains(BuiltinTransform.terminalLayout.id))
                }
            }
            if showingSample {
                let sample = "To do: 1. Review the list. 2. Open https://example.invalid/reference for more information."
                Text(verbatim: config.restoredTerminalText(sample, sourceBundleID: "com.apple.Terminal") ?? sample)
                    .font(.system(.body, design: .monospaced))
            }
        }
    }

    private var rules: some View {
        Section("Rules by source app") {
            ForEach(config.rulesByBundleID.keys.sorted(), id: \.self) { key in
                HStack {
                    Text(verbatim: key).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    let choice = config.rulesByBundleID[key].flatMap { config.transform(withID: $0) }
                    Menu(choice?.displayTitle ?? "Paused") { choices(for: key) }
                    Button { config.rulesByBundleID[key] = nil } label: { Image(systemName: "minus.circle") }
                        .accessibilityLabel("Remove rule")
                }
            }
            HStack {
                TextField("Source app bundle identifier", text: $bundleID)
                    .autocorrectionDisabled()
                Menu("Add rule…") { choices(for: bundleID) }
                    .disabled(!canAddRule)
            }
            Text("Rules preview results on paste. Manual choices take priority. Disabled transforms pause their rules.")
                .foregroundStyle(.secondary)
        }
    }

    private var canAddRule: Bool {
        !bundleID.isEmpty && bundleID.utf8.count <= 255 && !config.availableTransforms().isEmpty &&
            config.rulesByBundleID[bundleID] == nil &&
            bundleID.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }
    }

    private func choices(for key: String) -> some View {
        ForEach(config.availableTransforms(), id: \.id) { transform in
            Button(transform.displayTitle) {
                config.rulesByBundleID[key] = transform.id
                if key == bundleID { bundleID = "" }
            }
        }
    }
}
