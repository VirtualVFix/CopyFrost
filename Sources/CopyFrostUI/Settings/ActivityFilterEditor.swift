// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CopyFrostCore
import SwiftUI

public struct ActivityFilterEditor: View {
    @State private var draft: ActivityFilterDraft
    @State private var showLimits = false
    @State private var results = 0
    @Environment(\.paperNestPalette) private var palette
    #if DEBUG && COPYFROST_CODE_TOOLS
    @State private var sourceUndo = UndoManager()
    #endif
    private let editing: Bool
    private let otherNames: [String]
    private let filterSet: String
    private let onSave: (ActivityFilterRule) -> Void
    private let onCancel: () -> Void
    private let onRemove: (() -> Void)?

    /// `filterSet` names the set that a new filter joins.
    public init(rule: ActivityFilterRule? = nil, existingNames: [String], filterSet: String = String(localized: "Custom"),
                onSave: @escaping (ActivityFilterRule) -> Void, onCancel: @escaping () -> Void,
                onRemove: (() -> Void)? = nil) {
        let others = existingNames.filter { $0 != rule?.name }
        _draft = State(initialValue: ActivityFilterDraft(rule: rule, existingNames: others))
        editing = rule != nil
        otherNames = others
        self.filterSet = filterSet
        self.onSave = onSave
        self.onCancel = onCancel
        self.onRemove = onRemove
    }

    /// Verbatim, because Markdown would take the backslashes away.
    static var patternHint: Text {
        Text(verbatim: String(
            localized: #"* matches any number of characters. ? matches one. Use \* or \? for a literal symbol. Example: *review*."#))
    }

    static let tint = Color(red: 0x32 / 255, green: 0x73 / 255, blue: 0xd9 / 255)

    public var body: some View {
        let nameIssue = !testingCode && !draft.rule.name.isEmpty && !draft.rule.hasValidName(excluding: otherNames)
        EditorSheet(name: "filter.editor", title: title, symbol: "slider.horizontal.3", tint: Self.tint,
                    end: results, onClose: onCancel, onRun: { draft.run() }) {
            #if DEBUG && COPYFROST_CODE_TOOLS
            if !editing || draft.code {
                DebugPreviewBadge()
                    .accessibilityLabel("Code is available in Debug builds only")
                    .accessibilityIdentifier("filter.editor.debug")
            }
            ModeSegments(title: "Filter method", first: "Rules", second: "Code", secondSelected: $draft.code)
                .accessibilityIdentifier("filter.editor.method")
            #elseif DEBUG
            if !editing { DebugPreviewBadge() }
            #endif
        } content: {
            EditorNameRow(name: "filter.editor", placeholder: "Name your filter", text: $draft.rule.name,
                          example: draft.example?.title ?? String(localized: "Custom"),
                          issue: nameIssue ? String(localized: "Choose a unique name of up to 44 characters.") : nil,
                          issueID: "filter.editor.nameError", examplesID: "filter.editor.example") {
                ForEach(ActivityFilterDraft.Example.allCases, id: \.self) { example in
                    Button(example.title) { draft.apply(example, editing: editing) }
                }
            }
            EditorSourceHeading(name: "filter.editor", title: testingCode ? String(localized: "Code") : String(localized: "Conditions"), limits: $showLimits)
            #if DEBUG && COPYFROST_CODE_TOOLS
            if draft.code { code } else { conditions }
            #else
            conditions
            #endif
            EditorTest(name: "filter.editor", sample: $draft.sample.text, onAnother: { draft.tryAnother() },
                       onRun: { draft.run() }) {
                if !testingCode { sampleFields }
            } result: { result }
            .padding(.top, 12)
            if showLimits { limits }
        } footer: { footer }
        .onChange(of: showLimits) { if showLimits { results += 1 } }
        .onChange(of: draft.result) { if draft.result != nil { results += 1 } }
        .onChange(of: draft.error) { if draft.error != nil { results += 1 } }
    }

    private var title: String {
        #if COPYFROST_NEW_FILTER
        if !editing { return "New filter" }
        #endif
        return String(localized: "Edit filter")
    }

    private var testingCode: Bool {
        #if DEBUG && COPYFROST_CODE_TOOLS
        draft.code
        #else
        false
        #endif
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    @ViewBuilder private var code: some View {
        EditorSourceBox(text: $draft.source, label: "Example code", id: "filter.editor.code",
                        undo: sourceUndo, onRun: { draft.run() })
            .padding(.top, 8)
        EditorCodeTools(name: "filter.editor", note: "Text → True or False · Sample only") { draft.showCodeExample($0) }
    }
    #endif

    @ViewBuilder private var conditions: some View {
        HStack(spacing: 8) {
            Text(verbatim: String(localized: "filter.match", defaultValue: "Match",
                                  comment: "Verb in the sentence: Match all/any conditions"))
            MenuField(String(localized: "Match conditions"), selection: $draft.rule.logic, choices: [
                (.all, String(localized: "all", comment: "In the sentence: Match all conditions")),
                (.any, String(localized: "any", comment: "In the sentence: Match any conditions"))
            ], height: 24)
                .frame(minWidth: 62).fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("filter.editor.logic")
            Text("conditions", comment: "Last word of the sentence: Match all/any conditions")
            Spacer(minLength: 0)
            EditorLink(title: String(localized: "Condition"), symbol: "plus", size: 12, id: "filter.editor.add") {
                draft.rule.conditions.append(.init(.type, "text"))
            }
            .accessibilityLabel("Add condition")
            .disabled(draft.rule.conditions.count >= 16)
        }
        .font(.system(size: 12.5))
        .frame(height: 27).padding(.top, 10).padding(.bottom, 8)
        EditorRows(count: draft.rule.conditions.count) {
            ForEach(draft.rule.conditions.indices, id: \.self) { index in
                ActivityFilterConditionRow(index: index, count: draft.rule.conditions.count, condition: Binding(
                    get: {
                        let rows = draft.rule.conditions
                        return rows.indices.contains(index) ? rows[index] : .init(.text, "")
                    },
                    set: { if draft.rule.conditions.indices.contains(index) { draft.rule.conditions[index] = $0 } }
                )) {
                    if draft.rule.conditions.indices.contains(index) { draft.rule.conditions.remove(at: index) }
                }
            }
        }
        Self.patternHint.font(.system(size: 11.5)).foregroundStyle(palette.dim).lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 14)
    }

    private var sampleFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                MenuField(String(localized: "Sample type"), selection: $draft.sample.typeID,
                          choices: ActivityFilterRule.types.map { ($0.id, $0.name) }, height: 25, fill: \.plate)
                    .frame(width: 79)
                    .accessibilityIdentifier("filter.editor.sample.type")
                TextField("App", text: $draft.sample.app).editorField(height: 25).frame(width: 113)
                    .accessibilityLabel("Source app")
                    .accessibilityIdentifier("filter.editor.sample.app")
                TextField("Extension", text: $draft.sample.fileExtension).editorField(height: 25).frame(width: 113)
                    .accessibilityLabel("Extension")
                    .accessibilityIdentifier("filter.editor.sample.extension")
                Toggle("Pinned", isOn: $draft.sample.pinned).toggleStyle(.checkbox).fixedSize()
                    .accessibilityIdentifier("filter.editor.sample.pinned")
                Toggle("Proxy", isOn: $draft.sample.proxy).toggleStyle(.checkbox).fixedSize()
                    .accessibilityIdentifier("filter.editor.sample.proxy")
            }
            .font(.system(size: 11.5))
            if draft.usesFileName {
                TextField("File name", text: $draft.sample.fileName).editorField(height: 25)
                    .onChange(of: draft.sample.fileName) { _, name in
                        let suffix = (name as NSString).pathExtension
                        if !suffix.isEmpty { draft.sample.fileExtension = suffix }
                    }
                    .accessibilityLabel("Sample file name")
                    .accessibilityIdentifier("filter.editor.sample.fileName")
            }
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder private var result: some View {
        if let error = draft.error {
            EditorOutcome(kind: .failure, text: error, id: "filter.editor.result")
        } else if let match = draft.result {
            EditorOutcome(kind: match ? .pass : .neutral, word: match ? String(localized: "Match") : String(localized: "No match"),
                          text: match ? String(localized: "This sample would appear.") : String(localized: "This sample would stay in All."),
                          id: "filter.editor.result")
        } else {
            EditorHint(text: testingCode ? String(localized: "Test the code to see a match or a non-match.")
                                         : String(localized: "Test the conditions to see a match or a non-match."),
                       id: "filter.editor.result")
        }
    }

    private var limits: some View {
        EditorLimits {
            #if DEBUG && COPYFROST_CODE_TOOLS
            if draft.code { codeLimits } else { ruleLimits }
            #else
            ruleLimits
            #endif
        }
    }

    private var ruleLimits: some View {
        Text("16 conditions, 4 KiB for each value and 64 KiB of sample text. Protected and personal records stay out of custom filters.")
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    @ViewBuilder private var codeLimits: some View {
        Text("16 comparisons, 4 KiB and 100 lines of code and 64 KiB of sample text. Code tests the sample text only and is never saved. Switch to Rules to save a filter.")
        Group {
            Text(verbatim: #""word" in text · text.startswith("abc") · text.endswith("xyz")"#)
            Text(verbatim: #"text.strip().lower().startswith("abc") · text.matches("note?*")"#)
        }
        .font(.system(size: 11, design: .monospaced))
        Text("Join comparisons with ‘and’ or ‘or’, and use ‘not’ before one. Only matches() ignores case and takes * and ? patterns.")
            .accessibilityIdentifier("filter.editor.syntax")
    }
    #endif

    @ViewBuilder private var footer: some View {
        if testingCode {
            Text("Code can’t be saved. Use Rules.").font(.system(size: 11.5)).foregroundStyle(palette.dim)
                .accessibilityIdentifier("filter.editor.unsaved")
        } else {
            Text(verbatim: filterSet).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.dim)
                .lineLimit(1).padding(.horizontal, 6).frame(height: 17)
                .background(palette.subtle, in: RoundedRectangle(cornerRadius: 5))
                .accessibilityLabel(String(localized: "Filter set \(filterSet)"))
                .accessibilityIdentifier("filter.editor.set")
        }
        if let onRemove {
            Button("Remove filter…", role: .destructive, action: onRemove)
                .buttonStyle(.plain).font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.danger)
                .accessibilityIdentifier("filter.editor.remove")
        }
        Spacer(minLength: 0)
        Button("Cancel", action: onCancel)
            .buttonStyle(ReviewButtonStyle(minWidth: 76)).keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("filter.editor.cancel")
        Button(editing ? String(localized: "Save changes") : String(localized: "Save & pin")) {
            if let rule = draft.validatedRule(excluding: otherNames) { onSave(rule) }
        }
        .buttonStyle(ReviewButtonStyle(primary: true))
        .disabled(draft.validatedRule(excluding: otherNames) == nil)
        .accessibilityIdentifier("filter.editor.save")
    }
}

private struct ActivityFilterConditionRow: View {
    let index: Int
    let count: Int
    @Binding var condition: ActivityFilterRule.Condition
    let remove: () -> Void

    private static let fields: [(value: ActivityFilterRule.Field, name: String)] = [
        (.text, String(localized: "Text")), (.startsWith, String(localized: "Text starts with")),
        (.endsWith, String(localized: "Text ends with")), (.fileName, String(localized: "File name")),
        (.type, String(localized: "Type is")), (.fileExtension, String(localized: "Extension")),
        (.app, String(localized: "Source app")), (.proxy, String(localized: "Is a proxy")), (.pinned, String(localized: "Is pinned"))
    ]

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
        EditorRow(index: index) {
            MenuField(String(localized: "Condition \((index + 1).formatted())"), selection: field, choices: Self.fields, fill: \.plate)
                .frame(width: 150)
                .accessibilityIdentifier("filter.editor.field.\(index)")
            Group {
                switch condition.field {
                case .type:
                    MenuField(String(localized: "Record type"), selection: $condition.value,
                              choices: ActivityFilterRule.types.map { ($0.id, $0.name) }, fill: \.plate)
                        .frame(width: 90)
                case .pinned, .proxy:
                    MenuField(String(localized: "Condition value"), selection: $condition.value,
                              choices: [("yes", String(localized: "Yes")), ("no", String(localized: "No"))], fill: \.plate)
                        .frame(width: 90)
                default:
                    TextField("Value", text: $condition.value).editorField(height: 27).frame(width: 251.5)
                        .accessibilityLabel("Value \((index + 1).formatted())")
                }
            }
            .accessibilityIdentifier("filter.editor.value.\(index)")
            Spacer(minLength: 0)
            EditorRowButton(symbol: "xmark", title: String(localized: "Remove condition"), id: "filter.editor.remove.\(index)",
                            action: remove)
                .disabled(count == 1)
        }
    }
}
