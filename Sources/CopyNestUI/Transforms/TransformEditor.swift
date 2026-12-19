// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import CopyNestCore

struct TransformEditor: View {
    @Binding private var config: TransformConfig
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TransformDraft
    @State private var runID: UUID?
    @State private var errorText: String?
    @State private var changed = false
    private let editing: Bool

    init(config: Binding<TransformConfig>, initial: TransformDraft) {
        _config = config
        _draft = State(initialValue: initial)
        editing = config.wrappedValue.recipes.contains { $0.id == initial.id }
    }

    private func field(_ key: WritableKeyPath<TransformDraft, String>) -> Binding<String> {
        Binding(get: { draft[keyPath: key] }, set: {
            draft[keyPath: key] = $0
            invalidate()
        })
    }

    private func invalidate() {
        changed = true
        runID = nil
        errorText = nil
    }

    private var status: String {
        if runID != nil { return "Running…" }
        if draft.output != nil { return "Passed" }
        if errorText != nil { return "Failed" }
        return changed ? "Run again" : "Not tested"
    }

    private var saveIssue: String? {
        guard draft.output != nil else { return nil }
        var copy = config
        do {
            try copy.save(draft)
            return nil
        } catch { return (error as? TransformFailure)?.reason ?? "Check this transform." }
    }

    private func run() {
        guard runID == nil else { return }
        errorText = nil
        draft.clearResult()
        runID = UUID()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(editing ? "Edit transform" : "New transform").font(.title2.bold())
                Spacer()
                Picker("Transform method", selection: Binding(get: { draft.mode }, set: {
                    draft.mode = $0
                    invalidate()
                })) {
                    ForEach(RecipeMode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            HStack {
                TextField("Name", text: $draft.name)
                Menu("Start with") { templates }.fixedSize()
            }
            .disabled(runID != nil)
            let label = draft.mode == .code ? "Transform code" : "Text recipe"
            Text(label).font(.headline)
            RecipeTextView(text: field(\.source), label: label, onRun: run)
                .frame(minHeight: 125)
            help
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading) {
                    Text("Sample input").font(.headline)
                    RecipeTextView(text: field(\.sample), label: "Sample input", onRun: run)
                }
                .frame(maxWidth: .infinity)
                TransformTextBox(title: "Result · \(status)", text: draft.output ?? "")
            }
            .frame(height: 110)
            Text("Tests use this sample only. Nothing is pasted, saved or added to history.")
                .foregroundStyle(.secondary)
            if let message = errorText ?? saveIssue { Text(message).foregroundStyle(.red) }
            HStack {
                Toggle("Enable in menu", isOn: $draft.enabled).disabled(runID != nil)
                Spacer()
                Button("Cancel") { runID = nil; dismiss() }.keyboardShortcut(.cancelAction)
                Button("Run test", action: run).keyboardShortcut(.return, modifiers: .command)
                    .disabled(runID != nil)
                Button(editing ? "Save changes" : "Save transform") {
                    do { try config.save(draft); dismiss() }
                    catch { errorText = "Check the name and run the test again." }
                }
                .buttonStyle(.borderedProminent)
                .disabled(draft.output == nil || saveIssue != nil || runID != nil)
            }
        }
        .padding(20).frame(minWidth: 565, idealWidth: 620, minHeight: 515, idealHeight: 560)
        .onDisappear {
            runID = nil
            draft.sample = ""
            draft.clearResult()
        }
        .task(id: runID) {
            guard let token = runID else { return }
            do {
                let tested = try await TransformEngine().test(draft)
                guard !Task.isCancelled, token == runID else { return }
                draft = tested
            } catch {
                guard !Task.isCancelled, token == runID else { return }
                errorText = (error as? TransformFailure)?.errorDescription ?? "The test could not finish."
            }
            runID = nil
        }
    }

    private var help: some View {
        DisclosureGroup("Allowed operations and limits") {
            VStack(alignment: .leading) {
                if draft.mode == .steps {
                    Text("One operation per line. Use trim, uppercase, lowercase, replace, replaceAll or color with quoted arguments. Up to 16 steps.")
                } else {
                    Text("Use local variables, lists, if/elif/else, bounded for loops, range, len, str, color, match and sub. Use literals, anchors, character classes, dot, * + ? in patterns.")
                    Text("100 lines · 8 nested blocks · 160-byte patterns · 1,000 loop iterations · 10,000 execution steps")
                }
                Text("Text only · 4 KiB source · 64 KiB per value · 150 ms execution budget")
            }
            .font(.callout).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var templates: some View {
        if draft.mode == .steps {
            Button("Trim and uppercase") { load("trim()\nuppercase()", "  Draft title  ") }
            Button("Replace text") { load(#"replaceAll("draft", "final")"#, "release_draft_notes") }
            Button("Clean a title") { load("trim()\nreplaceAll(\"_\", \" \")", "  draft_title  ") }
            ForEach(TransformColorFormat.allCases, id: \.self) { format in
                Button("Color to \(format.rawValue)") { load("color(\"\(format.rawValue)\")", "#0A84FF") }
            }
        } else {
            Button("Numbered list to bullets") {
                load(#"""
                def transform(text):
                    out = []
                    for line in text.splitlines():
                        item = line.strip()
                        if match(r"^[0-9]+[.]", item):
                            out.append("- " + sub(r"^[0-9]+[.] *", "", item))
                    return "\n".join(out)
                """#, "1. Read the brief\n2. Choose a palette")
            }
            Button("Clean a list") {
                load(#"""
                def transform(text):
                    out = []
                    for name in text.split(","):
                        item = name.strip()
                        if item != "":
                            out.append(item.upper())
                    return " · ".join(out)
                """#, " coast, harbor, , lake ")
            }
            Button("Group by prefix") {
                load(#"""
                def transform(text):
                    out = []
                    for line in text.splitlines():
                        if line.startswith("TODO "):
                            out.append("[ ] " + line.replace("TODO ", ""))
                        elif line.startswith("DONE "):
                            out.append("[x] " + line.replace("DONE ", ""))
                        else:
                            out.append(line)
                    return "\n".join(out)
                """#, "TODO Review notes\nDONE Send artwork")
            }
            Button("Collapse spaces") {
                load(#"""
                def transform(text):
                    return sub(r"\s+", " ", text.strip())
                """#, "  Draft   title   for review  ")
            }
        }
    }

    private func load(_ source: String, _ sample: String) {
        draft.source = source
        draft.sample = sample
        invalidate()
    }
}

/// A plain-text editor prevents quote substitution and keeps undo local to this draft.
private struct RecipeTextView: NSViewRepresentable {
    @Binding var text: String
    let label: String
    let onRun: () -> Void

    final class Editor: NSTextView {
        let localUndo = UndoManager()
        override var undoManager: UndoManager? { localUndo }
        var onRun: (() -> Void)?

        override func keyDown(with event: NSEvent) {
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if (event.keyCode == 36 || event.keyCode == 76) && (modifiers == .control || modifiers == .command) {
                onRun?()
            } else { super.keyDown(with: event) }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var binding: Binding<String>
        init(_ text: Binding<String>) { binding = text }

        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? Editor { binding.wrappedValue = editor.string }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let editor = Editor(frame: .zero)
        editor.isRichText = false
        editor.importsGraphics = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isAutomaticTextCompletionEnabled = false
        editor.allowsUndo = true
        editor.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        editor.textContainerInset = NSSize(width: 6, height: 6)
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.delegate = context.coordinator
        scroll.documentView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? Editor else { return }
        context.coordinator.binding = $text
        editor.onRun = onRun
        editor.setAccessibilityLabel(label)
        if !editor.string.utf8.elementsEqual(text.utf8) {
            editor.localUndo.removeAllActions()
            editor.string = text
        }
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        guard let editor = scroll.documentView as? Editor else { return }
        editor.delegate = nil
        editor.onRun = nil
        editor.localUndo.removeAllActions()
        editor.string = ""
    }
}
