// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyFrostCore
import SwiftUI

extension EnvironmentValues {
    @Entry var settingsPart: String? = nil
}

/// Specific actions override the pane remembered by ordinary sidebar navigation.
public struct SettingsRoute: Sendable {
    public let section: SettingsSection
    public let destination: String

    private init(_ section: SettingsSection, _ key: String, pane: Bool = false) {
        self.section = section
        destination = (pane ? "part." : "") + section.id + "." + key
    }

    public static let raiseLimit = Self(.capture, "limits")
    public static let captureSettings = Self(.capture, "limits", pane: true)
    public static let cleanUpHistory = Self(.cleanup, "clean")
    public static let numberedShortcuts = Self(.keyboard, "keys", pane: true)
    public static let reviewPermissions = Self(.permissions, "macos", pane: true)
    public static let captureMedia = Self(.capture, "mediaGate")
    public static let recording = Self(.security, "recording")
    public static let viewOptions = Self(.view, "layout", pane: true)
    public static let stripOptions = Self(.view, "rows")
    public static let editPins = Self(.transforms, "pinned", pane: true)
    #if COPYFROST_NEW_FILTER
    public static let newFilter = Self(.filters, "new")
    #endif
    #if COPYFROST_NEW_TRANSFORM
    public static let newTransform = Self(.transforms, "new")
    #endif
    public static let transformFormat = Self(.transforms, "format", pane: true)
    public static let saveToFile = Self(.general, "save")
    public static let language = Self(.general, "language")

    // Proxy failures share the stored raiseLimit action with image and text advisories.
    public static func captureReview(for notice: UserNotice) -> Self {
        switch notice.detail {
        case .captureFailed(.originalFileNeeded, _), .captureFailed(.oversizedMedia, _):
            Self(.capture, "proxy")
        default:
            .raiseLimit
        }
    }

    /// Whether a destination opens the New editor of its pane. Never in a build without that editor.
    static func opensEditor(_ destination: String) -> Bool {
        #if COPYFROST_NEW_FILTER
        if destination == newFilter.destination { return true }
        #endif
        #if COPYFROST_NEW_TRANSFORM
        if destination == newTransform.destination { return true }
        #endif
        return false
    }

    @MainActor
    public func reveal() {
        SettingsView.reveal(destination)
    }
}

struct SettingsPart: Identifiable, Hashable, Sendable {
    let section: SettingsSection
    let slug: String
    let title: String
    /// The title and, in another language, its English form, for search.
    let titles: [String]
    private let searchIDs: Set<String>

    var id: String { "part.\(section.id).\(slug)" }

    /// `shown` replaces the name where another language needs a form of its own. Search finds both.
    private init(_ section: SettingsSection, _ slug: String, _ name: LocalizedStringResource, shown: String? = nil, _ keys: String...) {
        self.section = section
        self.slug = slug
        title = shown ?? String(localized: name)
        titles = [shown].compactMap { $0 } + SettingsSearch.forms(name)
        searchIDs = Set(keys.map { section.id + "." + $0 })
    }

    // Search IDs predate pane links. In particular, view.rows edits the Quick strip row limit.
    private static let all: [Self] = [
        .init(.general, "setup", "Setup & files", "setup", "save", "updates", "whatsNew"),
        .init(.general, "startup", "Startup & icons", "login", "language", "app", "animations", "symbol"),
        .init(.general, "delivery",
              AppSettings.offersAutoPaste ? LocalizedStringResource("Menu & paste") : LocalizedStringResource("Menu"),
              "promote", "recent", "delivery"),
        .init(.general, "reset", "Updates & reset", "muted", "reset"),

        .init(.view, "layout", "Layout", "appearance", "icon", "wrap", "layout"),
        .init(.view, "rows", "Row actions", "actions", "buttons", "inline"),
        .init(.view, "content", "Content", "density", "thumbnails", "markdown", "preview", "peek"),
        .init(.view, "strip", "Quick strip", "strip", "stripPaste", "stripPeek", "rows"),
        .init(.view, "font", "Font & window", "font", "restore", "open"),

        .init(.capture, "limits", "History & limits", "history", "limits", "files"),
        .init(.capture, "media", "Images, video & audio", "mediaGate", "media", "folders", "ocr", "videos", "videoFolders", "audio"),
        .init(.capture, "proxies", "Proxies", "proxy", "cleanup"),
        .init(.capture, "excluded", "Ignored apps", "ignored"),

        .init(.security, "recording", "Recording", "recording"),
        .init(.security, "lock", "Lock & secrets", "authentication", "lock", "reveal"),
        .init(.security, "expiration", "Expiration", "expiration"),
        .init(.security, "history", "Protected items", "mask", "protect"),

        .init(.transforms, "pinned", "Pinned", shown: PinnedOrderList.heading(for: .transforms), "pinned", "selection"),
        .init(.transforms, "recipes", "Recipes & examples", "custom", "new", "examples"),
        .init(.transforms, "format", "Terminal & color", "terminal", "color"),
        .init(.transforms, "rules", "App rules", "rules"),
        .init(.transforms, "builtins", "Built-ins", "menu"),

        .init(.keyboard, "keys", "Global & numbered", "global", "numbered", "save"),
        .init(.keyboard, "panel", "History & editor", "panel"),
        .init(.permissions, "macos", "macOS", "accessibility", "clipboard", "recording", "folders"),
        .init(.permissions, "app", "CopyFrost", "paste", "managed"),
        .init(.permissions, "protection", "App protections", "protections")
    ]

    static func parts(for section: SettingsSection) -> [Self] {
        all.filter { $0.section == section }
    }

    static func slugs(for section: SettingsSection) -> [String] {
        parts(for: section).map(\.slug)
    }

    static func part(forSearchID id: String) -> Self? {
        all.first { $0.searchIDs.contains(id) }
    }

    static func slug(for item: SettingsSearch.Item) -> String? {
        part(forSearchID: item.id)?.slug
    }

    static func link(_ id: String) -> Self? {
        all.first { $0.id == id }
    }

    func adjacent(offset: Int) -> Self? {
        let peers = Self.parts(for: section)
        guard let index = peers.firstIndex(of: self), peers.indices.contains(index + offset) else { return nil }
        return peers[index + offset]
    }
}

struct SettingsPartSelection {
    private var visited: [SettingsSection: SettingsPart] = [:]

    init(section: SettingsSection = .general, initialPart: String? = nil) {
        if let initialPart, let part = SettingsPart.parts(for: section).first(where: { $0.slug == initialPart }) {
            select(part)
        }
    }

    func current(in section: SettingsSection) -> SettingsPart? {
        visited[section] ?? SettingsPart.parts(for: section).first
    }

    mutating func select(_ part: SettingsPart) {
        visited[part.section] = part
    }
}
#endif
