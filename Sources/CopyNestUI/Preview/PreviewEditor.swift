// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore
import AppKit

enum EditorCommand: Equatable {
    case undo, redo, save, cancel

    static func resolve(key: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags) -> Self? {
        let flags = modifiers.intersection([.command, .control, .option, .shift])
        if key == 53 && flags.isEmpty { return .cancel }
        if characters?.lowercased() == "s" && flags == .command { return .save }
        guard characters?.lowercased() == "z" else { return nil }
        if flags == .command || flags == .control { return .undo }
        if flags == [.shift, .command] || flags == [.shift, .control] { return .redo }
        return nil
    }
}

struct PreviewEditor: View {
    @ObservedObject var controller: PreviewController
    let row: HistoryRow
    @State private var preview = false
    @State private var formatting = DraftFormatting()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let draft = controller.draft {
                toolbar
                if !row.isProtected && (controller.document?.isMarkdown ?? [.text, .personalInfo].contains(row.primaryType)) {
                    HStack(spacing: 5) {
                        format("bold", "Bold", "**", "**")
                        format("italic", "Italic", "*", "*")
                        format("textformat.size.larger", "Heading", "## ", "")
                        format("list.bullet", "List", "- ", "")
                        format("chevron.left.forwardslash.chevron.right", "Inline code", "`", "`")
                    }
                    .disabled(preview || controller.isSaving)
                }
                if let file = controller.document {
                    Label(file.fileName, systemImage: "doc.text")
                        .font(.caption).lineLimit(1).truncationMode(.middle)
                }
                if preview {
                    let language = row.isProtected ? nil : PreviewText.language(draft.text)
                    let formatted = controller.document?.isMarkdown ?? (language == nil && PreviewText.markdown(draft.text))
                    PreviewTextView(source: draft.text, syntax: language, markdown: formatted, sensitive: row.isProtected)
                } else {
                    DraftTextView(controller: controller, sensitive: row.isProtected, formatting: formatting)
                        .accessibilityHidden(row.isProtected)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(.quaternary))
                }
            } else if controller.issue == nil {
                ProgressView("Opening editor…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let problem = controller.issue ?? controller.validation {
                Text(problem).font(.caption).foregroundStyle(.red)
            } else if controller.draft != nil {
                Text(hint).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Cancel") { controller.requestClose() }.disabled(controller.isSaving)
                Spacer()
                if controller.isSaving { ProgressView().controlSize(.small) }
                Button(controller.document == nil ? "Save changes" : "Save file…") { controller.save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!controller.canSave)
            }
        }
        .padding(10)
    }

    private func format(_ symbol: String, _ label: String, _ prefix: String, _ suffix: String) -> some View {
        ClipActionButton(symbol: symbol, title: label) { formatting.wrap(prefix, suffix) }
    }

    private var toolbar: some View {
        HStack {
            ClipActionButton(symbol: "arrow.uturn.backward", title: "Undo", action: controller.undo)
                .disabled(!controller.canUndo)
            ClipActionButton(symbol: "arrow.uturn.forward", title: "Redo", action: controller.redo)
                .disabled(!controller.canRedo)
            Spacer()
            Picker("Editor mode", selection: $preview) {
                Text("Raw").tag(false)
                Text("Preview").tag(true)
            }
            .labelsHidden().pickerStyle(.segmented).fixedSize()
        }
    }

    private var hint: String {
        if controller.document != nil { return "Review the filename and grant access before saving the file." }
        if row.isProtected { return "Saving keeps this item in Secrets and hides it again." }
        if row.primaryType == .image { return "Only the attached text changes. The image stays intact." }
        return "Saving updates the stored text without pasting. Rich formatting is removed."
    }
}

@MainActor
private final class DraftFormatting {
    weak var field: DraftField?

    func wrap(_ prefix: String, _ suffix: String) {
        guard let field, !field.sensitive, field.isEditable, !field.hasMarkedText() else { return }
        let range = field.selectedRange()
        guard let selection = Range(range, in: field.string) else { return }
        let replacement = prefix + String(field.string[selection]) + suffix
        field.insertText(replacement, replacementRange: range)
        field.setSelectedRange(NSRange(location: range.location + prefix.utf16.count, length: range.length))
        field.window?.makeFirstResponder(field)
    }
}

/// Do not register draft contents in the window undo manager or smart text services.
private struct DraftTextView: NSViewRepresentable {
    @ObservedObject var controller: PreviewController
    let sensitive: Bool
    let formatting: DraftFormatting

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let view = DraftField(frame: NSRect(origin: .zero, size: scroll.contentSize))
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        formatting.field = view
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.writingToolsBehavior = .none
        view.usesFindPanel = false
        view.usesFindBar = false
        view.drawsBackground = false
        view.isHorizontallyResizable = false
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        view.textContainerInset = NSSize(width: 6, height: 8)
        view.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        view.sensitive = sensitive
        view.setAccessibilityLabel(controller.document == nil ? "Edit stored text" : "Edit file contents")
        if sensitive { view.setAccessibilityElement(false) }
        view.controller = controller
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? DraftField else { return }
        view.isEditable = !controller.isSaving
        let value = controller.draft?.text ?? ""
        guard !view.hasMarkedText(), !view.string.utf8.elementsEqual(value.utf8) else { return }
        let cursor = min(view.selectedRange().location, value.utf16.count)
        view.string = value
        view.setSelectedRange(NSRange(location: cursor, length: 0))
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: ()) {
        guard let view = scroll.documentView as? DraftField else { return }
        view.controller = nil
        view.string = ""
        scroll.documentView = nil
    }
}

private final class DraftField: NSTextView {
    weak var controller: PreviewController?
    var sensitive = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window { window.makeFirstResponder(self) }
    }

    override func didChangeText() {
        super.didChangeText()
        guard !hasMarkedText() else { return }
        controller?.replaceDraft(string)
    }

    override func copy(_ sender: Any?) {
        if !sensitive { super.copy(sender) }
    }

    override func cut(_ sender: Any?) {
        if !sensitive { super.cut(sender) }
    }

    override var writablePasteboardTypes: [NSPasteboard.PasteboardType] {
        sensitive ? [] : super.writablePasteboardTypes
    }

    override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        !sensitive && super.writeSelection(to: pboard, type: type)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        sensitive ? nil : super.menu(for: event)
    }

    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? {
        sensitive ? nil : super.validRequestor(forSendType: sendType, returnType: returnType)
    }
}
#endif
