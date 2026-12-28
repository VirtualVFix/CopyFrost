// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI

private struct SupportHeading: View {
    let symbol: String
    let tint: UInt32
    let title: String
    let detail: String
    var compact = false

    var body: some View {
        HStack(spacing: 14) {
            TransformTile(symbol: symbol, tint: Color(.sRGB, red: Double(tint >> 16 & 255) / 255,
                                                      green: Double(tint >> 8 & 255) / 255, blue: Double(tint & 255) / 255),
                          size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .semibold)).tracking(-0.3).frame(height: 21)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("support.heading")
                // The design's line is 17.75 pt high, the system's 15.
                Text(detail).font(.system(size: 12.5)).modifier(PaperNestForeground(role: \.dim))
                    .lineSpacing(2.75).padding(.vertical, 1.4)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("support.note")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20).padding(.vertical, compact ? 14 : 20)
    }
}

private struct SupportFooter<Buttons: View>: View {
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(spacing: 0) {
            PaperNestFill(role: \.edge).frame(height: 1)
            HStack(spacing: 9) { buttons }.padding(.horizontal, 18).frame(height: 53)
                .background { PaperNestFill(role: \.chrome).opacity(0.66) }
        }
    }
}

private extension ButtonStyle where Self == ReviewButtonStyle {
    static func support(primary: Bool = false) -> Self { .init(primary: primary, minWidth: primary ? 94 : 82) }
}

/// A Help entry whose page has no address yet.
struct ComingSoonView: View {
    let page: HelpPage
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SupportHeading(symbol: page.symbol, tint: 0x387ED5, title: String(localized: "Link coming soon"), detail: page.detail)
            SupportFooter {
                Spacer()
                Button("Done", action: close)
                    .buttonStyle(.support(primary: true))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("support.done")
            }
        }
        .frame(width: 510)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(PlateWindow(artwork: false))
        .background(ProtectedWindowAttachment())
    }
}

#if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
struct SupportFormView: View {
    @ObservedObject var model: SupportFormModel
    let close: () -> Void
    var fit: (CGFloat) -> Void = { _ in }
    @FocusState private var focus: SupportField.Key?
    @State private var showsLog = false

    static func width(_ form: SupportForm) -> CGFloat { form.takesLogs ? 548 : 510 }

    /// The design counts 18.2 pt a line and 16 for the insets.
    static func areaHeight(lines: Int) -> CGFloat { max(54, (CGFloat(lines) * 18.2 + 16).rounded()) }

    /// The design's heights below the title bar. A small screen scrolls the middle part instead,
    /// and the review takes the height of its text.
    static func height(_ form: SupportForm, phase: SupportFormModel.Phase) -> CGFloat {
        switch phase {
        case .discard, .done: form.takesLogs ? 126 : 138
        case .edit, .review: form.takesLogs ? 658 : form.fields.count > 2 ? 462 : 411
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            switch model.phase {
            case .edit: editor
            case .review: review
            case .discard: discard
            case .done(let outcome): done(outcome)
            }
        }
        .font(.system(size: 13))
        .frame(width: Self.width(model.form))
        .frame(maxHeight: .infinity, alignment: .top)
        .modifier(PlateWindow(artwork: false))
        .background(ProtectedWindowAttachment())
        .onAppear { focus = model.form.fields.first?.id }
        .onChange(of: model.phase) { _, phase in
            if phase == .edit { focus = model.problem?.field ?? model.form.fields.first?.id }
        }
        .onChange(of: model.problem) { _, problem in
            if let problem { focus = problem.field }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("support.\(model.form.id)")
    }

    private func heading(_ title: String, _ detail: String) -> SupportHeading {
        SupportHeading(symbol: model.form.symbol, tint: model.form.tint, title: title, detail: detail,
                       compact: model.form.takesLogs)
    }

    private var cancel: some View {
        Button("Cancel", action: close)
            .buttonStyle(.support())
            .accessibilityIdentifier("support.cancel")
    }

    // MARK: - Edit

    @ViewBuilder private var editor: some View {
        heading(model.form.heading, model.form.note)
        GeometryReader { viewport in
            ScrollView {
                VStack(alignment: .leading, spacing: model.form.takesLogs ? 9 : 12) {
                    if model.form.takesLogs { diagnostics(review: false) }
                    ForEach(model.form.fields) { field in input(field) }
                    Text(model.form.footnote).font(.system(size: 11.5)).modifier(PaperNestForeground(role: \.dim))
                        .frame(minHeight: 16)
                        .accessibilityIdentifier("support.footnote")
                }
                .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 16)
                // The multi-line fields take any height the window has left over.
                .frame(minHeight: viewport.size.height, alignment: .top)
            }
        }
        SupportFooter {
            // In the bar, because the end of the form can be out of view.
            if let problem = model.problem { warning(problem.message, id: "support.problem") }
            Spacer()
            cancel
            Button("Review…") { model.review() }
                .buttonStyle(.support(primary: true))
                .keyboardShortcut(.defaultAction)
                .disabled(model.logsRequested && model.log == nil)
                .accessibilityIdentifier("support.review")
        }
    }

    private func warning(_ text: String, id: String) -> some View {
        Text(text).font(.system(size: 12)).modifier(PaperNestForeground(role: \.danger))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(id)
    }

    private func input(_ field: SupportField) -> some View {
        let text = Binding(get: { model[field.id] }, set: { model[field.id] = $0 })
        let invalid = model.problem?.field == field.id
        return VStack(alignment: .leading, spacing: 5) {
            Text(field.title).font(.system(size: 12, weight: .medium)).frame(height: 16).accessibilityHidden(true)
            Group {
                if field.lines == 1 {
                    TextField("", text: text)
                        .textFieldStyle(.plain)
                        .labelsHidden()
                        .mutedPlaceholder(Text(field.placeholder), shown: text.wrappedValue.isEmpty)
                        .padding(.horizontal, 10).frame(height: 31)
                } else {
                    TextEditor(text: text)
                        .scrollContentBackground(.hidden)
                        // The text view adds 5 pt of its own at each side.
                        .padding(.horizontal, 5).padding(.vertical, 9)
                        .mutedPlaceholder(Text(field.placeholder), shown: text.wrappedValue.isEmpty,
                                          alignment: .topLeading,
                                          insets: EdgeInsets(top: 9, leading: 10, bottom: 9, trailing: 10), lines: nil)
                        .frame(minHeight: Self.areaHeight(lines: field.lines), maxHeight: .infinity)
                        .onKeyPress(keys: [.tab, "\u{19}"]) { press in
                            moveFocus(press.modifiers.contains(.shift) ? -1 : 1)
                            return .handled
                        }
                }
            }
            .focused($focus, equals: field.id)
            .modifier(SupportBox(radius: 7, fill: \.field, invalid: invalid, focused: focus == field.id))
            .accessibilityLabel(field.title)
            .accessibilityHint(invalid ? model.problem?.message ?? "" : field.placeholder)
            .accessibilityIdentifier("support.field.\(field.id.rawValue)")
        }
    }

    /// Tab would otherwise insert a tab character in the multi-line fields.
    private func moveFocus(_ offset: Int) {
        let keys = model.form.fields.map(\.id)
        guard let focus, let index = keys.firstIndex(of: focus) else { return }
        if keys.indices.contains(index + offset) {
            self.focus = keys[index + offset]
        } else if offset > 0 {
            NSApp.keyWindow?.selectNextKeyView(nil)
        } else {
            NSApp.keyWindow?.selectPreviousKeyView(nil)
        }
    }

    // MARK: - App information and logs

    private func diagnostics(review: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("App and system").fontWeight(.semibold).frame(height: 16)
            Text(verbatim: model.environment.line).modifier(PaperNestForeground(role: \.dim)).textSelection(.enabled)
                .frame(height: 16).padding(.top, 4).padding(.bottom, 8)
                .accessibilityIdentifier("support.environment")
            PaperNestFill(role: \.edge).frame(height: 1).padding(.bottom, 8)
            if review {
                Text(model.log?.summary ?? "App logs not attached")
                    .font(.system(size: 11.5)).modifier(PaperNestForeground(role: \.dim)).frame(height: 16)
                    .accessibilityIdentifier("support.logs.summary")
            } else {
                HStack {
                    Text("Attach app logs").accessibilityHidden(true)
                    Spacer()
                    Toggle("Attach app logs", isOn: Binding(get: { model.logsRequested }, set: { on in
                        Task { await model.setLogs(on) }
                    }))
                    .toggleStyle(.switch).controlSize(.large).labelsHidden()
                    .accessibilityIdentifier("support.logs")
                }
                .frame(height: 22)
                if model.logsFailed {
                    warning("App logs are unavailable. Unlock CopyFrost or turn off masking, then try again.",
                            id: "support.logs.failure")
                        .padding(.top, 7)
                }
            }
            if let log = model.log {
                DisclosureGroup(isExpanded: review ? .constant(true) : $showsLog) {
                    SupportLogText(text: log.text).frame(height: 132)
                        .background { PaperNestFill(role: \.panel) }
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .padding(.top, 7)
                } label: {
                    Text("Preview app logs").modifier(PaperNestForeground(role: \.link))
                }
                .padding(.top, 7)
                .accessibilityIdentifier("support.logs.preview")
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 13).padding(.vertical, 11)
        .modifier(SupportBox(radius: 10, fill: \.subtle))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("App and system information")
    }

    // MARK: - Review

    private var reviewNote: String {
        switch model.destination {
        case .mail: "This is the complete text of the draft."
        case .page: "This is the complete text. Paste it into the form on the website."
        case nil: "This is the complete text. Copy it or save it as a file."
        }
    }

    private var review: some View {
        SupportReviewPage(fit: fit) {
            heading(model.form.reviewHeading, reviewNote)
        } text: {
            VStack(alignment: .leading, spacing: 0) {
                if model.form.takesLogs { diagnostics(review: true).padding(.bottom, 16) }
                ForEach(model.filledFields) { field in
                    Text(field.title).font(.system(size: 12, weight: .medium))
                        .modifier(PaperNestForeground(role: \.dim)).frame(height: 16)
                    Text(verbatim: model.trimmed(field.id)).lineSpacing(1.5).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6).padding(.bottom, 13)
                        .accessibilityIdentifier("support.review.\(field.id.rawValue)")
                    if field.id != model.filledFields.last?.id {
                        PaperNestFill(role: \.edge).frame(height: 1).padding(.bottom, 12)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 16)
        } bottom: {
            if let failure = model.failure {
                warning(failure, id: "support.failure")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.vertical, 8)
            }
            SupportFooter {
                Button("Edit") { model.edit() }
                    .buttonStyle(.support())
                    .accessibilityIdentifier("support.edit")
                Spacer()
                cancel
                Button("Copy") { model.copy() }
                    .buttonStyle(.support())
                    .accessibilityIdentifier("support.copy")
                Button("Save…") { Task { await model.save() } }
                    .buttonStyle(.support())
                    .accessibilityIdentifier("support.save")
                switch model.destination {
                case .mail:
                    Button("Open in Mail") { model.openInMail() }
                        .buttonStyle(.support(primary: true))
                        .accessibilityIdentifier("support.mail")
                case .page:
                    Button("Copy and Open Website") { model.copyAndOpenPage() }
                        .buttonStyle(.support(primary: true))
                        .accessibilityIdentifier("support.page")
                case nil: EmptyView()
                }
            }
        }
    }

    // MARK: - Close

    @ViewBuilder private var discard: some View {
        heading("Discard this draft?", "Closing the window will remove everything you entered.")
        Spacer(minLength: 0)
        SupportFooter {
            Spacer()
            Button("Keep editing") { model.keepEditing() }
                .buttonStyle(.support())
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("support.keep")
            Button("Discard draft", role: .destructive) {
                model.discard()
                close()
            }
            .buttonStyle(.support(primary: true))
            .accessibilityIdentifier("support.discard")
        }
    }

    @ViewBuilder private func done(_ outcome: SupportFormModel.Outcome) -> some View {
        switch outcome {
        case .openedInMail: heading("Opened in Mail", "Check the draft and send it from your mail app.")
        case .copied:
            if case .page = model.destination {
                heading("Copied", "Paste the text into the form on the website.")
            } else {
                heading("Copied", "The text is on the clipboard.")
            }
        case .saved: heading("Saved", "The text is in the file you chose.")
        }
        Spacer(minLength: 0)
        SupportFooter {
            Spacer()
            Button("Done", action: close)
                .buttonStyle(.support(primary: true))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("support.done")
        }
    }
}

/// A field or box of the design: its fill, a one point edge and the focus ring outside it.
private struct SupportBox: ViewModifier {
    let radius: CGFloat
    let fill: KeyPath<PaperNestPalette, Color>
    var invalid = false
    var focused = false
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        content
            .background { shape.fill(palette[keyPath: fill]).allowsHitTesting(false) }
            .overlay {
                shape.strokeBorder(invalid ? palette.danger : palette.edge, lineWidth: invalid ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: radius + 2.5)
                        .strokeBorder(Color.accentColor.opacity(0.44), lineWidth: 2.5)
                        .padding(-2.5)
                        .allowsHitTesting(false)
                }
            }
    }
}

/// The review asks its window to be as tall as the text, like the design.
private struct SupportReviewPage<Top: View, Content: View, Bottom: View>: View {
    let fit: (CGFloat) -> Void
    @ViewBuilder let top: Top
    @ViewBuilder let text: Content
    @ViewBuilder let bottom: Bottom
    @State private var pageHeight: CGFloat?
    @State private var viewportHeight: CGFloat?
    @State private var textHeight: CGFloat?

    /// The same for any window height, so resizing by hand is left alone.
    private var wanted: CGFloat? {
        guard let pageHeight, let viewportHeight, let textHeight else { return nil }
        return (pageHeight - viewportHeight + textHeight).rounded()
    }

    var body: some View {
        VStack(spacing: 0) {
            top
            ScrollView {
                text.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { textHeight = $0 }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { viewportHeight = $0 }
            bottom
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { pageHeight = $0 }
        .onChange(of: wanted) { _, height in
            if let height { fit(height) }
        }
    }
}

/// A long log would stall a SwiftUI Text, so the preview is a read-only text view.
private struct SupportLogText: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        if let view = scroll.documentView as? NSTextView {
            view.isEditable = false
            view.isRichText = false
            view.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
            view.textContainerInset = NSSize(width: 5, height: 7)
            view.drawsBackground = false
            scroll.drawsBackground = false
            view.setAccessibilityLabel("App logs")
            view.setAccessibilityIdentifier("support.logs.text")
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView, view.string != text else { return }
        view.string = text
    }
}
#endif
#endif
