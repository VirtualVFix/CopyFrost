// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later


import os

/// Invalidated synchronously when the user changes selection, dismisses a surface, masks or locks.
public final class ContentLifetime: Sendable {
    private let epoch = OSAllocatedUnfairLock<UInt64>(initialState: 0)
    public init() {}
    public func invalidate() { epoch.withLock { $0 &+= 1 } }
    public func ticket() -> @Sendable () -> Bool {
        let captured = epoch.withLock { $0 }
        return { [epoch] in epoch.withLock { $0 == captured } }
    }
}
