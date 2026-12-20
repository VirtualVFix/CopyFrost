// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import CopyNestCore

struct TransformMethodPicker: View {
    @Binding var code: Bool

    var body: some View {
        ModeSegments(title: "Transform method", first: RecipeMode.steps.rawValue, second: RecipeMode.code.rawValue,
                     firstWidth: 52, secondSelected: $code)
            .accessibilityIdentifier("transform.editor.method")
    }
}

struct TransformEditor: View {
    @Binding private var config: TransformConfig
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TransformDraft
    @State private var runID: UUID?
    @State private var errorText: String?
    @State private var changed = false
    @State private var showGuide = false
    @State private var documentHeight: CGFloat = 0
    @State private var issueHeight: CGFloat = 0
    @State private var guidanceHeight: CGFloat = 14
    @State private var sourceUndo = UndoManager()
    @State private var alternate: (source: String, sample: String)?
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

    private var code: Bool { draft.mode == .code }

    private func cancel() {
        runID = nil
        dismiss()
    }

    /// Keep the whole document above the fixed actions whenever it fits.
    /// On smaller screens the body scrolls and the footer stays reachable.
    static func sheetHeight(code: Bool, document: CGFloat, issue: CGFloat, available: CGFloat) -> CGFloat {
        let minimum: CGFloat = code ? 580 : 490
        // Insets, title, divider, actions and three vertical gaps.
        let chrome: CGFloat = 32 + 28 + 1 + 28 + 30
        let full = ceil(document) + chrome + (issue > 0 ? ceil(issue) + 10 : 0)
        return min(max(minimum, full), max(320, available - 92))
    }

    var body: some View {
        let issue = errorText ?? saveIssue
        let height = Self.sheetHeight(code: code, document: documentHeight + guidanceHeight + 10,
                                      issue: issue == nil ? 0 : issueHeight,
                                      available: NSScreen.main?.visibleFrame.height ?? 740)
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        nameAndTemplate
                        source
                        help
                        sample.id("sample")
                    }
                    .padding(3)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { documentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: status) {
                    if draft.output != nil || errorText != nil { reader.scrollTo("sample", anchor: .bottom) }
                }
            }
            .padding(.horizontal, -3)
            Text("Tests use this sample only. Nothing is pasted, saved or added to history.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("transform.editor.guidance")
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { guidanceHeight = $0 }
            if let issue {
                Text(issue).font(.system(size: 12)).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.red.opacity(0.25)) }
                    .accessibilityIdentifier("transform.editor.error")
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { issueHeight = $0 }
            }
            footer(canSave: draft.output != nil && issue == nil && runID == nil)
        }
        .font(.system(size: 12.5, weight: .medium))
        .padding(.horizontal, 19).padding(.vertical, 16)
        .frame(width: code ? 620 : 540, height: height)
        .transformSurface(.plate)
        .onDisappear {
            runID = nil
            alternate = nil
            sourceUndo.removeAllActions()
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
                errorText = (error as? TransformFailure)?.presentationMessage ?? "The test could not finish."
            }
            runID = nil
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            TransformTile(symbol: code ? "chevron.left.forwardslash.chevron.right" : "wand.and.stars", size: 28)
            Text(editing ? "Edit transform" : "New transform")
                .font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
            Spacer()
            TransformMethodPicker(code: Binding(get: { code }, set: { switchMode($0 ? .code : .steps) }))
            Button(action: cancel) { Image(systemName: "xmark") }
                .buttonStyle(ReviewIconStyle())
                .accessibilityLabel("Close editor")
                .accessibilityIdentifier("transform.editor.close")
        }
    }

    private var nameAndTemplate: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Name")
                TextField("Rename draft to final", text: $draft.name)
                    .textFieldStyle(.plain).font(.system(size: 13))
                    .padding(.horizontal, 10).frame(height: 32)
                    .transformSurface(.field, radius: 7)
                    .accessibilityLabel("Name")
                    .accessibilityIdentifier("transform.editor.name")
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Start with")
                Menu(templateName) {
                    ForEach(templates, id: \.name) { template in
                        Button(template.name) {
                            draft.source = template.source
                            draft.sample = template.sample
                            invalidate()
                        }
                    }
                }
                .controlSize(.large).frame(height: 32)
                .accessibilityLabel("Start with")
                .accessibilityValue(templateName)
                .accessibilityIdentifier("transform.editor.templates")
            }
            .frame(width: code ? 224 : 176)
        }
        .disabled(runID != nil)
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(code ? "Code" : "Text recipe")
                if code {
                    Text("Starlark subset").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Button { sourceUndo.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(ReviewIconStyle(size: 22))
                    .accessibilityLabel("Undo").disabled(!sourceUndo.canUndo)
                Button { sourceUndo.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .buttonStyle(ReviewIconStyle(size: 22))
                    .accessibilityLabel("Redo").disabled(!sourceUndo.canRedo)
            }
            RecipeTextView(text: field(\.source), label: code ? "Transform code" : "Text recipe",
                           identifier: "transform.editor.source", onRun: run, history: sourceUndo,
                           highlightsSource: true)
                .frame(height: code ? 160 : 82)
                .transformSurface(.field, radius: 7)
                .overlay {
                    if errorText != nil {
                        RoundedRectangle(cornerRadius: 7).strokeBorder(.red.opacity(0.55)).allowsHitTesting(false)
                    }
                }
        }
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { showGuide.toggle() } label: {
                HStack(spacing: 5) {
                    Image(systemName: showGuide ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 12).accessibilityHidden(true)
                    Text(code ? "Code, regular expressions and limits" : "Allowed steps and limits")
                        .fontWeight(.medium)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
            .accessibilityValue(showGuide ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("transform.editor.limits")
            if showGuide {
                VStack(alignment: .leading, spacing: 6) {
                    if code {
                        Text("Write one def transform(text) function. Use local variables, lists, integer arithmetic, comparisons, if/elif/else and bounded for loops. Return a single string.")
                        Text("Use len, str, range, color, match and sub. Patterns support literals, anchors, character classes, dot, * + ?. Groups, alternatives and backreferences are unavailable.")
                        Text("4 KiB source · 100 lines · 8 nested blocks · 160-byte patterns · 10,000 execution steps")
                    } else {
                        Text(#"One step per line. Use trim(), uppercase(), lowercase(), replace("a", "b"), replaceAll("a", "b") or color("HEX")."#)
                        Text("Color formats include HEX, RGB, HSL, HSV and approximate CMYK. Choose Code for loops, variables and regular expressions. A failed step stops the test. The sample is never saved.")
                        Text("150 ms execution budget")
                            .accessibilityIdentifier("transform.editor.budget")
                    }
                }
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary).padding(.top, 5)
            }
            Label(code ? "Text only · 1,000 iterations · 64 KiB per value · 150 ms"
                       : "Text only · 16 steps · 4 KiB recipe · 64 KiB per text value", systemImage: "shield")
                .foregroundStyle(.secondary)
        }
        .font(.system(size: 11.5))
    }

    private var statusColor: Color {
        if errorText != nil { return .red }
        if draft.output != nil { return .green }
        return changed && runID == nil ? .orange : .secondary
    }

    private var sample: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Sample input")
                RecipeTextView(text: field(\.sample), label: "Sample input",
                               identifier: "transform.editor.sample", onRun: run)
                    .frame(height: 77).transformSurface(.field, radius: 7)
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Result")
                    Spacer()
                    Text(status).font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(statusColor)
                        .accessibilityLabel("Result · \(status)")
                        .accessibilityIdentifier("transform.editor.status")
                }
                ScrollView {
                    Group {
                        if let output = draft.output {
                            Text(verbatim: output).font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Color.accentColor).lineSpacing(3)
                        } else {
                            Text(errorText == nil ? "Run test to see the result." : "No result")
                                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                }
                .frame(height: 77).transformSurface(.field, radius: 7)
                .accessibilityIdentifier("transform.editor.output")
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func footer(canSave: Bool) -> some View {
        HStack(spacing: 9) {
            Toggle("Enable in menu", isOn: $draft.enabled)
                .toggleStyle(.checkbox).font(.system(size: 12)).disabled(runID != nil)
                .accessibilityIdentifier("transform.editor.enabled")
            Spacer(minLength: 0)
            Button("Cancel", action: cancel)
                .buttonStyle(ReviewButtonStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("transform.editor.cancel")
            Button(action: run) {
                HStack(spacing: 5) {
                    Image(systemName: "play.fill").font(.system(size: 10))
                    Text("Run test")
                    Text("⌘↩").font(.system(size: 10.5))
                }
            }
            .buttonStyle(ReviewButtonStyle(primary: !canSave))
            .keyboardShortcut(.return, modifiers: .command)
            .help("Run test (⌘↩ or Ctrl+Enter)")
            .accessibilityLabel("Run test")
            .accessibilityIdentifier("transform.editor.run")
            .disabled(runID != nil)
            Button(editing ? "Save changes" : "Save transform") {
                do { try config.save(draft); dismiss() }
                catch { errorText = "Check the name and run the test again." }
            }
            .buttonStyle(ReviewButtonStyle(primary: true))
            .disabled(!canSave)
            .accessibilityIdentifier("transform.editor.save")
        }
    }

    private func switchMode(_ mode: RecipeMode) {
        guard mode != draft.mode else { return }
        let previous = (draft.source, draft.sample)
        draft.mode = mode
        let first = mode == .code ? Self.codeTemplates[0] : Self.stepTemplates[0]
        draft.source = alternate?.source ?? first.source
        draft.sample = alternate?.sample ?? first.sample
        alternate = previous
        invalidate()
    }

    private struct Template {
        let name: String
        let source: String
        let sample: String
    }

    private var templates: [Template] { code ? Self.codeTemplates : Self.stepTemplates }

    private var templateName: String {
        templates.first { $0.source.utf8.elementsEqual(draft.source.utf8) }?.name ?? "Custom"
    }

    private static let stepTemplates = [
        Template(name: "Trim and uppercase", source: "trim()\nuppercase()", sample: "  Draft title  "),
        Template(name: "Replace text", source: #"replaceAll("draft", "final")"#, sample: "release_draft_notes"),
        Template(name: "Clean a title", source: "trim()\nreplaceAll(\"_\", \" \")", sample: "  draft_title  ")
    ] + TransformColorFormat.allCases.map { format in
        Template(name: "Color to \(format.rawValue)", source: "color(\"\(format.rawValue)\")", sample: "#0A84FF")
    }

    private static let codeTemplates = [
        Template(name: "Numbered list to bullets", source: #"""
            def transform(text):
                out = []
                for line in text.splitlines():
                    item = line.strip()
                    if match(r"^[0-9]+[.]", item):
                        out.append("- " + sub(r"^[0-9]+[.] *", "", item))
                return "\n".join(out)
            """#, sample: "1. Read the brief\n2. Choose a palette"),
        Template(name: "Clean a list", source: #"""
            def transform(text):
                out = []
                for name in text.split(","):
                    item = name.strip()
                    if item != "":
                        out.append(item.upper())
                return " · ".join(out)
            """#, sample: " coast, harbor, , lake "),
        Template(name: "Group by prefix", source: #"""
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
            """#, sample: "TODO Review notes\nDONE Send artwork"),
        Template(name: "Collapse spaces", source: #"""
            def transform(text):
                return sub(r"\s+", " ", text.strip())
            """#, sample: "  Draft   title   for review  "),
    ]
}

/// A plain-text editor prevents quote substitution and keeps undo local to this draft.
private struct RecipeTextView: NSViewRepresentable {
    @Binding var text: String
    let label: String
    let identifier: String
    let onRun: () -> Void
    var history: UndoManager? = nil
    var highlightsSource = false

    final class Editor: NSTextView {
        var localUndo = UndoManager()
        override var undoManager: UndoManager? { localUndo }
        var onRun: (() -> Void)?
        var highlightsSource = false

        func refreshColors() {
            if highlightsSource { TransformSourceHighlight.apply(to: self) }
        }

        override func unmarkText() {
            let wasMarked = hasMarkedText()
            super.unmarkText()
            if wasMarked { refreshColors() }
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if window?.firstResponder === self, modifiers == .command,
               event.charactersIgnoringModifiers?.lowercased() == "a", !hasMarkedText() {
                selectAll(nil)
                return true
            }
            return super.performKeyEquivalent(with: event)
        }

        override func keyDown(with event: NSEvent) {
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if (event.keyCode == 36 || event.keyCode == 76) && (modifiers == .control || modifiers == .command) {
                onRun?()
            } else if event.charactersIgnoringModifiers?.lowercased() == "z" && modifiers == .control {
                localUndo.undo()
            } else if event.charactersIgnoringModifiers?.lowercased() == "z" && modifiers == [.control, .shift] {
                localUndo.redo()
            } else { super.keyDown(with: event) }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var binding: Binding<String>
        init(_ text: Binding<String>) { binding = text }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? Editor else { return }
            binding.wrappedValue = editor.string
            editor.refreshColors()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let frame = NSRect(origin: .zero, size: scroll.contentSize)
        let editor = highlightsSource ? Editor(usingTextLayoutManager: false) : Editor(frame: frame)
        editor.frame = frame
        editor.highlightsSource = highlightsSource
        if let history { editor.localUndo = history }
        editor.drawsBackground = false
        editor.textColor = .labelColor
        editor.writingToolsBehavior = .none
        editor.isAutomaticLinkDetectionEnabled = false
        editor.isAutomaticDataDetectionEnabled = false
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
        editor.textContainerInset = NSSize(width: 5, height: 8)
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
        editor.setAccessibilityIdentifier(identifier)
        if !editor.hasMarkedText(), !editor.string.utf8.elementsEqual(text.utf8) {
            editor.localUndo.removeAllActions()
            editor.string = text
            editor.refreshColors()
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
