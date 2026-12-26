// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The app's own recheck before a record leaves History. `PasteCoordinator` checks the target app and the
/// clipboard, and the record's selection has its own ticket.
public struct DeliveryCheck: Equatable, Sendable {
    /// What the approval was given for. A change in any of it, also back and forth, ends the approval.
    public struct Context: Equatable, Sendable {
        var history: UInt64
        var transforms: TransformConfig
        var autoPaste: Bool
        var requiresAuthentication: Bool

        public init(history: UInt64, transforms: TransformConfig, autoPaste: Bool, requiresAuthentication: Bool) {
            self.history = history
            self.transforms = transforms
            self.autoPaste = autoPaste
            self.requiresAuthentication = requiresAuthentication
        }
    }

    /// Reasons that refuse a delivery whatever was approved.
    public enum Block: CaseIterable, Sendable {
        case sessionEnded, historyReplaced, panelReplaced, panelLocked, panelMasked, recordingMasked, editing
    }

    let approved: Context

    public init(approved: Context) { self.approved = approved }

    public func allows(_ now: Context, blocks: Set<Block>) -> Bool {
        blocks.isEmpty && now == approved
    }

    /// The stored row still is the one the user chose, readable and not expired.
    public static func allows(_ row: HistoryRow, revision: UUID, protected: Bool, at now: Date) -> Bool {
        row.revision == revision && row.isAvailable && row.isProtected == protected && row.isLive(at: now)
    }
}
