// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import CopyNestCore

public struct TransformsSettingsPane: View {
    @Binding private var config: TransformConfig
    private let onReviewTerminal: (() -> Void)?
    private let onOpenHistory: (() -> Void)?
    private let onPinNewTransform: ((TransformID) -> Void)?
    @State private var draft: TransformDraft?
    @State private var deleting: TransformRecipe?
    @State private var bundleID = ""
    @State private var showingSample = false
    @State private var example = BuiltinTransform.jsonPretty

    public init(config: Binding<TransformConfig>, onReviewTerminal: (() -> Void)? = nil,
                onOpenHistory: (() -> Void)? = nil, onPinNewTransform: ((TransformID) -> Void)? = nil) {
        _config = config
        self.onReviewTerminal = onReviewTerminal
        self.onOpenHistory = onOpenHistory
        self.onPinNewTransform = onPinNewTransform
    }

    private func enabled(_ id: TransformID) -> Binding<Bool> {
        Binding(get: { config.transform(withID: id) != nil },
                set: { config.setEnabled($0, for: id) })
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                custom
                terminal
                color
                examples
                rules
                group("In the Transform menu", note: "Turn off a transform to hide it and pause its rules.") {
                    builtinRows(BuiltinTransform.basic)
                    Divider()
                    DisclosureGroup("More built-in transforms") {
                        builtinRows(BuiltinTransform.allCases.filter { !BuiltinTransform.basic.contains($0) })
                    }
                    .padding(12)
                    .accessibilityIdentifier("transforms.more")
                }
                HStack {
                    Button("Restore defaults") { config.restoreDefaults() }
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
            .font(.system(size: 12.5))
            .toggleStyle(.switch)
            .padding(.horizontal, 19).padding(.top, 17).padding(.bottom, 24)
        }
        .transformSurface(.plate)
        .sheet(item: $draft) { item in
            TransformEditor(config: $config, initial: item, onPinNewTransform: onPinNewTransform)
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

    private func builtinRows(_ values: [BuiltinTransform]) -> some View {
        ForEach(values, id: \.id) { builtin in
            if builtin != values.first { Divider() }
            TransformRow(title: builtin.title, icon: TransformIcon(builtin)) {
                Toggle(builtin.title, isOn: enabled(builtin.id))
                    .labelsHidden()
                    .accessibilityLabel(builtin.title)
                    .accessibilityIdentifier("transforms.enabled.\(builtin.id.rawValue)")
            }
        }
    }

    private func group(_ title: String, note: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 12, weight: .semibold)).frame(minHeight: 16)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { rows() }
                .frame(maxWidth: .infinity)
                .transformSurface(.group, radius: 9)
            Text(note).font(.system(size: 11.5)).foregroundStyle(.secondary)
                .lineSpacing(3).padding(.horizontal, 3).fixedSize(horizontal: false, vertical: true)
        }
        .modifier(SettingsSearchDestination(heading: title))
    }

    private var custom: some View {
        group("My transforms", note: "Enter sample text and run a test before saving. The editor shows limits, results and any errors in place.") {
            ForEach(config.recipes) { recipe in
                TransformRow(title: recipe.name) {
                    if TransformEditorSession.allows(recipe.mode) {
                        #if DEBUG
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
                    Button { deleting = recipe } label: { Image(systemName: "trash") }
                        .buttonStyle(ReviewIconStyle())
                        .accessibilityLabel("Delete transform")
                    Toggle(recipe.name, isOn: enabled(recipe.transformID)).labelsHidden()
                }
                Divider()
            }
            TransformRow(title: TransformEditorSession.allows(.code) ? "Steps or code" : "Steps") {
                Button("+ New transform…") { draft = TransformExample.newDraft() }
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .accessibilityLabel("New transform…")
                    .accessibilityIdentifier("transforms.new")
            }
            if !config.userScripts.isEmpty {
                Divider()
                Text("Legacy JavaScript is inactive. Create and test a text recipe to replace it.")
                    .foregroundStyle(.secondary).padding(10)
            }
        }
    }

    private var terminal: some View {
        let disabled = config.disabledBuiltins.contains(BuiltinTransform.terminalLayout.id)
        return group("Terminal copies", note: disabled
            ? "Enable Restore terminal layout in the Transform menu first."
            : "Separate list items, indent wrapped text and keep URLs intact. Missing breaks are estimated. The system clipboard stays unchanged.") {
            TransformRow(title: "Restore layout on copy", note: "For new plain text from Terminal. Skip secrets, code and commands.") {
                Toggle("Restore layout on copy", isOn: $config.restoreTerminalOnCopy)
                    .labelsHidden().disabled(disabled)
                    .accessibilityIdentifier("transforms.terminal.auto")
            }
            Divider()
            TransformRow(title: "Line width") {
                TerminalWidthPicker(width: $config.options.terminalWidth)
            }
            Divider()
            TransformRow(title: "Sample output") {
                Button("Simulate Terminal copy") { showingSample.toggle() }
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .accessibilityIdentifier("transforms.terminal.simulate")
            }
            if showingSample {
                let sample = "To do: 1. Review the list. 2. Open https://example.invalid/reference for more information."
                let output = config.restoredTerminalText(sample, sourceBundleID: "com.apple.Terminal") ?? sample
                TransformPreviewText(text: output, maxHeight: 138, terminal: true)
                    .padding(.horizontal, 12).padding(.bottom, 10)
                    .accessibilityIdentifier("transforms.terminal.sample")
            }
            if let onReviewTerminal {
                Divider()
                TransformRow(title: "Existing item", note: "Compare both versions before replacing stored text.") {
                    Button("Review & replace…", action: onReviewTerminal)
                        .buttonStyle(ReviewButtonStyle(compact: true))
                        .disabled(disabled)
                        .accessibilityIdentifier("transforms.terminal.review")
                }
            }
        }
    }

    private var color: some View {
        group("Color format", note: "CMYK uses an approximate conversion without a printer profile. The color preview lets you change the format for one item.") {
            TransformRow(title: "Default output") {
                ColorFormatPicker(format: $config.options.colorFormat, title: "Default output")
            }
            Divider()
            HStack(spacing: 6) {
                TransformSwatch(source: "#0A84FF")
                Text("#0A84FF")
                Spacer()
                Text(verbatim: (try? config.options.colorFormat.convert("#0A84FF")) ?? "")
                    .font(.system(size: 12, design: .monospaced))
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            Divider()
            TransformRow(title: "Save a custom format") {
                Button("+ New color transform…") {
                    let format = config.options.colorFormat.rawValue
                    var preset = TransformDraft()
                    preset.name = "Color to \(format)"
                    preset.source = "color(\"\(format)\")"
                    preset.sample = "#0A84FF"
                    draft = preset
                }
                .buttonStyle(ReviewButtonStyle(compact: true))
                .accessibilityLabel("New color transform…")
                .accessibilityIdentifier("transforms.color.new")
            }
        }
    }

    private var examples: some View {
        let sample = Self.sample(for: example)
        return group("Built-in examples", note: "Examples use sample text. The original clip stays unchanged.") {
            TransformRow(title: "Sample") {
                Picker("Preview transform", selection: $example) {
                    ForEach(BuiltinTransform.allCases, id: \.id) { value in Text(value.title).tag(value) }
                }
                .labelsHidden().fixedSize().accessibilityIdentifier("transforms.example")
            }
            if example == .jsonPretty {
                Divider()
                TransformRow(title: "Indentation") {
                    Picker("JSON indentation", selection: $config.options.jsonIndent) {
                        ForEach(JSONIndent.allCases, id: \.self) { value in Text(value.rawValue).tag(value) }
                    }
                    .labelsHidden().fixedSize().accessibilityIdentifier("transforms.indent")
                }
            } else if example == .trimWhitespace {
                Divider()
                TransformRow(title: "Collapse repeated spaces") {
                    Toggle("Collapse spaces and tabs", isOn: $config.options.collapseWhitespace)
                        .labelsHidden().accessibilityIdentifier("transforms.collapse")
                }
            }
            Divider()
            HStack(alignment: .top, spacing: 0) {
                exampleText("Original", text: sample.replacingOccurrences(of: "\u{1B}", with: #"\u001B"#))
                Divider()
                exampleText("Result", text: (try? example.apply(sample, options: config.options)) ?? "No valid result")
            }
        }
    }

    private func exampleText(_ label: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
            Text(verbatim: text).font(.system(size: 11.7, design: .monospaced)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
    }

    static func sample(for example: BuiltinTransform) -> String {
        switch example {
        case .terminalLayout: "- Done. Reviewed the design. - Next. Verify the menu and shortcuts."
        case .trimWhitespace: "  Meet   at  noon.  "
        case .stripRichText, .base64Encode: "CopyFrost"
        case .straightQuotes: "“A fresh start”"
        case .jsonPretty: #"{"tabs":3,"view":"list"}"#
        case .jsonMinify: "{\n  \"tabs\": 3,\n  \"view\": \"list\"\n}"
        case .base64Decode: "Q29weUZyb3N0"
        case .urlDecode: "Field%20notes%20%26%20ideas"
        case .colorFormat, .cssToken: "#0A84FF"
        case .fence: "let open = true"
        case .ansi: "\u{1B}[32mBuild succeeded\u{1B}[0m"
        case .prompt: "Prompt: Summarize\n## Format\nThree points"
        case .context: "Harbor notes"
        case .extract: "Sample\n~~~swift\nlet open = true\n~~~"
        case .cleanmd: "## Review **captions**"
        case .unwrap: "Check the first\nclip today."
        case .hyphens: "sub-\ntitles"
        case .bullets: "Intro\nCredits"
        case .quote: "Review at noon"
        case .linkmd: "https://example.org"
        case .cite: "Coastlines.pdf"
        case .dedupe, .sort: "Pier\nPier\nBay"
        case .csv, .tablemd: "Name\tTime\nHarbor\t02:14"
        case .imageMd: "Evening sail.jpg"
        case .fileName: "Movies/Harbor cut.mp4"
        case .duration: "8 seconds"
        case .timecode: "00:00:02.400"
        case .srt: "1\n00:00:02,400 --> 00:00:04,500\nHello"
        case .untimed, .cueList: "00:02.400 --> 00:04.500\nWelcome."
        }
    }

    private var rules: some View {
        group("Rules by source app", note: "Rules preview results on paste. Manual choices take priority. Disabled transforms pause their rules.") {
            ForEach(config.rulesByBundleID.keys.sorted(), id: \.self) { key in
                HStack {
                    Text(verbatim: key).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    let choice = config.rulesByBundleID[key].flatMap { config.transform(withID: $0) }
                    Menu(choice?.displayTitle ?? "Paused") { choices(for: key) }
                    Button { config.rulesByBundleID[key] = nil } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(ReviewIconStyle())
                        .accessibilityLabel("Remove rule")
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                Divider()
            }
            HStack {
                TextField("Source app bundle identifier", text: $bundleID)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("transforms.sourceApp")
                Menu("Add rule…") { choices(for: bundleID) }
                    .fixedSize().disabled(!canAddRule)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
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
