// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CopyFrostCore
import SwiftUI

/// The shared look of the removal dialogs: a centered header, the facts, and Cancel away from the action.
struct ReviewSheet<Content: View, Actions: View>: View {
    static var width: CGFloat { 450 }

    let title: String
    let symbol: String?
    let tint: Color
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            summary
            if Actions.self != EmptyView.self {
                ReviewFooter { actions }
            }
        }
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .background { PaperNestFill(role: \.plate) }
        // Without this, an identifier on the dialog replaces the ones of its buttons.
        .accessibilityElement(children: .contain)
    }

    private var summary: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                if let symbol {
                    ReviewTile(symbol: symbol, tint: tint)
                }
                Text(title)
                    .font(.system(size: 18, weight: .semibold))
                    .tracking(-0.35)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.top, 20)
            .padding(.bottom, 9)
            VStack(alignment: .leading, spacing: 12) { content }
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 21)
        .padding(.bottom, 19)
    }
}

/// The icon over a dialog headline.
struct ReviewTile: View {
    let symbol: String
    let tint: Color
    var font = Font.system(size: 22, weight: .medium)

    /// The receipt's mark in the design: a white disc with a dark tick.
    private var disc: Bool { symbol == "checkmark.circle.fill" }

    var body: some View {
        Image(systemName: symbol)
            .font(disc ? .system(size: 15.5, weight: .semibold) : font)
            .symbolRenderingMode(disc ? .palette : .monochrome)
            .foregroundStyle(disc ? Color(red: 30/255, green: 30/255, blue: 34/255) : .white, .white)
            .frame(width: 44, height: 44)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The button bar under a line, shared by the removal dialogs and the File saved panel.
struct ReviewFooter<Actions: View>: View {
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            PaperNestFill(role: \.edge).frame(height: 1)
            HStack(spacing: 10) { actions }
                .padding(.horizontal, 19)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity)
                .background { PaperNestFill(role: \.chrome).opacity(0.66) }
        }
    }
}

extension View {
    /// The design rings the button that Escape answers. The ring is drawn, so it also shows without keyboard
    /// navigation, and it goes away when another button of the dialog takes the focus.
    func safeChoiceRing(_ shown: Bool = true) -> some View {
        overlay {
            if shown {
                RoundedRectangle(cornerRadius: 11)
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2.5)
                    .padding(-4.5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    /// A sentence of a removal dialog: the text under the title, or the red last line.
    func reviewNote(_ role: KeyPath<PaperNestPalette, Color> = \.dim) -> some View {
        font(.system(size: 12.5))
            .lineSpacing(3.5)
            .padding(.vertical, 2)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .modifier(PaperNestForeground(role: role))
    }
}

struct ReviewImpact: View {
    let removed: Int
    let kept: Int

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                figure(removed, String(localized: "to delete", comment: "Follows the large number of items"))
                Spacer()
                figure(kept, String(localized: "to keep", comment: "Follows the large number of items"))
            }
            GeometryReader { bar in
                Rectangle().fill(Color.accentColor)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Color(red: 223/255, green: 82/255, blue: 72/255))
                            .frame(width: bar.size.width * Double(removed) / Double(max(1, removed + kept)))
                    }
                    .clipShape(Capsule())
            }
            .frame(height: 6)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 14).padding(.vertical, 13.5)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
    }

    private func figure(_ count: Int, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(count.formatted()).font(.system(size: 20, weight: .semibold)).monospacedDigit()
            Text(label).font(.system(size: 12))
        }
        .accessibilityElement(children: .combine)
    }
}

struct ReviewFacts: View {
    let facts: [ReviewFact]

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 11) {
            // Two translated labels can be equal, so they don't identify a row.
            ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
                GridRow {
                    Text(fact.label).foregroundStyle(.secondary)
                    Text(verbatim: fact.value).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .font(.system(size: 12.5))
        .lineSpacing(3)
        .padding(.horizontal, 13).padding(.vertical, 14.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsSurface(radius: 8))
    }
}

struct RecordPager: View {
    private enum Move: Hashable { case first, previous, next, last }

    let page: RecordPage
    let show: (Int) -> Void
    @FocusState private var focus: Move?

    var body: some View {
        if page.isPaged {
            HStack(spacing: 6) {
                Text(page.label).monospacedDigit()
                    .accessibilityAddTraits(.updatesFrequently)
                Spacer(minLength: 6)
                button(.first, "«", String(localized: "First page"), 0)
                button(.previous, "‹", String(localized: "Previous page"), page.index - 1)
                button(.next, "›", String(localized: "Next page"), page.index + 1)
                button(.last, "»", String(localized: "Last page"), page.last)
            }
            .font(.system(size: 12))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Record pages")
        }
    }

    private func button(_ move: Move, _ title: String, _ label: String, _ target: Int) -> some View {
        Button(title) {
            show(target)
            // The first and last page disable two of the buttons. Keep the keyboard in the pager.
            if target <= 0, move != .next { focus = .next }
            else if target >= page.last, move != .previous { focus = .previous }
            else { focus = move }
        }
        .buttonStyle(ReviewButtonStyle(compact: true, width: 28))
        .focused($focus, equals: move)
        .disabled(target == page.index || !(0...page.last).contains(target))
        .accessibilityLabel(label)
        .accessibilityIdentifier("pages.\(move)")
    }
}

/// The exact records a dialog is about, 50 at a time.
struct ReviewRecordList: View {
    let title: String
    let count: Int
    let line: (Int) -> ReviewLine
    @State private var expanded: Bool
    @State private var requested = 0
    @FocusState private var listFocused: Bool

    init(title: String, count: Int, line: @escaping (Int) -> ReviewLine) {
        self.title = title
        self.count = count
        self.line = line
        _expanded = State(initialValue: count <= 3)
    }

    var body: some View {
        let page = RecordPage(requested, count: count)
        VStack(alignment: .leading, spacing: 0) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 4) {
                    Image(systemName: expanded ? "arrowtriangle.down.fill" : "arrowtriangle.right.fill")
                        .font(.system(size: 8))
                        .frame(width: 9)
                        .accessibilityHidden(true)
                    Text(verbatim: "\(title) (\(count.formatted()))").fontWeight(.medium)
                }
                .padding(.vertical, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .modifier(PaperNestForeground(role: \.link))
            .accessibilityValue(expanded ? String(localized: "Expanded") : String(localized: "Collapsed"))
            .accessibilityIdentifier("review.records")
            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    ViewThatFits(in: .vertical) {
                        rows(page)
                        ScrollView { rows(page) }
                    }
                    .frame(maxHeight: 141)
                    .id(page.index)
                    .overlay(alignment: .top) { Divider() }
                    .overlay(alignment: .bottom) { Divider() }
                    .focusable()
                    .focused($listFocused)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(title)
                    RecordPager(page: page) { requested = $0 }
                }
                .padding(.top, 3)
            }
        }
        .font(.system(size: 12))
    }

    private func rows(_ page: RecordPage) -> some View {
        let lines = page.range.map(line)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(lines) { line in
                if line.id != lines.first?.id { Divider() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: line.title).fontWeight(.medium).lineLimit(2)
                    if !line.detail.isEmpty {
                        Text(verbatim: line.detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
                            .accessibilityLabel(Text(verbatim: line.exact ?? line.detail))
                    }
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(Text(verbatim: line.exact ?? ""))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct CleanupDialogView: View {
    private enum Focus: Hashable { case cancel, delete, done }

    @ObservedObject var model: HistoryCleanupModel
    let historyFull: Bool
    let savesCopies: Bool
    @FocusState private var focus: Focus?

    var body: some View {
        Group {
            switch model.dialog {
            case .review: if let review = model.review { confirmation(review) }
            case .protected: if let review = model.review { protectedConfirmation(review) }
            case .removing: if let review = model.review { progress(review.records.count) }
            case .receipt: if let receipt = model.receipt { finished(receipt) }
            case nil: Color.clear.frame(width: ReviewSheet<EmptyView, EmptyView>.width, height: 120)
            }
        }
        .background(ProtectedWindowAttachment())
        .interactiveDismissDisabled()
        .onChange(of: model.dialog, initial: true) { _, dialog in
            focus = dialog == .receipt ? .done : .cancel
        }
        // Return must never delete. The destructive button needs a click or the space bar.
        .onKeyPress(.return) { model.dialog == .receipt ? .ignored : .handled }
    }

    private var cancel: some View {
        Button("Cancel") { model.cancelReview() }
            .buttonStyle(ReviewButtonStyle(minWidth: 76))
            .keyboardShortcut(.cancelAction)
            .focused($focus, equals: .cancel)
            .safeChoiceRing(focus != .delete)
            .disabled(model.busy)
            .accessibilityIdentifier("cleanup.cancelReview")
    }

    private func delete(_ count: Int) -> some View {
        let title = count == 1 ? String(localized: "Delete 1 item") : String(localized: "Delete \(count) items")
        return Button(title, role: .destructive) {
            Task { await model.commit() }
        }
        .buttonStyle(ReviewButtonStyle(primary: true, minWidth: 76))
        .focused($focus, equals: .delete)
        .disabled(!model.canCommit)
        .accessibilityIdentifier("cleanup.delete")
    }

    @ViewBuilder private var message: some View {
        if let message = model.message {
            Text(message).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("cleanup.reviewMessage")
        }
    }

    private func confirmation(_ review: HistoryCleanupReview) -> some View {
        let count = review.records.count
        return ReviewSheet(title: CleanupText.reviewTitle(review, unpinned: model.reviewsUnpinned), symbol: "trash",
                           tint: Color(red: 219/255, green: 65/255, blue: 64/255)) {
            Text(CleanupText.reviewNote(unpinned: model.reviewsUnpinned)).reviewNote()
            if count >= HistoryCleanupModel.progressThreshold {
                ReviewImpact(removed: count, kept: review.total - count)
            }
            ReviewFacts(facts: CleanupText.facts(review)).padding(.top, 2)
            ReviewRecordList(title: String(localized: "Selected records"), count: count) { index in
                let record = review.records[index]
                return ReviewLine(id: record.id, title: CleanupText.title(record), detail: CleanupText.detail(record),
                                  exact: CleanupText.detail(record, exact: true))
            }
            .padding(.top, 2)
            Text(CleanupText.warning(review)).reviewNote(\.danger).fontWeight(.medium)
            message
        } actions: {
            cancel
            Spacer()
            if review.protectedCount > 0 {
                Button("Review protected items…") { model.reviewProtected() }
                    .buttonStyle(ReviewButtonStyle(primary: true, minWidth: 76))
                    .focused($focus, equals: .delete)
                    .disabled(model.busy)
                    .accessibilityIdentifier("cleanup.reviewProtected")
            } else {
                delete(count)
            }
        }
        .accessibilityIdentifier("cleanup.dialog.review")
    }

    private func protectedConfirmation(_ review: HistoryCleanupReview) -> some View {
        ReviewSheet(title: String(localized: "Delete protected records?"), symbol: nil, tint: .red) {
            Text(CleanupText.protectedNote(review.protectedCount)).reviewNote()
            message
        } actions: {
            cancel
            Spacer()
            delete(review.records.count)
        }
        .accessibilityIdentifier("cleanup.dialog.protected")
    }

    private func progress(_ count: Int) -> some View {
        let title = count == 1 ? String(localized: "Removing 1 item…") : String(localized: "Removing \(count) items…")
        return ReviewSheet(title: title, symbol: nil, tint: .red) {
            ProgressView().progressViewStyle(.linear)
                .accessibilityLabel("Removing History records")
            Text("Original files and your current clipboard stay unchanged.").reviewNote()
        } actions: {}
        .accessibilityIdentifier("cleanup.dialog.removing")
    }

    private var savingNote: String {
        if historyFull { return String(localized: "Not enough storage. Saving is paused.") }
        return savesCopies ? String(localized: "New copies are saved automatically.")
            : String(localized: "Saving new copies stays paused.")
    }

    private func finished(_ receipt: HistoryCleanupReceipt) -> some View {
        let removed = receipt.removedIDs.count, remaining = receipt.remainingCount
        let title = removed == 1 ? String(localized: "1 item removed") : String(localized: "\(removed) items removed")
        let left = remaining == 1
            ? String(localized: "1 item left in History. No original files were deleted.")
            : String(localized: "\(remaining) items left in History. No original files were deleted.")
        return ReviewSheet(title: title, symbol: "checkmark.circle.fill",
                           tint: Color(red: 39/255, green: 151/255, blue: 80/255)) {
            VStack(spacing: 0) {
                Text(left).reviewNote()
                Text(savingNote).reviewNote()
            }
        } actions: {
            Spacer()
            Button("Done") { model.finish() }
                .buttonStyle(ReviewButtonStyle(primary: true, minWidth: 76))
                .keyboardShortcut(.cancelAction)
                .focused($focus, equals: .done)
                .safeChoiceRing()
                .accessibilityIdentifier("cleanup.done")
        }
        .accessibilityIdentifier("cleanup.dialog.done")
    }
}
#endif
