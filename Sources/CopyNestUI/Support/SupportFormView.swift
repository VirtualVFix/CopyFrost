// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI

private struct SupportHeading<Badge: View>: View {
    let symbol: String
    let tint: UInt32
    let title: String
    let detail: String
    var compact = false
    @ViewBuilder let badge: Badge

    var body: some View {
        HStack(spacing: 14) {
            TransformTile(symbol: symbol, tint: Color(.sRGB, red: Double(tint >> 16 & 255) / 255,
                                                      green: Double(tint >> 8 & 255) / 255, blue: Double(tint & 255) / 255),
                          size: 38)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .bold)).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("support.heading")
                Text(detail).font(.system(size: 12.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("support.note")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            badge
        }
        .padding(.horizontal, 20).padding(.vertical, compact ? 14 : 20)
    }
}

private struct SupportFooter<Buttons: View>: View {
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 9) { buttons }.padding(.horizontal, 20).padding(.vertical, 12)
        }
    }
}

/// A Help entry whose page has no address yet.
struct ComingSoonView: View {
    let page: HelpPage
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SupportHeading(symbol: page.symbol, tint: 0x387ED5, title: "Link coming soon", detail: page.detail) {}
            SupportFooter {
                Spacer()
                Button("Done", action: close)
                    .buttonStyle(ReviewButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("support.done")
            }
        }
        .frame(width: 510)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(PlateWindow())
        .background(ProtectedWindowAttachment())
    }
}

struct SupportFormView: View {
    @ObservedObject var model: SupportFormModel
    let close: () -> Void
    @FocusState private var focus: SupportField.Key?
    @State private var showsLog = false

    static func width(_ form: SupportForm) -> CGFloat { form.takesLogs ? 548 : 510 }

    /// Height that shows a whole form. A small screen scrolls the middle part instead.
    static func height(_ form: SupportForm, phase: SupportFormModel.Phase) -> CGFloat {
        switch phase {
        case .discard, .done: 142
        case .edit, .review: form.takesLogs ? 690 : form.fields.count > 2 ? 464 : 408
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
        .modifier(PlateWindow())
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

    private func heading(_ title: String, _ detail: String) -> some View {
        SupportHeading(symbol: model.form.symbol, tint: model.form.tint, title: title, detail: detail,
                       compact: model.form.takesLogs) {
            #if DEBUG
            if model.form.isFlagged { DebugPreviewBadge() }
            #endif
        }
    }

    private var cancel: some View {
        Button("Cancel", action: close)
            .buttonStyle(ReviewButtonStyle())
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
                    Text(model.form.footnote).font(.system(size: 11.5)).foregroundStyle(.secondary)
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
                .buttonStyle(ReviewButtonStyle(primary: true))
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
        let shape = RoundedRectangle(cornerRadius: 7)
        return VStack(alignment: .leading, spacing: 5) {
            Text(field.title).fontWeight(.medium).accessibilityHidden(true)
            Group {
                if field.lines == 1 {
                    TextField("", text: text)
                        .textFieldStyle(.plain)
                        .labelsHidden()
                        .mutedPlaceholder(Text(field.placeholder), shown: text.wrappedValue.isEmpty)
                        .padding(.horizontal, 9).frame(height: 31)
                } else {
                    TextEditor(text: text)
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 4).padding(.vertical, 7)
                        .mutedPlaceholder(Text(field.placeholder), shown: text.wrappedValue.isEmpty,
                                          alignment: .topLeading,
                                          insets: EdgeInsets(top: 7, leading: 9, bottom: 7, trailing: 9), lines: nil)
                        .frame(minHeight: max(54, CGFloat(field.lines) * 17 + 14), maxHeight: .infinity)
                        .onKeyPress(keys: [.tab, "\u{19}"]) { press in
                            moveFocus(press.modifiers.contains(.shift) ? -1 : 1)
                            return .handled
                        }
                }
            }
            .focused($focus, equals: field.id)
            .background(Color(nsColor: .textBackgroundColor), in: shape)
            .overlay {
                shape.strokeBorder(invalid ? Color.red : focus == field.id ? Color.accentColor : Color.primary.opacity(0.16),
                                   lineWidth: invalid || focus == field.id ? 2 : 1)
                    .allowsHitTesting(false)
            }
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
        VStack(alignment: .leading, spacing: 7) {
            Text("App and system").fontWeight(.semibold)
            Text(verbatim: model.environment.line).foregroundStyle(.secondary).textSelection(.enabled)
                .accessibilityIdentifier("support.environment")
            Divider()
            if review {
                Text(model.log?.summary ?? "App logs not attached").foregroundStyle(.secondary)
                    .accessibilityIdentifier("support.logs.summary")
            } else {
                HStack {
                    Text("Attach app logs").accessibilityHidden(true)
                    Spacer()
                    Toggle("Attach app logs", isOn: Binding(get: { model.logsRequested }, set: { on in
                        Task { await model.setLogs(on) }
                    }))
                    .toggleStyle(.switch).controlSize(.mini).labelsHidden()
                    .accessibilityIdentifier("support.logs")
                }
                if model.logsFailed {
                    warning("App logs are unavailable. Unlock CopyFrost or turn off masking, then try again.",
                            id: "support.logs.failure")
                }
            }
            if let log = model.log {
                DisclosureGroup("Preview app logs", isExpanded: review ? .constant(true) : $showsLog) {
                    SupportLogText(text: log.text).frame(height: 132)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .accessibilityIdentifier("support.logs.preview")
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.14)).allowsHitTesting(false)
        }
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

    @ViewBuilder private var review: some View {
        heading(model.form.reviewHeading, reviewNote)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if model.form.takesLogs { diagnostics(review: true) }
                ForEach(model.filledFields) { field in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(field.title).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        Text(verbatim: model.trimmed(field.id)).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("support.review.\(field.id.rawValue)")
                    }
                    if field.id != model.filledFields.last?.id { Divider() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 16)
        }
        if let failure = model.failure {
            warning(failure, id: "support.failure")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 8)
        }
        SupportFooter {
            Button("Edit") { model.edit() }
                .buttonStyle(ReviewButtonStyle())
                .accessibilityIdentifier("support.edit")
            Spacer()
            cancel
            Button("Copy") { model.copy() }
                .buttonStyle(ReviewButtonStyle())
                .accessibilityIdentifier("support.copy")
            Button("Save…") { Task { await model.save() } }
                .buttonStyle(ReviewButtonStyle())
                .accessibilityIdentifier("support.save")
            switch model.destination {
            case .mail:
                Button("Open in Mail") { model.openInMail() }
                    .buttonStyle(ReviewButtonStyle(primary: true))
                    .accessibilityIdentifier("support.mail")
            case .page:
                Button("Copy and Open Website") { model.copyAndOpenPage() }
                    .buttonStyle(ReviewButtonStyle(primary: true))
                    .accessibilityIdentifier("support.page")
            case nil: EmptyView()
            }
        }
    }

    // MARK: - Close

    @ViewBuilder private var discard: some View {
        heading("Discard this draft?", "Closing the window will remove everything you entered.")
        Spacer(minLength: 0)
        SupportFooter {
            Spacer()
            Button("Discard draft", role: .destructive) {
                model.discard()
                close()
            }
            .buttonStyle(ReviewButtonStyle(primary: true))
            .accessibilityIdentifier("support.discard")
            Button("Keep editing") { model.keepEditing() }
                .buttonStyle(ReviewButtonStyle())
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("support.keep")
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
                .buttonStyle(ReviewButtonStyle(primary: true))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("support.done")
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
