// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import SwiftUI

@MainActor
@Observable
final class GuideCommit {
    private(set) var task: Task<Void, Never>?
    private(set) var rejected = false
    var pending: Bool { task != nil }

    func submit(_ request: @escaping @MainActor () async -> Bool, accepted: @escaping @MainActor () -> Void) {
        guard !pending else { return }
        rejected = false
        task = Task { @MainActor [weak self] in
            guard self != nil, !Task.isCancelled else { return }
            let success = await request()
            // The owner may ignore cancellation or finish after a retained window reopens.
            guard let self, !Task.isCancelled else { return }
            self.task = nil
            self.rejected = !success
            if success { accepted() }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        rejected = false
    }
}
#endif
