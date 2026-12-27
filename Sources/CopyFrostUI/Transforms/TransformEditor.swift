// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import CopyFrostCore

#if DEBUG && COPYFROST_CODE_TOOLS
struct TransformMethodPicker: View {
    @Binding var code: Bool

    var body: some View {
        ModeSegments(title: "Transform method", first: RecipeMode.steps.rawValue, second: RecipeMode.code.rawValue,
                     secondSelected: $code)
            .accessibilityIdentifier("transform.editor.method")
    }
}
#endif

#if DEBUG
extension EnvironmentValues {
    /// The result a native fixture gives a test. The app never sets it and asks the service.
    @Entry public var transformAnswer: (@Sendable (TransformDraft) -> String)? = nil
}
#endif

struct TransformEditor: View {
    @Binding private var config: TransformConfig
    #if DEBUG
    @Environment(\.transformAnswer) private var answer
    #endif
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette
    @State private var session: TransformEditorSession
    @State private var showLimits = false
    @State private var results = 0
    @State private var sourceUndo = UndoManager()
    private let onPinNewTransform: ((TransformID) -> Void)?

    init(config: Binding<TransformConfig>, initial: TransformDraft,
         onPinNewTransform: ((TransformID) -> Void)? = nil) {
        _config = config
        _session = State(initialValue: TransformEditorSession(initial, in: config.wrappedValue))
        self.onPinNewTransform = onPinNewTransform
    }

    private var draft: TransformDraft { session.draft }

    private var saveIssue: String? {
        guard draft.output != nil else { return nil }
        var copy = config
        do {
            try copy.save(draft)
            return nil
        } catch { return (error as? TransformFailure)?.shownReason
            ?? String(localized: "Check this transform.") }
    }

    private var code: Bool {
        #if DEBUG && COPYFROST_CODE_TOOLS
        draft.mode == .code
        #else
        false
        #endif
    }

    private func run() { session.beginTest(in: config) }

    var body: some View {
        if session.canEdit(in: config) {
            editor
        } else {
            VStack(spacing: 12) {
                Text("This transform can’t be edited in this build.")
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("transform.editor.close")
            }
            .padding().frame(width: EditorSheet<EmptyView, EmptyView, EmptyView>.width)
        }
    }

    private var editor: some View {
        let token = session.runID
        let issue = saveIssue
        return EditorSheet(name: "transform.editor", title: title, symbol: "wand.and.stars", tint: Self.tint,
                           end: results, onClose: { dismiss() }, onRun: run) {
            #if DEBUG && COPYFROST_CODE_TOOLS
            if !session.editing || code {
                DebugPreviewBadge()
                    .accessibilityLabel("Code is available in Debug builds only")
                    .accessibilityIdentifier("transform.editor.debug")
            }
            TransformMethodPicker(code: Binding(get: { code }, set: { session.switchMode($0 ? .code : .steps) }))
            #elseif DEBUG
            if !session.editing { DebugPreviewBadge() }
            #endif
        } content: {
            Group {
                EditorNameRow(name: "transform.editor", placeholder: "Name your transform", text: $session.name,
                              example: session.selectedExample?.title ?? String(localized: "Custom"), issue: issue,
                              issueID: "transform.editor.nameError", examplesID: "transform.editor.templates") {
                    ForEach(session.examples, id: \.title) { example in
                        Button(example.title) { session.select(example) }
                    }
                }
                source
            }
            .disabled(token != nil)
            EditorTest(name: "transform.editor", sample: $session.sample, status: session.status,
                       running: token != nil, onAnother: { session.tryAnother() }, onRun: run) {
                EmptyView()
            } result: { result }
            .padding(.top, code ? 12 : 13)
            if showLimits { limits }
        } footer: { footer(canSave: draft.output != nil && issue == nil && token == nil) }
        .onDisappear {
            session.clear()
            sourceUndo.removeAllActions()
        }
        .onChange(of: showLimits) { if showLimits { results += 1 } }
        .onChange(of: session.status) {
            if draft.output != nil || session.errorText != nil { results += 1 }
        }
        .task(id: token) {
            guard let token, token == session.runID, session.canEdit(in: config) else { return }
            #if DEBUG
            if let answer { return session.finishTest(token, result: .success(draft.answered(answer(draft)))) }
            #endif
            let result: Result<TransformDraft, Error>
            do {
                result = .success(try await TransformEngine().test(draft))
            } catch {
                result = .failure(error)
            }
            guard !Task.isCancelled, session.canEdit(in: config) else { return }
            session.finishTest(token, result: result)
        }
    }

    static let tint = Color(red: 0x86 / 255, green: 0x62 / 255, blue: 0xd5 / 255)

    private var title: String {
        #if COPYFROST_NEW_TRANSFORM
        if !session.editing { return "New transform" }
        #endif
        return String(localized: "Edit transform")
    }

    @ViewBuilder private var source: some View {
        EditorSourceHeading(name: "transform.editor", title: code ? String(localized: "Code") : String(localized: "Text recipe"),
                            limits: $showLimits)
        if let steps = session.steps {
            HStack {
                Text("Apply in order").font(.system(size: 12.5))
                Spacer(minLength: 0)
                EditorLink(title: String(localized: "Step"), symbol: "plus", size: 12, id: "transform.editor.add") {
                    session.editSteps { $0.append(TransformStep()) }
                }
                .accessibilityLabel("Add step")
                .disabled(steps.count >= 16)
            }
            .frame(height: 27).padding(.top, 10).padding(.bottom, 8)
            EditorRows(count: steps.count) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    TransformStepRow(index: index, count: steps.count, step: Binding(
                        get: { session.steps?.first { $0.id == step.id } ?? step },
                        set: { value in
                            session.editSteps { rows in
                                if let row = rows.firstIndex(where: { $0.id == step.id }) { rows[row] = value }
                            }
                        }
                    ), up: { session.editSteps { if index > 0, index < $0.count { $0.swapAt(index, index - 1) } } },
                       remove: { session.editSteps { rows in rows.removeAll { $0.id == step.id } } })
                }
            }
        } else {
            EditorSourceBox(text: $session.source, label: code ? String(localized: "Transform code") : String(localized: "Text recipe"),
                            id: "transform.editor.source", undo: sourceUndo, onRun: run)
                .padding(.top, 8)
            #if DEBUG && COPYFROST_CODE_TOOLS
            if code {
                EditorCodeTools(name: "transform.editor", note: "Text → text · Sample only") { example in
                    session.showCodeExample(example)
                    if example != .restore { run() }
                }
            } else { textNote }
            #else
            textNote
            #endif
        }
    }

    /// Below a recipe that is edited as text.
    private var textNote: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if session.canShowSteps {
                Text("One step per line.")
                Spacer(minLength: 0)
                EditorLink(title: String(localized: "Show as steps"), id: "transform.editor.showSteps") { session.showSteps() }
            } else {
                Text("One step per line. Rows can’t show all of this recipe, so it stays as text.")
                    .accessibilityIdentifier("transform.editor.textOnly")
            }
        }
        .font(.system(size: 11.5)).foregroundStyle(palette.dim)
        .padding(.horizontal, 2).padding(.top, 7)
    }

    private var limits: some View {
        EditorLimits {
            #if DEBUG && COPYFROST_CODE_TOOLS
            if code { codeLimits } else { stepLimits }
            #else
            stepLimits
            #endif
        }
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    @ViewBuilder private var codeLimits: some View {
        Text("4 KiB and 100 lines of code, 64 KiB of text, 1,000 loop iterations and 150 ms per test. Code gets one text input. It cannot access files, networks or other records.")
        Text("Write one `def transform(text):` function. Use local variables, lists, integer arithmetic, comparisons, `if`, `elif`, `else` and bounded `for` loops. Return a single string.")
        Text("Use `len`, `str`, `range`, `color(\"RGB\", text)`, `.strip()`, `.upper()`, `.lower()`, `.split()` with a separator, `.splitlines()`, `.join()`, `.replace()`, `.startswith()`, `.endswith()` and `.append()`.")
        Text("`match(pattern, text)` tests a pattern. `sub(pattern, replacement, text)` replaces matches literally. Use anchors, character classes, dot and `* + ?`. Groups, alternatives and backreferences are unavailable.")
        Text("If the transform service is unavailable, nothing runs. Keep the draft and try again. A failed test can’t change a record.")
    }
    #endif

    @ViewBuilder private var stepLimits: some View {
        Text("16 steps, 4 KiB of recipe, 64 KiB of text and 150 ms per test. A step gets text only. It cannot access files, networks or other records.")
            .accessibilityIdentifier("transform.editor.budget")
        if session.steps == nil {
            Text(#"Use `trim()`, `uppercase()`, `lowercase()`, `replace("a", "b")`, `replaceAll("a", "b")`, `prefix("a")`, `suffix("a")`, `removeBlankLines()` or `color("HEX")`."#)
        }
        Text("A failed step stops the test. A failed test can’t change a record.")
        if session.steps != nil {
            EditorLink(title: String(localized: "Edit as text"), id: "transform.editor.showText") { session.showText() }
        }
    }

    @ViewBuilder private var result: some View {
        if let output = draft.output {
            Text(verbatim: output).font(.system(size: 12, design: .monospaced)).lineSpacing(3)
                .foregroundStyle(EditorOutcome.passed(scheme))
                .textSelection(.enabled)
        } else if let error = session.errorText {
            EditorOutcome(kind: .failure, text: error, id: "transform.editor.error")
        } else {
            EditorHint(text: session.runID == nil ? String(localized: "Run the test to see the result.") : String(localized: "Running…"),
                       id: "transform.editor.hint")
        }
    }

    @ViewBuilder private func footer(canSave: Bool) -> some View {
        Toggle("Enable in menu", isOn: $session.enabled)
            .toggleStyle(.checkbox).disabled(session.runID != nil)
            .accessibilityIdentifier("transform.editor.enabled")
        Spacer(minLength: 0)
        Button("Cancel") { dismiss() }
            .buttonStyle(ReviewButtonStyle(minWidth: 76))
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("transform.editor.cancel")
        Button(session.saveTitle(canPin: onPinNewTransform != nil)) {
            guard canSave, session.canEdit(in: config), session.runID == nil else { return }
            do {
                try config.save(draft)
                if let id = session.pinCandidate(in: config) {
                    onPinNewTransform?(id)
                }
                dismiss()
            } catch { session.rejectSave() }
        }
        .buttonStyle(ReviewButtonStyle(primary: true))
        .disabled(!canSave)
        .accessibilityIdentifier("transform.editor.save")
    }
}

private struct TransformStepRow: View {
    let index: Int
    let count: Int
    @Binding var step: TransformStep
    let up: () -> Void
    let remove: () -> Void

    var body: some View {
        EditorRow(index: index) {
            MenuField(String(localized: "Step \(index + 1)"), selection: $step.kind,
                      choices: TransformStep.Kind.allCases.map { ($0, $0.title) }, fill: \.plate)
                .frame(width: 150)
                .accessibilityIdentifier("transform.editor.step.\(index)")
            switch step.kind {
            case .replaceAll, .replace:
                value(width: 122.5)
                TextField("With", text: $step.replacement).editorField(height: 27).frame(width: 122.5)
                    .accessibilityLabel("Replace with")
                    .accessibilityIdentifier("transform.editor.with.\(index)")
            case .prefix, .suffix:
                value(width: 227)
            case .color:
                MenuField(String(localized: "Color format"), selection: $step.value,
                          choices: TransformColorFormat.allCases.map { ($0.rawValue, $0.rawValue) }, fill: \.plate)
                    .frame(width: 90)
                    .accessibilityIdentifier("transform.editor.value.\(index)")
            case .trim, .uppercase, .lowercase, .removeBlankLines:
                EmptyView()
            }
            Spacer(minLength: 0)
            EditorRowButton(symbol: "chevron.up", title: String(localized: "Move step up"), id: "transform.editor.up.\(index)", action: up)
                .disabled(index == 0)
            EditorRowButton(symbol: "xmark", title: String(localized: "Remove step"), id: "transform.editor.remove.\(index)",
                            action: remove)
                .disabled(count == 1)
        }
    }

    private func value(width: CGFloat) -> some View {
        TextField("Value", text: $step.value).editorField(height: 27).frame(width: width)
            .accessibilityLabel("Value \(index + 1)")
            .accessibilityIdentifier("transform.editor.value.\(index)")
    }
}

/// A plain-text editor prevents quote substitution and keeps undo local to this draft.
struct RecipeTextView: NSViewRepresentable {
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
        scroll.hasHorizontalScroller = highlightsSource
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
        editor.font = .monospacedSystemFont(ofSize: highlightsSource ? 12.5 : 12, weight: .regular)
        let lines = NSMutableParagraphStyle()
        lines.minimumLineHeight = highlightsSource ? 19 : 17
        lines.maximumLineHeight = lines.minimumLineHeight
        editor.defaultParagraphStyle = lines
        editor.typingAttributes[.paragraphStyle] = lines
        // The text container adds 5 points on each side.
        editor.textContainerInset = NSSize(width: highlightsSource ? 7 : 5, height: highlightsSource ? 9 : 7)
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = highlightsSource
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = !highlightsSource
        if highlightsSource {
            // Keep each numbered diagnostic aligned with one physical line of source.
            editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            editor.textContainer?.containerSize = editor.maxSize
        }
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
