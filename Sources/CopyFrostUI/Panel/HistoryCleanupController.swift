// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import SwiftUI

/// Decides when the Clean Up History pane may hold records. Excerpts exist only while the pane is on screen,
/// History is neither locked nor masked, and the open authorization that produced them still stands.
@MainActor
public final class HistoryCleanupController: ObservableObject {
    public struct Host {
        /// nil before the database opens.
        public var store: @MainActor () -> ClipStore?
        /// nil while History is locked or masked. The ticket must fail as soon as that changes.
        public var permission: @MainActor () -> (@Sendable () -> Bool)?
        public var settings: @MainActor () -> AppSettings
        public var gate: any AuthGating
        /// A deletion can be refused for a reason that does not hide the records, such as an open edit.
        public var allowsDeletion: @MainActor () -> Bool
        public var willDelete: @MainActor () -> Void
        public var willShow: @MainActor () -> Void
        public var didClose: @MainActor () -> Void
        public var onCommitted: @MainActor (HistoryCleanupReceipt) -> Void

        public init(store: @escaping @MainActor () -> ClipStore?,
                    permission: @escaping @MainActor () -> (@Sendable () -> Bool)?,
                    settings: @escaping @MainActor () -> AppSettings, gate: any AuthGating,
                    allowsDeletion: @escaping @MainActor () -> Bool = { true },
                    willDelete: @escaping @MainActor () -> Void = {},
                    willShow: @escaping @MainActor () -> Void = {}, didClose: @escaping @MainActor () -> Void = {},
                    onCommitted: @escaping @MainActor (HistoryCleanupReceipt) -> Void = { _ in }) {
            self.store = store
            self.permission = permission
            self.settings = settings
            self.gate = gate
            self.allowsDeletion = allowsDeletion
            self.willDelete = willDelete
            self.willShow = willShow
            self.didClose = didClose
            self.onCommitted = onCommitted
        }
    }

    enum Phase: Equatable {
        /// Locked, masked or not on screen.
        case closed
        case authorizing
        /// Reviewing needs the user's authentication first.
        case refused
        case open
    }

    @Published private(set) var phase = Phase.closed
    private(set) var model: HistoryCleanupModel?
    private(set) var isPresented = false
    private var windowIsOpen = true
    private let host: Host
    private let lifetime = ContentLifetime()

    public init(host: Host) {
        self.host = host
    }

    public var isOpen: Bool { model != nil }

    /// The recording check must keep running for a masked pane too. Stopping it would end the masking.
    public var isOnScreen: Bool { isPresented && windowIsOpen }

    func appear() async {
        isPresented = true
        await open()
    }

    func disappear() {
        isPresented = false
        leave()
    }

    /// Settings keeps its views when its window closes, so the pane does not disappear on its own.
    public func windowOpened() {
        windowIsOpen = true
        guard isPresented, phase == .closed else { return }
        Task { await open() }
    }

    public func windowClosed() {
        windowIsOpen = false
        leave()
    }

    private func leave() {
        let wasOpen = isOpen
        close()
        if !wasOpen { host.didClose() }
    }

    /// Lock or masking: drop every loaded record at once.
    public func close() {
        lifetime.invalidate()
        let wasOpen = model != nil
        model?.close()
        model = nil
        if phase != .closed { phase = .closed }
        if wasOpen { host.didClose() }
    }

    /// History was unlocked or shown again elsewhere. Never raise an authentication prompt from here.
    public func protectionEnded() {
        guard isOnScreen, phase == .closed else { return }
        Task { await open(prompting: false) }
    }

    /// The user asked to review History. This is the only retry that may prompt again.
    public func unlock() {
        guard isOnScreen, phase == .refused else { return }
        Task { await open() }
    }

    public func settingsChanged() {
        model?.refresh()
    }

    func open(prompting: Bool = true, draft: CleanupDraft = CleanupDraft()) async {
        guard isOnScreen, model == nil, phase != .authorizing, host.permission() != nil else { return }
        lifetime.invalidate()
        let policy = host.settings()
        guard prompting || !HistoryCleanupAccess.open.requiresAuthentication(policy) else {
            phase = .refused
            return
        }
        let current = lifetime.ticket()
        phase = .authorizing
        let allowed = await authorize(.open, policy: policy, ifCurrent: current)
        guard current() else { return }
        guard allowed, let store = host.store() else {
            phase = host.permission() == nil ? .closed : .refused
            return
        }
        host.willShow()
        // Starting the recording check can mask History right away.
        guard current(), let permitted = host.permission() else {
            if current() { close() }
            host.didClose()
            return
        }
        model = HistoryCleanupModel(
            store: store, draft: draft, ifCurrent: { current() && permitted() },
            authorize: { [weak self] review in
                guard let self, self.host.allowsDeletion() else { return false }
                guard await self.authorize(.delete(includesProtected: review.protectedCount > 0),
                                           policy: self.host.settings(), ifCurrent: { current() && permitted() }),
                      self.host.allowsDeletion() else { return false }
                self.host.willDelete()
                return true
            },
            onCommitted: host.onCommitted,
            onRevoked: { [weak self] draft in self?.revoked(draft) }
        )
        phase = .open
    }

    private func authorize(_ action: HistoryCleanupAccess, policy: AppSettings,
                           ifCurrent: @escaping @Sendable () -> Bool) async -> Bool {
        await action.authorize(settings: policy, gate: host.gate) {
            ifCurrent() && host.permission() != nil && host.settings() == policy
        }
    }

    /// The session changed under an open pane. Without a prompt the same filters can continue.
    private func revoked(_ draft: CleanupDraft) {
        close()
        guard isOnScreen else { return }
        Task { await open(prompting: false, draft: draft) }
    }
}
