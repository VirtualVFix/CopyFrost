// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

/// One status shared by all menu bar presets. Transient activity can temporarily
/// decorate the icon without changing the underlying lock, pause or notice state.
public enum MenuBarIconState: Equatable, Sendable {
    case idle
    case paused, recording, masked
    case capturing
    case locked           // the app is locked (feature-05); a lock badge
    case syncBusy         // CloudKit pushing (feature-12 stub; never set in v1)
    case updateAvailable  // an update is waiting (ui-10 stub; never set in v1)
    case noticeAdvisory   // ui-12: a suppressible info notice (e.g. an oversized image)
    case noticePermission // ui-12: an action-needed notice (capture failed / folder access lost)

    /// Precedence when several signals are true at once, highest first:
    /// locked beats everything (the user must see the lock even mid-capture),
    /// capturing beats the rest. An action-needed
    /// notice sits above a passive sync; a passive advisory sits below sync but above the
    /// update sparkle. Pure -> the table test pins every combination.
    public static func resolve(
        paused: Bool,
        locked: Bool,
        capturing: Bool,
        syncBusy: Bool,
        updateAvailable: Bool,
        notice: NoticeSeverity? = nil,
        recording: Bool = false,
        masked: Bool = false
    ) -> MenuBarIconState {
        if locked { return .locked }
        if capturing { return .capturing }
        if notice == .permission { return .noticePermission }
        if syncBusy { return .syncBusy }
        if notice == .advisory { return .noticeAdvisory }
        if paused { return .paused }
        if recording { return .recording }
        if masked { return .masked }
        if updateAvailable { return .updateAvailable }
        return .idle
    }

    /// Status names are independent of counts, notice bodies, sources and item types.
    var spokenStatus: String? {
        switch self {
        case .idle: nil
        case .paused: String(localized: "Capture paused")
        case .recording: String(localized: "Screen recording detected")
        case .masked: String(localized: "Records masked")
        case .capturing: String(localized: "status.captured", defaultValue: "Captured", comment: "What the menu bar icon just did, for VoiceOver")
        case .locked: String(localized: "History locked")
        case .syncBusy: String(localized: "Syncing")
        case .updateAvailable: String(localized: "What’s New available")
        case .noticeAdvisory: String(localized: "Notice")
        case .noticePermission: String(localized: "Action needed")
        }
    }

    /// Clipboard symbol and badge specifications used by the shared renderer.
    public var symbol: (base: String, badge: BadgeSpec?) {
        switch self {
        case .idle:             return ("doc.on.clipboard", nil)
        case .paused:           return ("doc.on.clipboard", BadgeSpec(symbol: "pause.fill", corner: .bottomTrailing, tint: .neutral))
        case .recording:        return ("doc.on.clipboard", BadgeSpec(symbol: "circle.fill", corner: .topTrailing, tint: .permission))
        case .masked:           return ("doc.on.clipboard", BadgeSpec(symbol: "eye.slash.fill", corner: .bottomTrailing, tint: .neutral))
        case .capturing:        return ("doc.on.clipboard.fill", BadgeSpec(symbol: "circle.fill", corner: .topTrailing, tint: .capturing))
        case .locked:           return ("doc.on.clipboard", BadgeSpec(symbol: "lock.fill", corner: .bottomTrailing, tint: .neutral))
        case .syncBusy:         return ("doc.on.clipboard", BadgeSpec(symbol: "arrow.triangle.2.circlepath", corner: .bottomTrailing, tint: .accent))
        case .updateAvailable:  return ("doc.on.clipboard", BadgeSpec(symbol: "sparkle", corner: .topTrailing, tint: .update))
        case .noticeAdvisory:   return ("doc.on.clipboard", BadgeSpec(symbol: "exclamationmark.circle.fill", corner: .topTrailing, tint: .advisory))
        case .noticePermission: return ("doc.on.clipboard", BadgeSpec(symbol: "exclamationmark.triangle.fill", corner: .topTrailing, tint: .permission))
        }
    }
}

/// Badge metadata. The renderer positions each mark for the selected preset.
public struct BadgeSpec: Equatable, Sendable {
    public enum Corner: Equatable, Sendable { case topTrailing, bottomTrailing }
    public enum Tint: Equatable, Sendable { case capturing, neutral, accent, update, advisory, permission }
    public let symbol: String
    public let corner: Corner
    public let tint: Tint

    public init(symbol: String, corner: Corner, tint: Tint) {
        self.symbol = symbol
        self.corner = corner
        self.tint = tint
    }
}
