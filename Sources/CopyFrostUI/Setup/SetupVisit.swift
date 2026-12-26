// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

/// How an open guide goes away. Only Finish and Skip decide something.
public enum SetupExit: Equatable, Sendable {
    case finish, skip(basic: Bool), close, lock
}

/// What stays of the guide between visits. It lives in memory only.
public struct SetupVisit: Sendable {
    public var draft: SetupDraft?
    /// Later hides the reminder until the next launch.
    public private(set) var postponed = false

    public init() {}

    public mutating func postpone() { postponed = true }

    /// `saved` is what the guide hands back: a draft on a first run, nothing for a reopened guide.
    /// Returns the message to show. Closing or locking a first run says nothing, the reminder does.
    public mutating func end(_ exit: SetupExit, saved: SetupDraft? = nil) -> SetupOutcome? {
        switch exit {
        case .finish:
            draft = nil
            postponed = false
            return .finished
        case .skip(let basic):
            draft = saved ?? draft
            postponed = false
            return .skipped(basic: basic)
        case .close, .lock:
            guard let saved else { return exit == .close ? .closed : nil }
            draft = saved
            postponed = false
            return nil
        }
    }
}

/// How much of the guide may be on screen. It shows no records, so a mask only hides the names of
/// custom rules in it.
public enum SetupAccess: Equatable, Sendable {
    case open, namesHidden, closed

    public init(locked: Bool, blocked: Bool, masked: Bool) {
        self = locked || (blocked && !masked) ? .closed : blocked || masked ? .namesHidden : .open
    }
}
