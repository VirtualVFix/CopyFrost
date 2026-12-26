// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && COPYFROST_TELEMETRY
import AVFoundation
import Combine
import CopyFrostCore
import Foundation

@MainActor
final class DebugPlaybackCounter {
    private var type: PrimaryType?
    private var expiry: Date?
    private var permissionChange: AnyCancellable?
    private weak var consent: DebugUsage?
    private var ticket: DebugUsageTicket?
    private var observation: NSKeyValueObservation?

    init?(row: HistoryRow, usage: DebugUsage) {
        guard usage.collecting else { return nil }
        guard row.primaryType == .music || row.primaryType == .video,
              row.revision != nil, row.isAvailable, !row.isProxy, row.isLive(at: Date()),
              !row.isProtected, row.labels.isEmpty else { return nil }
        type = row.primaryType
        expiry = row.pinned ? nil : row.expiresAt
        consent = usage
        permissionChange = usage.$permissionRevision.dropFirst().sink { [weak self] _ in
            self?.cancel()
            self?.type = nil
            self?.expiry = nil
            self?.consent = nil
        }
    }

    func begin(_ usage: DebugUsage, player: AVPlayer? = nil) {
        cancel()
        guard consent === usage, type != nil, let ticket = DebugUsageTicket(usage) else { return }
        self.ticket = ticket
        observation = player?.observe(\.timeControlStatus, options: [.new]) { [weak self, weak ticket] _, change in
            guard change.newValue == .playing else { return }
            Task { @MainActor [weak self, weak ticket] in
                guard let self, let ticket, self.ticket === ticket else { return }
                self.observe(.playing)
            }
        }
    }

    func observe(_ status: AVPlayer.TimeControlStatus) {
        guard status == .playing, let type, let ticket else { return }
        cancel()
        guard expiry.map({ $0 >= Date() }) ?? true else { return }
        ticket.countPlayback(type)
    }

    func cancel() {
        observation?.invalidate()
        observation = nil
        ticket = nil
    }
}
#endif
