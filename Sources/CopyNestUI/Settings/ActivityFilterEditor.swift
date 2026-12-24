// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore
import Foundation
import SwiftUI

public struct ActivityFilterEditor: View {
    @State private var draft: ActivityFilterDraft
    @State private var showLimits = false
    private let editing: Bool
    private let otherNames: [String]
    private let onSave: (ActivityFilterRule) -> Void
    private let onCancel: () -> Void

    public init(rule: ActivityFilterRule? = nil, existingNames: [String],
                onSave: @escaping (ActivityFilterRule) -> Void, onCancel: @escaping () -> Void) {
        _draft = State(initialValue: ActivityFilterDraft(rule: rule))
        editing = rule != nil
        otherNames = existingNames.filter { $0 != rule?.name }
        self.onSave = onSave
        self.onCancel = onCancel
    }

    /// Verbatim, because Markdown would take the backslashes away.
    static var patternHint: Text {
        Text(verbatim: #"Patterns match the whole field. * matches any number of characters and ? matches one. "#
            + #"Use \* or \? for a literal sign."#)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            #if COPYFROST_NEW_FILTER
            Text(editing ? "Edit filter" : "New filter").font(.headline)
            #else
            Text("Edit filter").font(.headline)
            #endif
            HStack(spacing: 10) {
                TextField("Name", text: $draft.rule.name)
                    .accessibilityIdentifier("filter.editor.name")
                Menu("Example") {
                    ForEach(ActivityFilterDraft.Example.allCases, id: \.self) { example in
                        Button(example.rawValue) { draft.apply(example) }
                    }
                }
                .fixedSize()
                .accessibilityIdentifier("filter.editor.example")
                #if DEBUG && COPYFROST_CODE_TOOLS
                ModeSegments(title: "Filter method", first: "Rules", second: "Code", firstWidth: 52,
                             secondSelected: $draft.code)
                    .accessibilityIdentifier("filter.editor.method")
                Text("Debug").font(.caption.bold()).foregroundStyle(.secondary)
                    .padding(.horizontal, 7).padding(.vertical, 3).background(.quaternary, in: Capsule())
                    .accessibilityIdentifier("filter.editor.debug")
                #endif
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    #if DEBUG && COPYFROST_CODE_TOOLS
                    if draft.code {
                        TextEditor(text: $draft.source)
                            .font(.system(.body, design: .monospaced))
                            .autocorrectionDisabled()
                            .frame(height: 116)
                            .accessibilityLabel("Example code")
                            .accessibilityIdentifier("filter.editor.code")
                        predicateHelp
                    } else { conditions }
                    #else
                    conditions
                    #endif
                    sample
                    DisclosureGroup("Limits & errors", isExpanded: $showLimits) {
                        #if DEBUG && COPYFROST_CODE_TOOLS
                        if draft.code {
                            Text("Use one expression or the two-line example format. The limit is 16 comparisons, 4 KiB and 100 lines of source, and 64 KiB of sample text. Use nonempty double-quoted strings. Each comparison accepts one strip() and one lower().")
                                .fixedSize(horizontal: false, vertical: true)
                        } else { ruleLimits }
                        #else
                        ruleLimits
                        #endif
                    }
                    .accessibilityIdentifier("filter.editor.limits")
                }
                .padding(3)
            }
            if !testingCode && !draft.rule.name.isEmpty && !draft.rule.hasValidName(excluding: otherNames) {
                Text("Choose a unique name of up to 44 characters.").foregroundStyle(.red)
                    .accessibilityIdentifier("filter.editor.nameError")
            }
            footer
        }
        .font(.system(size: 12.5))
        .padding(18)
        .frame(width: 580, height: 510)
        .onKeyPress(.return, phases: .down) { press in
            guard press.modifiers.contains(.control) else { return .ignored }
            draft.run()
            return .handled
        }
    }

    private var testingCode: Bool {
        #if DEBUG && COPYFROST_CODE_TOOLS
        draft.code
        #else
        false
        #endif
    }

    private var ruleLimits: some View {
        Text("Use up to 16 conditions and 4 KiB per value. Sample text is limited to 64 KiB. Protected and personal records stay out of custom filters.")
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    private var predicateHelp: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Test the sample text only. Code and samples are never saved. Switch to Rules to save a filter.")
            Text(verbatim: #""word" in text · text.startswith("abc") · text.endswith("xyz")"#)
                .font(.system(.caption, design: .monospaced))
            Text(verbatim: #"text.strip().lower().startswith("abc") · text.matches("note?*")"#)
                .font(.system(.caption, design: .monospaced))
            Text("Only matches() ignores case. It finds substrings or matches * and ? patterns against the whole text. Use ‘not’ before a comparison. ‘and’ takes precedence over ‘or’.")
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("filter.editor.syntax")
    }
    #endif

    private var conditions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Match", selection: $draft.rule.logic) {
                    Text("All conditions").tag(ActivityFilterRule.Logic.all)
                    Text("Any condition").tag(ActivityFilterRule.Logic.any)
                }
                .fixedSize()
                .accessibilityIdentifier("filter.editor.logic")
                Spacer()
                Button("Add condition", systemImage: "plus") {
                    draft.rule.conditions.append(.init(.text, ""))
                }
                .disabled(draft.rule.conditions.count >= 16)
                .accessibilityIdentifier("filter.editor.add")
            }
            ForEach(draft.rule.conditions.indices, id: \.self) { index in
                ActivityFilterConditionRow(index: index, condition: Binding(
                    get: {
                        let rows = draft.rule.conditions
                        return rows.indices.contains(index) ? rows[index] : .init(.text, "")
                    },
                    set: { if draft.rule.conditions.indices.contains(index) { draft.rule.conditions[index] = $0 } }
                )) {
                    if draft.rule.conditions.indices.contains(index) { draft.rule.conditions.remove(at: index) }
                }
            }
            Self.patternHint
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var sample: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Text("Test sample").fontWeight(.semibold)
                #if DEBUG && COPYFROST_CODE_TOOLS
                if !draft.code { sampleFields }
                #else
                sampleFields
                #endif
                TextEditor(text: $draft.sample.text)
                    .autocorrectionDisabled()
                    .frame(height: 62)
                    .accessibilityLabel("Sample text")
                    .accessibilityIdentifier("filter.editor.sample")
                Group {
                    if let error = draft.error {
                        Text(error).foregroundStyle(.red)
                    } else if let result = draft.result {
                        Text(result ? "Match" : "No match").fontWeight(.medium)
                    } else if testingCode {
                        Text("Run a test to check this sample.").foregroundStyle(.secondary)
                    } else {
                        Text("Run a test on this sample before saving.").foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("filter.editor.result")
            }
            .padding(5)
        }
    }

    private var sampleFields: some View {
        VStack(spacing: 7) {
            HStack {
                Picker("Sample type", selection: $draft.sample.typeID) {
                    ForEach(ActivityFilterRule.types) { type in Text(type.name).tag(type.id) }
                }
                .labelsHidden().frame(width: 130)
                .accessibilityIdentifier("filter.editor.sample.type")
                TextField("Source app", text: $draft.sample.app)
                    .accessibilityIdentifier("filter.editor.sample.app")
                Toggle("Pinned", isOn: $draft.sample.pinned).toggleStyle(.checkbox)
                    .accessibilityIdentifier("filter.editor.sample.pinned")
                Toggle("Proxy", isOn: $draft.sample.proxy).toggleStyle(.checkbox)
                    .accessibilityIdentifier("filter.editor.sample.proxy")
            }
            HStack {
                TextField("File name", text: $draft.sample.fileName)
                    .onChange(of: draft.sample.fileName) { _, name in
                        draft.sample.fileExtension = (name as NSString).pathExtension
                    }
                    .accessibilityIdentifier("filter.editor.sample.fileName")
                TextField("Extension", text: $draft.sample.fileExtension).frame(width: 120)
                    .accessibilityIdentifier("filter.editor.sample.extension")
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Cancel", action: onCancel)
                .buttonStyle(ReviewButtonStyle()).keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("filter.editor.cancel")
            Spacer()
            Button("Run test") { draft.run() }
                .buttonStyle(ReviewButtonStyle(primary: draft.result == nil))
                .keyboardShortcut(.return, modifiers: .command)
                .help("Run test (⌘↩ or Ctrl+Enter)")
                .accessibilityIdentifier("filter.editor.run")
            Button(editing ? "Save changes" : "Save & pin") {
                if let rule = draft.validatedRule(excluding: otherNames) { onSave(rule) }
            }
            .buttonStyle(ReviewButtonStyle(primary: true))
            .disabled(draft.validatedRule(excluding: otherNames) == nil)
            .accessibilityIdentifier("filter.editor.save")
        }
    }
}

private struct ActivityFilterConditionRow: View {
    let index: Int
    @Binding var condition: ActivityFilterRule.Condition
    let remove: () -> Void

    private func title(_ field: ActivityFilterRule.Field) -> String {
        switch field {
        case .text: "Text contains"
        case .startsWith: "Text starts with"
        case .endsWith: "Text ends with"
        case .app: "App name contains"
        case .fileName: "File name contains"
        case .fileExtension: "Extension contains"
        case .type: "Type is"
        case .pinned: "Is pinned"
        case .proxy: "Is a proxy"
        }
    }

    private var field: Binding<ActivityFilterRule.Field> {
        Binding(get: { condition.field }, set: { field in
            guard condition.field != field else { return }
            switch field {
            case .pinned, .proxy: condition = .init(field, "yes")
            case .type: condition = .init(field, "text")
            default: condition = .init(field, "")
            }
        })
    }

    var body: some View {
        HStack {
            Picker("Condition", selection: field) {
                ForEach(ActivityFilterRule.Field.allCases, id: \.self) { field in Text(title(field)).tag(field) }
            }
            .labelsHidden().frame(width: 175)
            .accessibilityIdentifier("filter.editor.field.\(index)")
            Group {
                switch condition.field {
                case .type:
                    Picker("Record type", selection: $condition.value) {
                        ForEach(ActivityFilterRule.types) { type in Text(type.name).tag(type.id) }
                    }.labelsHidden()
                case .pinned, .proxy:
                    Picker(title(condition.field), selection: $condition.value) {
                        Text("Yes").tag("yes")
                        Text("No").tag("no")
                    }.labelsHidden()
                default:
                    TextField("Value or pattern", text: $condition.value)
                }
            }
            .accessibilityIdentifier("filter.editor.value.\(index)")
            Button(action: remove) { Image(systemName: "minus.circle") }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove condition")
                .accessibilityIdentifier("filter.editor.remove.\(index)")
        }
    }
}
