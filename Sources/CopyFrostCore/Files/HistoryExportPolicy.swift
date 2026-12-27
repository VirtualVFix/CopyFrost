// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

/// A protected export gets its own user-presence decision. It never grants access to the panel or clipboard.
@MainActor
private final class HistoryExportRevealGrant {
    var authenticated = false
}

extension HistoryExportAccess {
    @MainActor
    public static func requiringAuthentication(
        id: UUID, revision: UUID, gate: any AuthGating,
        ifCurrent: @escaping @Sendable () -> Bool,
        isSelected: @escaping @MainActor @Sendable () -> Bool,
        willCommit: @escaping @MainActor @Sendable (URL) -> Bool
    ) -> Self {
        let grant = HistoryExportRevealGrant()
        let current: @MainActor @Sendable (UUID, UUID) -> Bool = { candidate, version in
            candidate == id && version == revision && !Task.isCancelled && ifCurrent() && isSelected()
        }
        return Self(
            ifCurrent: ifCurrent, isCurrent: current,
            authorizeReveal: { candidate, version in
                grant.authenticated = false
                guard current(candidate, version),
                      await gate.authenticate(reason: String(localized: "save a protected item to a file")),
                      current(candidate, version) else { return false }
                grant.authenticated = true
                return true
            },
            isRevealed: { candidate, version in grant.authenticated && current(candidate, version) },
            willCommit: { url in current(id, revision) && willCommit(url) }
        )
    }
}

public enum HistoryExportDestinationPolicy: Equatable, Sendable {
    case allowed, watched, unverified

    public static func check(_ destination: URL, watching: Bool, folders: [WatchedFolder]) -> Self {
        guard watching else { return .allowed }
        for folder in folders {
            // ScreenshotWatcher cannot start a legacy entry without a bookmark.
            guard let bookmark = folder.bookmarkData else { continue }
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: bookmark,
                                     options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                     relativeTo: nil, bookmarkDataIsStale: &stale),
                  !stale, url.startAccessingSecurityScopedResource() else { return .unverified }
            defer { url.stopAccessingSecurityScopedResource() }
            let decision = compare(destination, watchedFolder: url)
            if decision != .allowed { return decision }
        }
        return .allowed
    }

    /// The watcher lists immediate children. Compare directory identity through aliases and case variations.
    static func compare(_ destination: URL, watchedFolder: URL) -> Self {
        guard destination.isFileURL, watchedFolder.isFileURL else { return .unverified }
        let parent = destination.deletingLastPathComponent().resolvingSymlinksInPath()
        let watched = watchedFolder.resolvingSymlinksInPath()
        var a = stat()
        var b = stat()
        guard lstat(parent.path, &a) == 0, lstat(watched.path, &b) == 0,
              a.st_mode & S_IFMT == S_IFDIR, b.st_mode & S_IFMT == S_IFDIR else { return .unverified }
        return a.st_dev == b.st_dev && a.st_ino == b.st_ino ? .watched : .allowed
    }
}
