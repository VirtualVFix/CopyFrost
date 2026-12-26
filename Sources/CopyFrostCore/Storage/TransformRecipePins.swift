// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

public extension AppSettings {
    /// Compare committed recipes, since a disabled recipe still owns its pin.
    func removingDeletedRecipePins(from previous: TransformConfig, to current: TransformConfig) -> AppSettings? {
        guard let pins = activitySelections.customTransforms, !pins.isEmpty else { return nil }
        let removed = Set(previous.recipes.map { $0.transformID.rawValue })
            .subtracting(current.recipes.map { $0.transformID.rawValue })
        guard !removed.isDisjoint(with: pins) else { return nil }
        var next = self
        next.activitySelections.customTransforms = pins.filter { !removed.contains($0) }
        return next
    }
}
