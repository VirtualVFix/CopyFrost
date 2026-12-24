// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import CopyNestCore

#if DEBUG && COPYFROST_CODE_TOOLS
struct TransformMethodPicker: View {
    @Binding var code: Bool

    var body: some View {
        ModeSegments(title: "Transform method", first: RecipeMode.steps.rawValue, second: RecipeMode.code.rawValue,
                     firstWidth: 52, secondSelected: $code)
            .accessibilityIdentifier("transform.editor.method")
    }
}
#endif

struct TransformEditor: View {
    @Binding private var config: TransformConfig
    @Environment(\.dismiss) private var dismiss
    @State private var session: TransformEditorSession
    @State private var showGuide = false
    @State private var documentHeight: CGFloat = 0
    @State private var issueHeight: CGFloat = 0
    @State private var guidanceHeight: CGFloat = 14
    @State private var sourceUndo = UndoManager()
    private let windowHeight: CGFloat
    private let onPinNewTransform: ((TransformID) -> Void)?

    init(config: Binding<TransformConfig>, initial: TransformDraft, windowHeight: CGFloat = .infinity,
         onPinNewTransform: ((TransformID) -> Void)? = nil) {
        _config = config
        _session = State(initialValue: TransformEditorSession(initial, in: config.wrappedValue))
        self.windowHeight = windowHeight
        self.onPinNewTransform = onPinNewTransform
    }

    private func field(_ key: WritableKeyPath<TransformDraft, String>) -> Binding<String> {
        Binding(get: { session.draft[keyPath: key] }, set: {
            session.draft[keyPath: key] = $0
            session.invalidate()
        })
    }

    private var draft: TransformDraft { session.draft }

    private var saveIssue: String? {
        guard draft.output != nil else { return nil }
        var copy = config
        do {
            try copy.save(draft)
            return nil
        } catch { return (error as? TransformFailure)?.reason ?? "Check this transform." }
    }

    private func run() { session.beginTest(in: config) }

    private var code: Bool {
        #if DEBUG && COPYFROST_CODE_TOOLS
        draft.mode == .code
        #else
        false
        #endif
    }

    private func cancel() {
        session.invalidate()
        dismiss()
    }

    /// Keep the whole document above the fixed actions whenever it fits.
    /// On smaller screens and windows the body scrolls and the footer stays reachable.
    static func sheetHeight(code: Bool, document: CGFloat, issue: CGFloat, available: CGFloat,
                            window: CGFloat = .infinity) -> CGFloat {
        let minimum: CGFloat = code ? 580 : 490
        // Insets, title, divider, actions and three vertical gaps.
        let chrome: CGFloat = 32 + 28 + 1 + 28 + 30
        let full = ceil(document) + chrome + (issue > 0 ? ceil(issue) + 10 : 0)
        return min(max(minimum, full), max(320, min(available - 92, window)))
    }

    var body: some View {
        if session.canEdit(in: config) {
            editor
        } else {
            VStack(spacing: 12) {
                Text("This transform can’t be edited in this build.")
                Button("Close", action: cancel)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("transform.editor.close")
            }
            .padding().frame(width: 620)
        }
    }

    private var editor: some View {
        let issue = session.errorText ?? saveIssue
        let token = session.runID
        let height = Self.sheetHeight(code: code, document: documentHeight + guidanceHeight + 10,
                                      issue: issue == nil ? 0 : issueHeight,
                                      available: NSScreen.main?.visibleFrame.height ?? 740,
                                      window: windowHeight)
        return VStack(alignment: .leading, spacing: 10) {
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
                .onChange(of: session.status) {
                    if draft.output != nil || session.errorText != nil { reader.scrollTo("sample", anchor: .bottom) }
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
            footer(canSave: draft.output != nil && issue == nil && session.runID == nil)
        }
        .font(.system(size: 12.5, weight: .medium))
        .padding(.horizontal, 19).padding(.vertical, 16)
        .frame(width: code ? 620 : 540, height: height)
        .transformSurface(.plate)
        .onDisappear {
            session.clear()
            sourceUndo.removeAllActions()
        }
        .task(id: token) {
            guard let token, token == session.runID, session.canEdit(in: config) else { return }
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

    private var header: some View {
        HStack(spacing: 10) {
            TransformTile(symbol: code ? "chevron.left.forwardslash.chevron.right" : "wand.and.stars", size: 28)
            #if COPYFROST_NEW_TRANSFORM
            Text(session.editing ? "Edit transform" : "New transform")
                .font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
            #else
            Text("Edit transform")
                .font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
            #endif
            Spacer()
            #if DEBUG && COPYFROST_CODE_TOOLS
            TransformMethodPicker(code: Binding(get: { code }, set: { session.switchMode($0 ? .code : .steps) }))
            SettingsBadge(text: "Debug", color: .orange)
                .accessibilityLabel("Code is available in Debug builds only")
                .accessibilityIdentifier("transform.editor.debug")
            #endif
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
                TextField("Rename draft to final", text: $session.draft.name)
                    .textFieldStyle(.plain).font(.system(size: 13))
                    .padding(.horizontal, 10).frame(height: 32)
                    .transformSurface(.field, radius: 7)
                    .accessibilityLabel("Name")
                    .accessibilityIdentifier("transform.editor.name")
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Start with")
                let title = session.selectedExample?.title ?? "Custom"
                Menu(title) {
                    exampleButtons(session.examples.filter { $0.failureName == nil })
                    Divider()
                    exampleButtons(session.examples.filter { $0.failureName != nil })
                }
                .controlSize(.large).frame(height: 32)
                .accessibilityLabel("Start with")
                .accessibilityValue(title)
                .accessibilityIdentifier("transform.editor.templates")
            }
            .frame(width: code ? 224 : 176)
        }
        .disabled(session.runID != nil)
    }

    private func exampleButtons(_ examples: [TransformExample]) -> some View {
        ForEach(examples, id: \.title) { example in
            Button(example.title) { session.select(example) }
        }
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(code ? "Code" : "Text recipe")
                #if DEBUG && COPYFROST_CODE_TOOLS
                if code {
                    Text("Starlark subset").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                #endif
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
                    if session.errorText != nil {
                        RoundedRectangle(cornerRadius: 7).strokeBorder(.red.opacity(0.55)).allowsHitTesting(false)
                    }
                }
        }
    }

    private var limitsTitle: String {
        #if DEBUG && COPYFROST_CODE_TOOLS
        if code { return "Code, regular expressions and limits" }
        #endif
        return "Allowed steps and limits"
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { showGuide.toggle() } label: {
                HStack(spacing: 5) {
                    Image(systemName: showGuide ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 12).accessibilityHidden(true)
                    Text(limitsTitle)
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
                    #if DEBUG && COPYFROST_CODE_TOOLS
                    if code {
                        Text("Write one `def transform(text):` function. Use local variables, lists, integer arithmetic, comparisons, `if`, `elif`, `else` and bounded `for` loops. Return a single string.")
                        Text("Use `len`, `str`, `range`, `color(\"RGB\", text)`, `.strip()`, `.upper()`, `.lower()`, `.split()` with a separator, `.splitlines()`, `.join()`, `.replace()`, `.startswith()`, `.endswith()` and `.append()`.")
                        Text("`match(pattern, text)` tests a pattern. `sub(pattern, replacement, text)` replaces matches literally. Use anchors, character classes, dot and `* + ?`. Groups, alternatives and backreferences are unavailable.")
                        Text("4 KiB source · 100 instructions · 8 nested blocks · 160-byte patterns · 10,000 execution steps")
                    } else {
                        stepGuide
                    }
                    #else
                    stepGuide
                    #endif
                }
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary).padding(.top, 5)
            }
            Label(code ? "Text only · 1,000 iterations · 64 KiB per value · 150 ms"
                       : "Text only · 16 steps · 4 KiB recipe · 64 KiB per text value", systemImage: "shield")
                .foregroundStyle(.secondary)
        }
        .font(.system(size: 11.5))
    }

    @ViewBuilder private var stepGuide: some View {
        Text(#"One step per line. Use `trim()`, `uppercase()`, `lowercase()`, `replace("a", "b")`, `replaceAll("a", "b")` or `color("HEX")`."#)
        Text("Color formats include HEX, RGB, HSL, HSV and approximate CMYK. A failed step stops the test. The sample is never saved.")
        Text("150 ms execution budget")
            .accessibilityIdentifier("transform.editor.budget")
    }

    private var statusColor: Color {
        if session.errorText != nil { return .red }
        if draft.output != nil { return .green }
        return session.hasRun && session.runID == nil ? .orange : .secondary
    }

    private var sample: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Sample input")
                RecipeTextView(text: field(\.sample), label: "Sample input",
                               identifier: "transform.editor.sample", onRun: run)
                    .frame(height: 86).transformSurface(.field, radius: 7)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Result")
                    Spacer()
                    Text(session.status).font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(statusColor)
                        .accessibilityLabel("Result · \(session.status)")
                        .accessibilityIdentifier("transform.editor.status")
                }
                ScrollView {
                    Group {
                        if let output = draft.output {
                            Text(verbatim: output).font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Color.accentColor).lineSpacing(3)
                        } else {
                            Text(session.errorText == nil ? "Run test to see the result." : "No result")
                                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                }
                .frame(height: 86).transformSurface(.field, radius: 7)
                .accessibilityIdentifier("transform.editor.output")
            }
        }
    }

    private func footer(canSave: Bool) -> some View {
        HStack(spacing: 9) {
            Toggle("Enable in menu", isOn: $session.draft.enabled)
                .toggleStyle(.checkbox).font(.system(size: 12)).disabled(session.runID != nil)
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
            .disabled(session.runID != nil)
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
        editor.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        editor.textContainerInset = NSSize(width: 5, height: 8)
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
