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
    @Environment(\.contentTypography) private var typography
    @State private var preview = false
    @State private var formatting = DraftFormatting()

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 9) {
                if let draft = controller.draft {
                    toolbar
                    if let file = controller.document {
                        Label(file.fileName, systemImage: "doc.text")
                            .font(.caption).lineLimit(1).truncationMode(.middle)
                    }
                    if preview {
                        Self.draftPreview(draft.text, row: row, documentIsMarkdown: controller.document?.isMarkdown)
                            .padding(10)
                            .previewField(radius: 7)
                    } else {
                        DraftTextView(controller: controller, sensitive: row.isProtected, formatting: formatting,
                                      font: typography.editorFont(isCode: usesCodeFont))
                            .accessibilityHidden(row.isProtected)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .previewField(radius: 7)
                    }
                } else if controller.issue == nil {
                    ProgressView("Opening editor…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Spacer()
                }
                if let problem = controller.issue ?? controller.validation {
                    Text(problem).font(.system(size: 11)).foregroundStyle(.red)
                } else if controller.draft != nil {
                    Text(hint).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 13).padding(.vertical, 9)
            Divider()
            HStack(spacing: 7) {
                Spacer(minLength: 0)
                if controller.isSaving { ProgressView().controlSize(.small) }
                Button("Cancel") { controller.requestClose() }
                    .buttonStyle(ReviewButtonStyle(width: 72)).disabled(controller.isSaving)
                    .accessibilityIdentifier("preview.editor.cancel")
                Button(controller.document == nil ? "Save changes" : "Save file…") { controller.save() }
                    .buttonStyle(ReviewButtonStyle(primary: true, width: 106))
                    .disabled(!controller.canSave)
                    .accessibilityIdentifier("preview.editor.save")
            }
            .padding(.horizontal, 13).padding(.vertical, 11)
        }
    }

    private var usesCodeFont: Bool {
        if [.code, .data].contains(row.primaryType) { return true }
        guard !row.isProtected, let document = controller.document, !document.isMarkdown else { return false }
        return PreviewText.language(document.text) != nil
    }

    static func draftPreview(_ text: String, row: HistoryRow, documentIsMarkdown: Bool?) -> PreviewTextView {
        let syntax = row.isProtected || documentIsMarkdown == true ? nil : PreviewText.language(text)
        let markdown = allowsMarkdown(row, documentIsMarkdown: documentIsMarkdown)
            && (documentIsMarkdown ?? (syntax == nil && PreviewText.markdown(text)))
        return PreviewTextView(source: text, syntax: syntax, markdown: markdown,
                               sensitive: row.isProtected, block: !markdown, inEditor: true,
                               isCode: [.code, .data].contains(row.primaryType))
    }

    private static func allowsMarkdown(_ row: HistoryRow, documentIsMarkdown: Bool?) -> Bool {
        !row.isProtected && (documentIsMarkdown ?? [.text, .personalInfo].contains(row.primaryType))
    }

    private func tool(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(ReviewIconStyle(size: 23))
            .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(.secondary.opacity(0.2)).allowsHitTesting(false) }
            .help(label).accessibilityLabel(label)
    }

    private var toolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) {
                commands.fixedSize()
                Spacer(minLength: 0)
                mode
            }
            VStack(alignment: .trailing, spacing: 5) {
                commands.frame(maxWidth: .infinity, alignment: .leading)
                mode
            }
        }
    }

    private var mode: some View {
        PreviewModePicker(title: "Editor mode", preview: $preview)
            .accessibilityIdentifier("preview.editor.mode")
    }

    private var commands: some View {
        HStack(spacing: 7) {
            HStack(spacing: 2) {
                tool("arrow.uturn.backward", "Undo", action: controller.undo)
                    .disabled(!controller.canUndo).accessibilityIdentifier("preview.editor.undo")
                tool("arrow.uturn.forward", "Redo", action: controller.redo)
                    .disabled(!controller.canRedo).accessibilityIdentifier("preview.editor.redo")
            }
            if Self.allowsMarkdown(row, documentIsMarkdown: controller.document?.isMarkdown) {
                HStack(spacing: 3) {
                    tool("bold", "Bold") { formatting.wrap("**", "**") }
                        .accessibilityIdentifier("preview.editor.bold")
                    tool("italic", "Italic") { formatting.wrap("*", "*") }
                    tool("textformat.size.larger", "Heading") { formatting.wrap("## ", "") }
                    tool("list.bullet", "List") { formatting.wrap("- ", "") }
                    tool("chevron.left.forwardslash.chevron.right", "Inline code") { formatting.wrap("`", "`") }
                }
                .disabled(preview || controller.isSaving)
            } else if !row.isProtected {
                Text(PreviewText.language(controller.draft?.text ?? "")?.name ??
                     CaptureAnimationCategoryList.settingsLabel(for: row.primaryType))
                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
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
    // Focus the original draft once. Returning from Preview remounts the field,
    // but arrow keys still belong to the mode picker until the user enters the text.
    var needsInitialFocus = true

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
    let font: NSFont

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let view = DraftField(frame: NSRect(origin: .zero, size: scroll.contentSize))
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        formatting.field = view
        view.focusOnAttachment = formatting.needsInitialFocus
        formatting.needsInitialFocus = false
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
        view.textContainerInset = NSSize(width: 5, height: 9)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        paragraph.tabStops = []
        paragraph.defaultTabInterval = 29
        view.defaultParagraphStyle = paragraph
        view.font = font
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
        guard !view.hasMarkedText() else { return }
        if view.font != font { view.font = font }
        let value = controller.draft?.text ?? ""
        guard !view.string.utf8.elementsEqual(value.utf8) else { return }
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
    var focusOnAttachment = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window, focusOnAttachment {
            focusOnAttachment = false
            window.makeFirstResponder(self)
        }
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
