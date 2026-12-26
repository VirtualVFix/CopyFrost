// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later


import Foundation

/// A change from another window can arrive after the capacity transaction commits
/// while the setup guide is waiting to resume. Keep it until the new limit is applied.
@MainActor
public final class GuideCapacityCommit {
    private var writing = false
    private var pending: TransformConfig?

    public init() {}

    /// Settings must build a second edit on the first pending edit. Runtime delivery
    /// keeps using the confirmed configuration until the capacity result arrives.
    public func editingValue(_ committed: TransformConfig) -> TransformConfig {
        pending ?? committed
    }

    public func begin() {
        precondition(!writing)
        writing = true
    }

    /// The caller still owns normal library validation and persistence.
    public func deferIfWriting(_ configuration: TransformConfig) -> Bool {
        guard writing else { return false }
        pending = configuration
        return true
    }

    public func end() -> TransformConfig? {
        defer { writing = false; pending = nil }
        return pending
    }
}
