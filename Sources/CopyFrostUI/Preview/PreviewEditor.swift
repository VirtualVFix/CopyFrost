// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore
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
    /// In the Quick strip the editor has a fixed height, and the window grows around it.
    var strip = false
    @Environment(\.contentTypography) private var typography
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    @State private var preview = false
    @State private var focused = false
    @State private var formatting = DraftFormatting()

    /// About a fifth of the screen, within the limits that keep a few lines in view and the cards on screen.
    static func stripTextHeight(screen: CGFloat) -> CGFloat {
        min(190, max(116, (screen * 0.19).rounded()))
    }

    private var textHeight: CGFloat? {
        strip ? Self.stripTextHeight(screen: NSScreen.main?.frame.height ?? 0) : nil
    }

    private var inset: CGFloat { strip ? 12 : 13 }

    var body: some View {
        VStack(spacing: 0) {
            if let draft = controller.draft {
                VStack(alignment: .leading, spacing: 6) {
                    toolbar
                    if let file = controller.document {
                        Label(file.fileName, systemImage: "doc.text")
                            .font(.caption).lineLimit(1).truncationMode(.middle)
                    }
                }
                .padding(.horizontal, inset).padding(.vertical, strip ? 6 : 9)
                HistoryRule()
                // The text runs from edge to edge between the toolbar and the buttons.
                Group {
                    if preview {
                        Self.draftPreview(draft.text, row: row, documentIsMarkdown: controller.document?.isMarkdown)
                            .padding(14)
                    } else {
                        DraftTextView(controller: controller, sensitive: row.isProtected, formatting: formatting,
                                      font: typography.editorFont(isCode: usesCodeFont),
                                      focusChanged: { focused = $0 })
                            .accessibilityHidden(row.isProtected)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(height: textHeight)
                .background(!preview && scheme == .dark ? palette.field : palette.subtle)
                .overlay {
                    if focused && !preview {
                        Rectangle().strokeBorder(palette.selection, lineWidth: 2).allowsHitTesting(false)
                    }
                }
                // Removing the field for Preview does not report that it lost focus.
                .onChange(of: preview) { focused = false }
            } else if controller.issue == nil {
                ProgressView("Opening editor…").frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(height: textHeight)
            } else if !strip {
                Spacer()
            }
            Group {
                if let problem = controller.issue ?? controller.validation {
                    Text(problem).foregroundStyle(.red)
                } else if controller.draft != nil {
                    Text(hint).foregroundStyle(palette.dim)
                }
            }
            .font(.system(size: 11))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, inset).padding(.vertical, 6)
            HistoryRule()
            HStack(spacing: strip ? 8 : 7) {
                Button("Cancel") { controller.requestClose() }
                    .buttonStyle(ReviewButtonStyle(width: 64)).disabled(controller.isSaving)
                    .accessibilityIdentifier("preview.editor.cancel")
                Spacer(minLength: 0)
                if controller.isSaving { ProgressView().controlSize(.small) }
                Button(controller.document == nil ? String(localized: "Save changes") : String(localized: "Save file…")) {
                    controller.save()
                }
                    .buttonStyle(ReviewButtonStyle(primary: true, width: 106))
                    .disabled(!controller.canSave)
                    .accessibilityIdentifier("preview.editor.save")
            }
            .padding(.horizontal, inset).padding(.vertical, strip ? 9 : 11)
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

    /// Formatting tools sit on a fill. Undo and redo are bare and larger.
    private func tool(_ symbol: String, _ label: String, filled: Bool = true,
                      action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5)
        return Button(action: action) {
            if symbol == "H" {
                Text(verbatim: symbol)
            } else {
                Image(systemName: symbol)
            }
        }
        .buttonStyle(ReviewIconStyle(size: filled ? 23 : 26))
        .background(filled ? palette.subtle : .clear, in: shape)
        .overlay {
            if filled && contrast == .increased { shape.strokeBorder(palette.edge).allowsHitTesting(false) }
        }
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
        PreviewModePicker(title: String(localized: "Editor mode"), preview: $preview, segmentWidth: 55)
            .accessibilityIdentifier("preview.editor.mode")
    }

    private var commands: some View {
        HStack(spacing: 7) {
            HStack(spacing: 6) {
                tool("arrow.uturn.backward", String(localized: "Undo"), filled: false, action: controller.undo)
                    .disabled(!controller.canUndo).accessibilityIdentifier("preview.editor.undo")
                tool("arrow.uturn.forward", String(localized: "Redo"), filled: false, action: controller.redo)
                    .disabled(!controller.canRedo).accessibilityIdentifier("preview.editor.redo")
            }
            if Self.allowsMarkdown(row, documentIsMarkdown: controller.document?.isMarkdown) {
                HistoryRule().frame(height: 18)
                HStack(spacing: 3) {
                    tool("bold", String(localized: "Bold")) { formatting.wrap("**", "**") }
                        .accessibilityIdentifier("preview.editor.bold")
                    tool("italic", String(localized: "Italic")) { formatting.wrap("*", "*") }
                    tool("chevron.left.forwardslash.chevron.right", String(localized: "Inline code")) { formatting.wrap("`", "`") }
                    tool("H", String(localized: "Heading")) { formatting.wrap("## ", "") }
                    tool("list.bullet", String(localized: "List")) { formatting.wrap("- ", "") }
                }
                .disabled(preview || controller.isSaving)
            } else if !row.isProtected {
                Text(PreviewText.language(controller.draft?.text ?? "")?.name ??
                     CaptureAnimationCategoryList.settingsLabel(for: row.primaryType))
                    .font(.system(size: 12)).foregroundStyle(DimInk()).lineLimit(1)
            }
        }
    }

    private var hint: String {
        if controller.document != nil {
            return String(localized: "Review the filename and grant access before saving the file.")
        }
        if row.isProtected { return String(localized: "Saving keeps this item in Secrets and hides it again.") }
        if row.primaryType == .image { return String(localized: "Only the attached text changes. The image stays intact.") }
        return String(localized: "Saving updates the stored text without pasting. Rich formatting is removed.")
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
    let focusChanged: @MainActor (Bool) -> Void

    /// The design's ink. AppKit's own text colour is pure black or white.
    private static func ink(_ scheme: ColorScheme) -> NSColor {
        scheme == .dark ? NSColor(white: 1, alpha: 0.92)
            : NSColor(srgbRed: 32 / 255, green: 33 / 255, blue: 39 / 255, alpha: 1)
    }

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
        // With the line fragment padding this is 14 points from each side.
        view.textContainerInset = NSSize(width: 9, height: 14)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        paragraph.tabStops = []
        paragraph.defaultTabInterval = 29
        view.defaultParagraphStyle = paragraph
        view.font = font
        view.sensitive = sensitive
        view.setAccessibilityLabel(controller.document == nil ? String(localized: "Edit stored text")
            : String(localized: "Edit file contents"))
        if sensitive { view.setAccessibilityElement(false) }
        view.controller = controller
        view.focusChanged = focusChanged
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? DraftField else { return }
        view.isEditable = !controller.isSaving
        guard !view.hasMarkedText() else { return }
        if view.font != font { view.font = font }
        let value = controller.draft?.text ?? ""
        if !view.string.utf8.elementsEqual(value.utf8) {
            let cursor = min(view.selectedRange().location, value.utf16.count)
            view.string = value
            view.setSelectedRange(NSRange(location: cursor, length: 0))
        }
        let ink = Self.ink(context.environment.colorScheme)
        if view.textColor != ink {
            view.textColor = ink
            view.insertionPointColor = ink
        }
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: ()) {
        guard let view = scroll.documentView as? DraftField else { return }
        view.controller = nil
        view.focusChanged = nil
        view.string = ""
        scroll.documentView = nil
    }
}

private final class DraftField: NSTextView {
    weak var controller: PreviewController?
    var sensitive = false
    var focusOnAttachment = false
    var focusChanged: (@MainActor (Bool) -> Void)?

    // Deferred: focus can move while SwiftUI is still updating the view.
    private func report(_ focused: Bool) {
        let changed = focusChanged
        Task { @MainActor in changed?(focused) }
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { report(true) }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted { report(false) }
        return accepted
    }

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
