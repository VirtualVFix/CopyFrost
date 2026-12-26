// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

@MainActor
public enum HistoryExpiryMaintenance {
    public enum Failure: Sendable { case lookup, purge }

    /// Keep a retry scheduled even when a temporary read or write failure hides the next deadline.
    public static func run(
        purgeNow: Bool,
        nextExpiry: @MainActor () async throws -> Date?,
        purge: @MainActor () async throws -> Void,
        onFailure: (Failure) -> Void,
        sleep: @MainActor (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) async {
        var immediate = purgeNow
        while !Task.isCancelled {
            if !immediate {
                let delay: TimeInterval
                do {
                    guard let next = try await nextExpiry() else { return }
                    delay = min(86_400, max(0.1, next.timeIntervalSinceNow + 0.05))
                } catch {
                    guard !Task.isCancelled else { return }
                    onFailure(.lookup)
                    delay = 30
                }
                do { try await sleep(delay) } catch { return }
            }
            guard !Task.isCancelled else { return }
            do {
                try await purge()
                immediate = false
            } catch {
                guard !Task.isCancelled else { return }
                onFailure(.purge)
                immediate = true
                do { try await sleep(30) } catch { return }
            }
        }
    }
}
