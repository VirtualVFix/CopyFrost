// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && COPYFROST_TELEMETRY
import Combine

/// A pending action cannot move into a later consent or unlock session.
@MainActor
public final class DebugUsageTicket {
    private let usage: DebugUsage
    private var valid = true
    private let revision: UInt64
    private var updates: AnyCancellable?

    public init?(_ usage: DebugUsage) {
        guard usage.enabled, !usage.locked else { return nil }
        self.usage = usage
        self.revision = usage.permissionRevision
        updates = usage.$enabled.combineLatest(usage.$locked).dropFirst().sink { [weak self] state in
            if !state.0 || state.1 { self?.valid = false }
        }
    }

    func countCopy(_ type: PrimaryType) {
        guard consume() else { return }
        usage.countCopy(type)
    }

    public func countPlayback(_ type: PrimaryType) {
        guard type == .video || type == .music, consume() else { return }
        usage.count(.media, category: type)
    }

    private func consume() -> Bool {
        guard valid, usage.collecting, usage.permissionRevision == revision, !Task.isCancelled else { return false }
        valid = false
        updates = nil
        return true
    }
}
#endif
