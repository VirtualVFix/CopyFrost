// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The two kinds a watched folder can deliver. Each has its own switch, list and access.
public enum WatchedMedia: String, CaseIterable, Sendable {
    case images, videos
}

/// A media source the menu switch turns on or off, in the order the menu names them.
public enum CaptureSource: String, CaseIterable, Sendable {
    case images, videos, audio, imageFolders, videoFolders
}

public extension AppSettings {
    func watchesFolders(for media: WatchedMedia) -> Bool {
        media == .images ? screenshotAutoCaptureEnabled : watchFolderVideos
    }

    func folders(for media: WatchedMedia) -> [WatchedFolder] {
        media == .images ? watchedFolders : watchedVideoFolders
    }

    var watchesAnyFolders: Bool { screenshotAutoCaptureEnabled || watchFolderVideos }

    /// The kinds the watcher may take from this folder. Empty when no switched-on list holds it.
    func watchedMedia(in folderID: UUID) -> Set<WatchedMedia> {
        Set(WatchedMedia.allCases.filter { media in
            watchesFolders(for: media) && folders(for: media).contains { $0.id == folderID }
        })
    }

    /// One entry per folder to open. A folder in both lists appears once, so it gets one
    /// stream and one access scope, released only when neither switched-on list holds it.
    var activeWatchedFolders: [WatchedFolder] {
        var seen = Set<UUID>()
        return WatchedMedia.allCases
            .flatMap { watchesFolders(for: $0) ? folders(for: $0) : [] }
            .filter { seen.insert($0.id).inserted }
    }

    /// A folder source counts only while its switch is on and its list is not empty.
    var mediaSources: [CaptureSource] {
        CaptureSource.allCases.filter { source in
            switch source {
            case .images: return captureClipboardImages
            case .videos: return captureVideo
            case .audio: return captureAudio
            case .imageFolders: return screenshotAutoCaptureEnabled && !watchedFolders.isEmpty
            case .videoFolders: return watchFolderVideos && !watchedVideoFolders.isEmpty
            }
        }
    }

    /// A folder in both lists shares one bookmark, so a new grant reaches both entries.
    mutating func grantFolderAccess(id: UUID, bookmark: Data, displayName: String) {
        for index in watchedFolders.indices where watchedFolders[index].id == id {
            watchedFolders[index].bookmarkData = bookmark
            watchedFolders[index].displayName = displayName
        }
        for index in watchedVideoFolders.indices where watchedVideoFolders[index].id == id {
            watchedVideoFolders[index].bookmarkData = bookmark
            watchedVideoFolders[index].displayName = displayName
        }
    }

    /// Adding a folder turns that kind's switch on. An entry with an id the other list already
    /// holds is the same folder there, so its bookmark is brought in line.
    mutating func addWatchedFolder(_ folder: WatchedFolder, for media: WatchedMedia) {
        switch media {
        case .images:
            if !watchedFolders.contains(where: { $0.id == folder.id }) { watchedFolders.append(folder) }
            screenshotAutoCaptureEnabled = true
        case .videos:
            if !watchedVideoFolders.contains(where: { $0.id == folder.id }) { watchedVideoFolders.append(folder) }
            watchFolderVideos = true
        }
        if let bookmark = folder.bookmarkData {
            grantFolderAccess(id: folder.id, bookmark: bookmark, displayName: folder.displayName)
        }
    }

    /// Never touches files, the other list or that list's access.
    mutating func removeWatchedFolder(id: UUID, from media: WatchedMedia) {
        switch media {
        case .images: watchedFolders.removeAll { $0.id == id }
        case .videos: watchedVideoFolders.removeAll { $0.id == id }
        }
    }

    func watchedFolder(id: UUID) -> WatchedFolder? {
        (watchedFolders + watchedVideoFolders).first { $0.id == id }
    }

    func shouldWatchFolders(canCapture: Bool, historyFull: Bool, suspended: Bool) -> Bool {
        canCapture && !historyFull && !suspended && captureMediaEnabled && watchesAnyFolders
    }

    /// The watcher's copy only. A pause, a lock, the wait for setup, a full history or the menu
    /// switch turns both folder switches off there and leaves the saved choices alone.
    func forFolderWatcher(canCapture: Bool, historyFull: Bool, suspended: Bool) -> AppSettings {
        guard !shouldWatchFolders(canCapture: canCapture, historyFull: historyFull, suspended: suspended) else {
            return self
        }
        var copy = self
        copy.screenshotAutoCaptureEnabled = false
        copy.watchFolderVideos = false
        return copy
    }
}

#if canImport(AppKit)
public extension CaptureCoordinator {
    nonisolated var isCaptureSuspended: Bool { activeEpoch == nil }
}
#endif
