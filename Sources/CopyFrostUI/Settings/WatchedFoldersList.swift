// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
import CopyFrostCore

extension WatchedMedia {
    var accessMessage: String {
        self == .images
            ? String(localized: "Choose a folder for images. Grant access for new and changed images only. Existing files are skipped.")
            : String(localized: "Choose a folder for videos. Grant access for new and changed videos only. Existing files are skipped.")
    }

    var addFolderLabel: String {
        self == .images ? String(localized: "Add folder for images") : String(localized: "Add folder for videos")
    }

    func stopWatchingLabel(_ folder: String) -> String {
        self == .images ? String(localized: "Stop watching \(folder) for images") : String(localized: "Stop watching \(folder) for videos")
    }
}

/// One kind's folder list. Images and videos each have their own, and the same folder may be in both.
public struct WatchedFoldersList: View {
    @Binding var settings: AppSettings
    let media: WatchedMedia
    @State private var isPickingFolder: Bool = false
    @State private var grantFailed = false

    public init(settings: Binding<AppSettings>, media: WatchedMedia) {
        self._settings = settings
        self.media = media
    }

    private var folders: [WatchedFolder] { settings.folders(for: media) }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(folders) { folder in
                HStack(spacing: 8) {
                    Image(systemName: "folder")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(folder.displayName)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if folder.bookmarkData == nil {
                        Button("Grant Access…") {
                            Task { await grantAccess(to: folder) }
                        }
                        .buttonStyle(ReviewButtonStyle(.settingsSmall))
                        .fixedSize()
                        .disabled(isPickingFolder)
                    }
                    Button {
                        settings.removeWatchedFolder(id: folder.id, from: media)
                    } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(ReviewIconStyle())
                        .accessibilityLabel(media.stopWatchingLabel(folder.displayName))
                }
                Divider()
            }
            SettingsRow(folders.isEmpty ? String(localized: "No folders selected") : String(localized: "Watched folders")) {
                Button {
                    Task { await addFolder() }
                } label: {
                    Label("Add folder…", systemImage: "plus")
                }
                .buttonStyle(ReviewButtonStyle(.settingsSmall))
                .disabled(isPickingFolder)
                .accessibilityLabel(media.addFolderLabel)
                .accessibilityIdentifier("capture.folders.\(media.rawValue).add")
            }
        }
        .question(isPresented: $grantFailed, ask: {
            .question(String(localized: "Couldn’t save folder access"),
                      String(localized: "Choose the folder again and check that CopyFrost has permission to read it."),
                      cancel: String(localized: "OK"), choices: [])
        }, onConfirm: {})
    }

    private func makeBookmark(_ url: URL) -> Data? {
        do {
            let bookmark = try FolderAccess.makeBookmark(for: url)
            guard FolderAccess.isAccessible(bookmark: bookmark) else {
                grantFailed = true
                return nil
            }
            return bookmark
        } catch {
            grantFailed = true
            return nil
        }
    }

    @MainActor
    private func addFolder() async {
        isPickingFolder = true
        defer { isPickingFolder = false }
        guard let url = await FolderAccess.presentPicker(suggested: nil, message: media.accessMessage),
              let bookmark = makeBookmark(url) else { return }
        // Already in this list? If it matches an ungranted seed (the Desktop default, no
        // bookmark yet), grant that entry in place instead of appending a duplicate row.
        if let own = settings.folders(for: media).first(where: { Self.watches($0, url: url) }) {
            if own.bookmarkData == nil {
                settings.grantFolderAccess(id: own.id, bookmark: bookmark, displayName: url.lastPathComponent)
            }
            return
        }
        // The other list may hold the same folder. Reuse its id so both share one bookmark.
        let other: WatchedMedia = media == .images ? .videos : .images
        let shared = settings.folders(for: other).first { Self.watches($0, url: url) }
        settings.addWatchedFolder(
            WatchedFolder(id: shared?.id ?? UUID(), displayName: url.lastPathComponent, bookmarkData: bookmark),
            for: media
        )
    }

    /// Whether `folder` already watches `url`: a granted entry compares its resolved bookmark
    /// path; an ungranted default (the seeded Desktop, no bookmark) compares its target path.
    /// Standardized so a trailing slash or symlink doesn't read as a different folder.
    private static func watches(_ folder: WatchedFolder, url: URL) -> Bool {
        let target = url.standardizedFileURL
        if let bookmark = folder.bookmarkData {
            return (try? FolderAccess.resolve(bookmark: bookmark).url)?.standardizedFileURL == target
        }
        if folder.isDefault {
            return ScreenshotWatcher.realHomeDesktopURL().standardizedFileURL == target
        }
        return false
    }

    /// Grant a folder that has no bookmark yet (the seeded Desktop default). Picker is
    /// pre-pointed at the real Desktop for the default entry; on success the bookmark is stored
    /// against the SAME id, in both lists when both hold it, so the watcher picks it up on the
    /// next settings update.
    @MainActor
    private func grantAccess(to folder: WatchedFolder) async {
        isPickingFolder = true
        defer { isPickingFolder = false }
        let suggested = folder.isDefault ? ScreenshotWatcher.realHomeDesktopURL() : nil
        guard let url = await FolderAccess.presentPicker(suggested: suggested, message: media.accessMessage),
              let bookmark = makeBookmark(url) else { return }
        settings.grantFolderAccess(id: folder.id, bookmark: bookmark, displayName: url.lastPathComponent)
    }
}
#endif
