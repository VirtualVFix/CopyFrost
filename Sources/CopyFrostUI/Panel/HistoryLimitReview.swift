// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CopyFrostCore
import SwiftUI

struct HistoryLimitReviewView: View {
    let summary: HistoryLimitSummary
    let answer: @MainActor (Bool) -> Void
    @FocusState private var cancelFocused: Bool
    @FocusState private var applyFocused: Bool

    var body: some View {
        ReviewSheet(title: summary.title, symbol: "clock.arrow.circlepath",
                    tint: Color(red: 216/255, green: 129/255, blue: 34/255)) {
            Text(summary.note).reviewNote()
            ReviewImpact(removed: summary.removed, kept: summary.unpinnedKept + summary.pinned)
            ReviewFacts(facts: summary.facts)
            ReviewRecordList(title: String(localized: "Records to remove"), count: summary.lines.count) { summary.lines[$0] }
            Text("Original files and your clipboard stay unchanged. Removal cannot be undone.")
                .reviewNote(\.danger)
        } actions: {
            Button("Cancel") { answer(false) }
                .buttonStyle(ReviewButtonStyle(minWidth: 76))
                .keyboardShortcut(.cancelAction)
                .focused($cancelFocused)
                .safeChoiceRing(!applyFocused)
                .accessibilityIdentifier("limit.cancel")
            Spacer()
            Button("Apply and remove \(summary.removed)", role: .destructive) { answer(true) }
                .buttonStyle(ReviewButtonStyle(primary: true))
                .focused($applyFocused)
                .accessibilityIdentifier("limit.apply")
        }
        .background(ProtectedWindowAttachment())
        .onAppear { cancelFocused = true }
        .onKeyPress(.return) { .handled }
        // The sheet is its own window, so no root hands it the chosen appearance.
        .paperNestAppearance(CopyFrostAppearance.shared.selected ?? .system)
    }
}

/// The limit review as a sheet on Settings or Setup. Only an explicit confirmation answers true.
@MainActor
public final class HistoryLimitReview {
    private var window: NSWindow?
    private var pending: CheckedContinuation<Bool, Never>?

    public init() {}

    public func ask(_ plan: ClipStore.CapacityPlan, saved: Int, needsAuthentication: Bool,
                    on parent: NSWindow?) async -> Bool {
        guard pending == nil, plan.removalCount > 0 else { return false }
        let summary = HistoryLimitSummary(plan, saved: saved, needsAuthentication: needsAuthentication)
        return await withCheckedContinuation { continuation in
            pending = continuation
            let view = HistoryLimitReviewView(summary: summary) { [weak self] in self?.finish($0) }
            let sheet = NSWindow(contentViewController: NSHostingController(rootView: view))
            sheet.styleMask = [.titled]
            sheet.isReleasedWhenClosed = false
            // AppKit otherwise refuses Quit behind the sheet without asking the app.
            sheet.preventsApplicationTerminationWhenModal = false
            sheet.setAccessibilityIdentifier("limit.review")
            window = sheet
            CopyFrostAppearance.prepare(sheet)
            if let parent, parent.isVisible {
                parent.beginSheet(sheet) { [weak self] _ in self?.finish(false) }
            } else {
                sheet.center()
                sheet.makeKeyAndOrderFront(nil)
            }
        }
    }

    public enum Answer: Equatable, Sendable {
        case confirmed, cancelled
        /// The user applied a review that no longer matches the app's state.
        case stale
    }

    /// True for the question and any authentication around it. Nothing is removed yet, so Quit and other
    /// History changes can go ahead.
    public private(set) var isOpen = false

    /// History that opens locked authenticates before the list appears, as Clean Up History does, and not
    /// again on Apply. Otherwise only protected records ask, after Apply.
    public func confirm(_ plan: ClipStore.CapacityPlan, saved: Int, settings: AppSettings, gate: any AuthGating,
                        on parent: NSWindow?, ifCurrent: @MainActor () -> Bool) async -> Answer {
        guard !isOpen else { return .cancelled }
        isOpen = true
        defer { isOpen = false }
        let opening = HistoryCleanupAccess.open
        let opensLocked = opening.requiresAuthentication(settings)
        if opensLocked {
            let authorized = await opening.authorize(settings: settings, gate: gate, ifCurrent: ifCurrent)
            guard ifCurrent() else { return .stale }
            guard authorized else { return .cancelled }
        }
        let removal = HistoryCleanupAccess.delete(includesProtected: plan.includesProtected)
        let asksOnApply = !opensLocked && removal.requiresAuthentication(settings)
        guard await ask(plan, saved: saved, needsAuthentication: asksOnApply, on: parent) else { return .cancelled }
        var authorized = true
        if asksOnApply {
            authorized = await removal.authorize(settings: settings, gate: gate, ifCurrent: ifCurrent)
        }
        guard ifCurrent() else { return .stale }
        return authorized ? .confirmed : .cancelled
    }

    /// Lock, masking and Quit answer for the user: nothing is removed.
    public func dismiss() { finish(false) }

    private func finish(_ confirmed: Bool) {
        guard let continuation = pending else { return }
        pending = nil
        if let window {
            window.sheetParent?.endSheet(window)
            window.orderOut(nil)
            window.contentViewController = nil
        }
        window = nil
        continuation.resume(returning: confirmed)
    }
}

/// What the app says after the new limit is applied.
public func historyLimitReceipt(_ plan: ClipStore.CapacityPlan) -> String {
    HistoryLimitSummary(plan, saved: plan.limit, needsAuthentication: false).receipt
}

/// The receipt describes one applied limit. A later limit, from any place, ends it.
public func historyLimitReceipt(_ receipt: String?, from old: AppSettings, to new: AppSettings) -> String? {
    old.maxItems == new.maxItems ? receipt : nil
}
#endif
