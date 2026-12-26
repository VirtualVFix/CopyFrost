// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

@MainActor
public final class MenuExportAuthorization {
    private let id: UUID
    private let revision: UUID
    private var original: (@Sendable () -> Bool)?
    private var dismissed: (@Sendable () -> Bool)?

    public init(id: UUID, revision: UUID, ifCurrent: @escaping @Sendable () -> Bool) {
        self.id = id
        self.revision = revision
        original = ifCurrent
    }

    public var permitsDismissedExport: Bool { dismissed?() == true }

    /// Consume the visible ticket before the owner invalidates the menu and clears its selection.
    public func dismiss(
        selection: UUID?, revision: UUID?, policyAllows: Bool,
        renew: () -> (@Sendable () -> Bool)
    ) -> Bool {
        guard let original else { return false }
        self.original = nil
        guard policyAllows, selection == id, revision == self.revision, original() else { return false }
        dismissed = renew()
        return true
    }
}
