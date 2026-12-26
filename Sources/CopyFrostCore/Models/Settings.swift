// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum ContentFont: String, Codable, Hashable, Sendable, CaseIterable {
    case system, rounded, serif, monospaced
}

public struct AppSettings: Codable, Hashable, Sendable {
    public var maxItems: Int
    public var maxImageBytes: Int
    public var maxInlineTextBytes: Int
    public var autoPasteEnabled: Bool
    public var requireTouchIDOnOpen: Bool
    public var requireTouchIDForCredentials: Bool
    public var maskWhileRecording: Bool
    public var idleLockSeconds: Int
    public var categoryTTLs: [PrimaryType: TTLOption]
    public var deniedBundleIDs: Set<String>
    public var syncEnabled: Bool
    public var syncedCategories: Set<PrimaryType>
    public var pollingIdleHz: Double
    public var pollingBoostHz: Double
    public var pollingBoostSeconds: TimeInterval
    /// "Watch folders for images". The key predates the video list.
    public var screenshotAutoCaptureEnabled: Bool
    /// "Watch folders for videos". Independent of the image switch and of the clipboard choices.
    public var watchFolderVideos = false
    /// Folders watched for images.
    public var watchedFolders: [WatchedFolder]
    /// Folders watched for videos. A folder in both lists keeps one id and one bookmark.
    public var watchedVideoFolders: [WatchedFolder] = []
    /// Capture images/screenshots that arrive on the clipboard (⌘⇧⌃3 / ⌘⇧⌃4 and any copied
    /// image). Default on (opt-out), independent of the folder-watch `screenshotAutoCaptureEnabled`.
    /// There is no reliable way to tell a clipboard screenshot from a pasted image, so this
    /// gates all clipboard image capture. The oversize/failure notices link to it.
    public var captureClipboardImages: Bool
    public var launchAtLogin: Bool

    // View settings (ui-01): one source of truth for what the panel lets the user
    // tune. The panel reads these reactively; the Settings View tab and the panel
    // popover both write the same fields.
    public var appAppearance = AppearanceChoice.system
    public var iconAppearance = AppearanceChoice.system
    public var menuIconPreset: MenuIconPreset = .fox
    public var wrapFilters = false
    public var allowMultipleFilterMatches = true
    public var setupState = CopyFrostSetupState.finished
    public var captureMediaEnabled = true
    public var activitySelections = ActivitySelections()
    public var customHistoryFilters: [ActivityFilterRule] = []
    public var exportFolderBookmark = Data()
    public var exportTextPreference = ExportTextPreference.automatic
    public var previewPaneEnabled: Bool
    public var contentFont: ContentFont = .system
    public var contentFontSize = 13
    public static let contentFontSizeRange = 11...20
    public var rowDensity: RowDensity
    public var typeIndicator: TypeIndicator
    public var inlineActions: Bool
    public var historyRowButtons = RowButtonPreferences.history
    public var menuRowButtons = RowButtonPreferences.menu
    public var quickStripMode: Bool
    public var pasteOnSelect: Bool
    /// Quick strip clicks are separate from `pasteOnSelect`. Pasting and Automatic Peek exclude each other.
    public var stripPasteOnClick = true { didSet { if stripPasteOnClick { stripAutomaticPeek = false } } }
    public var stripAutomaticPeek = false { didSet { if stripAutomaticPeek { stripPasteOnClick = false } } }
    /// Whether the menu-bar icon plays a brief pulse when a clip is captured. Default on;
    /// the user can mute it. Only the animation is gated; the count + open panel still update.
    public var captureAnimationEnabled: Bool
    /// Which captured categories make the menu-bar icon pulse, when `captureAnimationEnabled` is on
    /// (ui-14). Default = every PrimaryType, so the master toggle alone behaves exactly as before. A
    /// muted category (removed from the set) stops the pulse for that kind only; the header count and
    /// the open panel still update for it. Metadata only: the gate sees the clip's category, never its
    /// content. A Set, not nine Bools, mirroring `syncedCategories`.
    public var captureAnimationCategories: Set<PrimaryType>

    // Capture-pipeline behavior (feature-09). Opt-in: recognize the text inside
    // newly captured images so search can find them. Default false; see `.default`.
    public var ocrImageText: Bool

    // User notifications (ui-12). Raw values of advisory notice kinds the user muted via
    // "Don't show this again". Permission/action-needed kinds can NEVER enter this set (the
    // guard lives in NoticeCenter), so silencing them is impossible by construction.
    public var suppressedNotices: Set<String>

    // Update notes (ui-10). When true, an upgrade pops the What's New window once on
    // launch; the "Never show update notes again" opt-out (General) flips it false.
    // It gates ONLY the auto-popup: the menu-bar sparkle + What's New entry persist
    // until the current notes are viewed regardless of this flag. Default true; see `.default`.
    public var showUpdateNotesOnLaunch: Bool

    /// Recent clips in the status menu. The menu limit is independent of total History capacity.
    public var menuRecentItemCount: Int

    // feature-17: the mask style for secret-shaped rows. Every fallback is hideAll, which shows no
    // fragment (CLAUDE.md §6). Only `fresh` starts at showTail. The bullet count is always the
    // neutral default length, never the secret's real size (fix-25 removed the disclosure toggle).
    public var secretMaskStyle: SecretMaskStyle

    public var manualMaskingEnabled: Bool = false
    public var maskRecords: Bool = false
    public var credentialRevealPolicy: CredentialRevealPolicy = .onceUntilLock
    public var lockOnScreenLock: Bool = false
    public var promoteAfterPaste: Bool = false
    public var menuPasteOnSelect: Bool = false
    public var peekOnClick: Bool = false
    public var showImageThumbnails: Bool = true
    public var quickStripRows: Int = 1
    public var quickStripShowsIcons: Bool = true
    public var renderMarkdown: Bool = true
    public var captureVideo: Bool = true
    public var captureAudio: Bool = true
    public var captureFiles: Bool = true
    public var proxyPolicy: ProxyPolicy = .init()
    public var shortcuts: ShortcutPreferences = .init()

    public static let defaultDeniedBundleIDs: Set<String> = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.agilebits.onepassword-osx-helper",
        "com.bitwarden.desktop",
        "com.dashlane.dashlanephonefinal",
        "org.keepassxc.keepassxc",
        "com.apple.Passwords",
        "com.apple.keychainaccess",
        "com.lastpass.lastpassmacdesktop",
        "com.lastpass.LastPass"
    ]

    /// Allowed ranges/steps for the numeric settings, defined once and shared by the decode clamps
    /// (this file) and the Settings controls (SettingsView), so a bound can't drift between them.
    /// These are value bounds; the Settings window's LAYOUT dimensions live in `SettingsLayout`.
    public static let maxItemsRange: ClosedRange<Int> = 5...5000
    public static let maxItemsStep: Int = 1
    public static let historySliderRange = 10...512
    static let pollingRange = 0.1...60.0
    public static let bytesPerMegabyte = 1024 * 1024
    public static let maximumImageBytes = 50 * 1024 * 1024
    public static let maximumTextBytes = 16 * 1024 * 1024
    var imageBudget: Int { min(maxImageBytes, Self.maximumImageBytes) }
    var textBudget: Int { min(maxInlineTextBytes, Self.maximumTextBytes) }
    public static let menuRecentItemRange: ClosedRange<Int> = 0...15

    /// Explicit, not synthesized: the fix-17 decode helpers take `CodingKeys` as a parameter type
    /// outside `init(from:)`, where a synthesized `CodingKeys` isn't visible. Cases match stored
    /// properties 1:1 with no explicit `rawValue`, so the wire format (and `encode(to:)`) is unchanged.
    private enum CodingKeys: String, CodingKey {
        case maxItems, maxImageBytes, maxInlineTextBytes, autoPasteEnabled, requireTouchIDOnOpen,
             requireTouchIDForCredentials, maskWhileRecording, idleLockSeconds, categoryTTLs,
             deniedBundleIDs, syncEnabled, syncedCategories, pollingIdleHz, pollingBoostHz,
             pollingBoostSeconds, screenshotAutoCaptureEnabled, watchedFolders, watchedVideoFolders,
             captureClipboardImages,
             launchAtLogin, previewPaneEnabled, rowDensity, typeIndicator, inlineActions, historyRowButtons, menuRowButtons,
             quickStripMode, pasteOnSelect, stripPasteOnClick, stripAutomaticPeek, captureAnimationEnabled, captureAnimationCategories,
             ocrImageText, suppressedNotices, showUpdateNotesOnLaunch, menuRecentItemCount,
             secretMaskStyle,
             manualMaskingEnabled, maskRecords, credentialRevealPolicy, lockOnScreenLock,
             promoteAfterPaste, menuPasteOnSelect, peekOnClick, showImageThumbnails,
             quickStripRows, quickStripShowsIcons, renderMarkdown, captureVideo,
             watchFolderVideos, contentFont, contentFontSize,
             captureAudio, captureFiles, proxyPolicy, shortcuts,
             appAppearance, iconAppearance, menuIconPreset, wrapFilters, allowMultipleFilterMatches, setupState,
             captureMediaEnabled, activitySelections, exportFolderBookmark, exportTextPreference, customHistoryFilters
    }

    /// fix-17: per-field-tolerant decode. Every field decodes independently through
    /// `decodeOrDefault` (or a bespoke variant for `categoryTTLs`/`suppressedNotices`), so one bad
    /// field -- an unknown enum raw value, a wrong JSON type -- degrades only that field instead of
    /// throwing the whole blob away and silently resetting every other security setting (CLAUDE.md
    /// §6). `init(from:)` itself therefore never throws on a malformed FIELD; it can still throw if
    /// the top-level shape isn't a keyed container at all (`decoder.container(keyedBy:)` below),
    /// which `SettingsStore.loadReporting()` treats as the tier-(a) whole-blob fallback.
    ///
    /// `decoder.userInfo[SettingsCodingUserInfo.fallbackReportKey]` optionally carries a
    /// `SettingsFallbackBox`: when present (installed by `loadReporting()`), every per-field
    /// fallback records the FIELD NAME ONLY into it. A plain `JSONDecoder().decode(AppSettings.self,
    /// from:)` call (no box installed) decodes exactly as before, just unobserved.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = AppSettings.default
        let box = decoder.userInfo[SettingsCodingUserInfo.fallbackReportKey] as? SettingsFallbackBox

        self.maxItems = Self.decodeOrDefault(Int.self, key: .maxItems, default: fallback.maxItems, from: c, into: box) { Self.maxItemsRange.contains($0) }
        self.iconAppearance = Self.decodeOrDefault(AppearanceChoice.self, key: .iconAppearance,
            default: fallback.iconAppearance, from: c, into: box)
        self.menuIconPreset = Self.decodeOrDefault(MenuIconPreset.self, key: .menuIconPreset,
            default: fallback.menuIconPreset, from: c, into: box)
        self.appAppearance = Self.decodeOrDefault(AppearanceChoice.self, key: .appAppearance,
            default: fallback.appAppearance, from: c, into: box)
        self.wrapFilters = Self.decodeOrDefault(Bool.self, key: .wrapFilters,
            default: fallback.wrapFilters, from: c, into: box)
        self.allowMultipleFilterMatches = Self.decodeOrDefault(Bool.self, key: .allowMultipleFilterMatches,
            default: fallback.allowMultipleFilterMatches, from: c, into: box)
        self.setupState = Self.decodeOrDefault(CopyFrostSetupState.self, key: .setupState,
            default: fallback.setupState, from: c, into: box)
        self.captureMediaEnabled = Self.decodeOrDefault(Bool.self, key: .captureMediaEnabled,
            default: !c.contains(.captureMediaEnabled), from: c, into: box)
        self.activitySelections = Self.decodeOrDefault(ActivitySelections.self, key: .activitySelections,
            default: fallback.activitySelections, from: c, into: box) { $0.isValid }
        self.customHistoryFilters = Self.decodeOrDefault([ActivityFilterRule].self, key: .customHistoryFilters,
            default: [], from: c, into: box) { rules in
                guard rules.count <= 100, Set(rules.map(\.id)).count == rules.count else { return false }
                var names: [String] = []
                for item in rules {
                    guard item.hasValidName(excluding: names), ActivityFilterRule.Compiled(item) != nil else { return false }
                    names.append(item.name)
                }
                return true
            }
        self.exportFolderBookmark = Self.decodeOrDefault(Data.self, key: .exportFolderBookmark,
            default: fallback.exportFolderBookmark, from: c, into: box) { $0.count <= 1_048_576 }
        self.exportTextPreference = Self.decodeOrDefault(ExportTextPreference.self, key: .exportTextPreference,
            default: fallback.exportTextPreference, from: c, into: box)
        self.manualMaskingEnabled = Self.decodeOrDefault(Bool.self, key: .manualMaskingEnabled,
            default: fallback.manualMaskingEnabled, from: c, into: box)
        self.maskRecords = Self.decodeOrDefault(Bool.self, key: .maskRecords,
            default: fallback.maskRecords, from: c, into: box)
        self.credentialRevealPolicy = Self.decodeOrDefault(CredentialRevealPolicy.self, key: .credentialRevealPolicy,
            default: fallback.credentialRevealPolicy, from: c, into: box)
        self.lockOnScreenLock = Self.decodeOrDefault(Bool.self, key: .lockOnScreenLock,
            default: fallback.lockOnScreenLock, from: c, into: box)
        self.promoteAfterPaste = Self.decodeOrDefault(Bool.self, key: .promoteAfterPaste,
            default: fallback.promoteAfterPaste, from: c, into: box)
        self.menuPasteOnSelect = Self.decodeOrDefault(Bool.self, key: .menuPasteOnSelect,
            default: fallback.menuPasteOnSelect, from: c, into: box)
        self.peekOnClick = Self.decodeOrDefault(Bool.self, key: .peekOnClick,
            default: fallback.peekOnClick, from: c, into: box)
        self.showImageThumbnails = Self.decodeOrDefault(Bool.self, key: .showImageThumbnails,
            default: fallback.showImageThumbnails, from: c, into: box)
        self.quickStripRows = Self.decodeOrDefault(Int.self, key: .quickStripRows,
            default: fallback.quickStripRows, from: c, into: box) { (1...4).contains($0) }
        self.quickStripShowsIcons = Self.decodeOrDefault(Bool.self, key: .quickStripShowsIcons,
            default: fallback.quickStripShowsIcons, from: c, into: box)
        self.renderMarkdown = Self.decodeOrDefault(Bool.self, key: .renderMarkdown,
            default: fallback.renderMarkdown, from: c, into: box)
        self.contentFont = Self.decodeOrDefault(ContentFont.self, key: .contentFont,
            default: fallback.contentFont, from: c, into: box)
        self.contentFontSize = Self.decodeOrDefault(Int.self, key: .contentFontSize,
            default: fallback.contentFontSize, from: c, into: box) { Self.contentFontSizeRange.contains($0) }
        self.watchFolderVideos = Self.decodeOrDefault(Bool.self, key: .watchFolderVideos,
            default: false, from: c, into: box)
        self.captureVideo = Self.decodeOrDefault(Bool.self, key: .captureVideo,
            default: fallback.captureVideo, from: c, into: box)
        self.captureAudio = Self.decodeOrDefault(Bool.self, key: .captureAudio,
            default: fallback.captureAudio, from: c, into: box)
        self.captureFiles = Self.decodeOrDefault(Bool.self, key: .captureFiles,
            default: fallback.captureFiles, from: c, into: box)
        self.proxyPolicy = Self.decodeOrDefault(ProxyPolicy.self, key: .proxyPolicy,
            default: fallback.proxyPolicy, from: c, into: box) { $0.isValid }
        self.shortcuts = Self.decodeOrDefault(ShortcutPreferences.self, key: .shortcuts,
            default: fallback.shortcuts, from: c, into: box) { $0.reservingSaveToFile.isValid }.reservingSaveToFile
        self.maxImageBytes = Self.decodeOrDefault(Int.self, key: .maxImageBytes, default: fallback.maxImageBytes, from: c, into: box) { (1...Self.maximumImageBytes).contains($0) }
        self.maxInlineTextBytes = Self.decodeOrDefault(Int.self, key: .maxInlineTextBytes, default: fallback.maxInlineTextBytes, from: c, into: box) { (1...Self.maximumTextBytes).contains($0) }
        self.autoPasteEnabled = Self.decodeOrDefault(Bool.self, key: .autoPasteEnabled, default: fallback.autoPasteEnabled, from: c, into: box)
        self.requireTouchIDOnOpen = Self.decodeOrDefault(Bool.self, key: .requireTouchIDOnOpen, default: fallback.requireTouchIDOnOpen, from: c, into: box)
        self.requireTouchIDForCredentials = Self.decodeOrDefault(Bool.self, key: .requireTouchIDForCredentials, default: fallback.requireTouchIDForCredentials, from: c, into: box)
        self.maskWhileRecording = Self.decodeOrDefault(Bool.self, key: .maskWhileRecording, default: fallback.maskWhileRecording, from: c, into: box)
        self.idleLockSeconds = Self.decodeOrDefault(Int.self, key: .idleLockSeconds, default: fallback.idleLockSeconds, from: c, into: box) { (0...86_400).contains($0) }
        // Per-CATEGORY tolerant, not just per-field: a missing category key backfills silently (a
        // normal upgrade, e.g. a pre-.personalInfo blob), but a present, corrupt entry backfills
        // AND reports -- see `decodeCategoryTTLs`.
        self.categoryTTLs = Self.decodeCategoryTTLs(from: c, default: fallback.categoryTTLs, into: box)
        self.deniedBundleIDs = Self.decodeOrDefault(Set<String>.self, key: .deniedBundleIDs, default: fallback.deniedBundleIDs, from: c, into: box)
        self.syncEnabled = Self.decodeOrDefault(Bool.self, key: .syncEnabled, default: fallback.syncEnabled, from: c, into: box)
        self.syncedCategories = Self.decodeOrDefault(Set<PrimaryType>.self, key: .syncedCategories, default: fallback.syncedCategories, from: c, into: box)
        self.pollingIdleHz = Self.decodeOrDefault(Double.self, key: .pollingIdleHz, default: fallback.pollingIdleHz, from: c, into: box) { Self.pollingRange.contains($0) }
        self.pollingBoostHz = Self.decodeOrDefault(Double.self, key: .pollingBoostHz, default: fallback.pollingBoostHz, from: c, into: box) { Self.pollingRange.contains($0) }
        self.pollingBoostSeconds = Self.decodeOrDefault(TimeInterval.self, key: .pollingBoostSeconds, default: fallback.pollingBoostSeconds, from: c, into: box) { (0...3600).contains($0) }
        // Folder-watch is opt-in and off on absence, matching `.default`: an upgrading user whose
        // blob predates these fields must not have screenshot folder-watch silently switched on,
        // and a fresh install watches nothing either (consent-first; the user enables it explicitly).
        self.screenshotAutoCaptureEnabled = Self.decodeOrDefault(Bool.self, key: .screenshotAutoCaptureEnabled, default: false, from: c, into: box)
        self.watchedFolders = Self.decodeOrDefault([WatchedFolder].self, key: .watchedFolders, default: [], from: c, into: box)
        if c.contains(.watchedVideoFolders) {
            self.watchedVideoFolders = Self.decodeOrDefault([WatchedFolder].self, key: .watchedVideoFolders, default: [], from: c, into: box)
        } else {
            // One list and one switch used to serve both kinds. "Include videos" copies the list.
            // Under a switched-off watcher the copy is kept, but videos must not start being watched.
            self.watchedVideoFolders = watchFolderVideos ? watchedFolders : []
            self.watchFolderVideos = watchFolderVideos && screenshotAutoCaptureEnabled
        }
        self.captureClipboardImages = Self.decodeOrDefault(Bool.self, key: .captureClipboardImages, default: fallback.captureClipboardImages, from: c, into: box)
        self.launchAtLogin = Self.decodeOrDefault(Bool.self, key: .launchAtLogin, default: fallback.launchAtLogin, from: c, into: box)
        self.previewPaneEnabled = Self.decodeOrDefault(Bool.self, key: .previewPaneEnabled, default: fallback.previewPaneEnabled, from: c, into: box)
        self.rowDensity = Self.decodeOrDefault(RowDensity.self, key: .rowDensity, default: fallback.rowDensity, from: c, into: box)
        self.typeIndicator = Self.decodeOrDefault(TypeIndicator.self, key: .typeIndicator, default: fallback.typeIndicator, from: c, into: box)
        self.inlineActions = Self.decodeOrDefault(Bool.self, key: .inlineActions, default: fallback.inlineActions, from: c, into: box)
        self.historyRowButtons = Self.decodeButtons(.historyRowButtons, defaults: .history, from: c, into: box)
        self.menuRowButtons = Self.decodeButtons(.menuRowButtons, defaults: .menu, from: c, into: box)
        self.quickStripMode = Self.decodeOrDefault(Bool.self, key: .quickStripMode, default: fallback.quickStripMode, from: c, into: box)
        self.pasteOnSelect = Self.decodeOrDefault(Bool.self, key: .pasteOnSelect, default: fallback.pasteOnSelect, from: c, into: box)
        // On for existing people too. A damaged choice must not turn a click into a paste.
        self.stripPasteOnClick = Self.decodeOrDefault(Bool.self, key: .stripPasteOnClick,
            default: !c.contains(.stripPasteOnClick), from: c, into: box)
        self.stripAutomaticPeek = Self.decodeOrDefault(Bool.self, key: .stripAutomaticPeek,
            default: fallback.stripAutomaticPeek, from: c, into: box)
        if stripAutomaticPeek { stripPasteOnClick = false }
        self.captureAnimationEnabled = Self.decodeOrDefault(Bool.self, key: .captureAnimationEnabled, default: fallback.captureAnimationEnabled, from: c, into: box)
        // A pre-feature blob (no key) loads all nine, so the master-on default keeps pulsing for
        // everything: byte-for-byte the old behavior (the syncedCategories/categoryTTLs precedent).
        self.captureAnimationCategories = Self.decodeOrDefault(Set<PrimaryType>.self, key: .captureAnimationCategories, default: fallback.captureAnimationCategories, from: c, into: box)
        self.ocrImageText = Self.decodeOrDefault(Bool.self, key: .ocrImageText, default: fallback.ocrImageText, from: c, into: box)
        // Sanitize on top of the per-field fallback: a never-suppressible kind must never survive
        // in this set even if it decoded cleanly -- the write-side close of NoticeDecision's
        // read-side defense. See `decodeSuppressedNotices`.
        self.suppressedNotices = Self.decodeSuppressedNotices(from: c, default: fallback.suppressedNotices, into: box)
        self.showUpdateNotesOnLaunch = Self.decodeOrDefault(Bool.self, key: .showUpdateNotesOnLaunch, default: fallback.showUpdateNotesOnLaunch, from: c, into: box)
        // Keep the menu bounded even for older profiles with a larger value.
        let decodedRecent = Self.decodeOrDefault(Int.self, key: .menuRecentItemCount, default: fallback.menuRecentItemCount, from: c, into: box)
        self.menuRecentItemCount = min(Self.menuRecentItemRange.upperBound,
                                       max(Self.menuRecentItemRange.lowerBound, decodedRecent))
        // Decision 4 (feature-17): an unknown raw value from a future style (a downgrade scenario)
        // degrades to the conservative default for just this key, same as every other field now
        // that `decodeOrDefault` carries the same try?-based tolerance everywhere.
        self.secretMaskStyle = Self.decodeOrDefault(SecretMaskStyle.self, key: .secretMaskStyle, default: .hideAll, from: c, into: box)
        if pasteOnSelect || previewPaneEnabled { peekOnClick = false }
        if manualMaskingEnabled { maskWhileRecording = false }
    }

    /// The per-field decode-or-default primitive every scalar/collection field above shares: a
    /// genuinely MISSING key silently takes `defaultValue` (a normal upgrade path, never reported);
    /// a PRESENT key that fails to decode (unknown enum case, wrong JSON type) also takes
    /// `defaultValue` but records `key`'s name into `box` -- the tier-(b) single-field fallback.
    private static func decodeOrDefault<T: Decodable>(
        _ type: T.Type,
        key: CodingKeys,
        default defaultValue: T,
        from container: KeyedDecodingContainer<CodingKeys>,
        into box: SettingsFallbackBox?,
        valid: (T) -> Bool = { _ in true }
    ) -> T {
        guard container.contains(key) else { return defaultValue }
        if let decoded = try? container.decode(T.self, forKey: key), valid(decoded) {
            return decoded
        }
        box?.record(key.stringValue)
        return defaultValue
    }

    private static func decodeButtons(
        _ key: CodingKeys, defaults: RowButtonPreferences,
        from container: KeyedDecodingContainer<CodingKeys>, into box: SettingsFallbackBox?
    ) -> RowButtonPreferences {
        guard container.contains(key) else { return defaults }
        do {
            return try RowButtonPreferences(from: container.superDecoder(forKey: key), defaults: defaults) {
                box?.record(key.stringValue)
            }
        } catch {
            box?.record(key.stringValue)
            return defaults
        }
    }

    /// `categoryTTLs` needs finer granularity than `decodeOrDefault`: a MISSING category key (an
    /// old blob predating a category) must backfill silently, but a PRESENT, corrupt entry (an
    /// unknown `TTLOption` case) must backfill AND report -- and a corrupt entry must never discard
    /// its well-formed siblings. `superDecoder()` walks the encoded alternating key/value array one
    /// element at a time; each element decodes into a scoped `Decoder`, so a failed value-level
    /// conversion never disturbs the walk's position, unlike decoding `[PrimaryType: TTLOption]` in
    /// one shot (which throws away the whole map on a single bad entry).
    private static func decodeCategoryTTLs(
        from container: KeyedDecodingContainer<CodingKeys>,
        default defaultMap: [PrimaryType: TTLOption],
        into box: SettingsFallbackBox?
    ) -> [PrimaryType: TTLOption] {
        guard container.contains(.categoryTTLs) else { return defaultMap }
        guard var unkeyed = try? container.nestedUnkeyedContainer(forKey: .categoryTTLs) else {
            box?.record(CodingKeys.categoryTTLs.stringValue)
            return defaultMap
        }

        // Seed from default: a category this blob never mentions -- an old build, or one dropped
        // by the per-entry corruption handling below -- keeps its real default TTL, never a nil
        // (keep-forever) entry (CLAUDE.md §6: absence is never an implicit keep-forever).
        var result = defaultMap
        var corrupted = false

        while !unkeyed.isAtEnd {
            guard let keyDecoder = try? unkeyed.superDecoder(),
                  let rawKey = try? String(from: keyDecoder),
                  !unkeyed.isAtEnd,
                  let valueDecoder = try? unkeyed.superDecoder()
            else {
                // Malformed pair shape (a dangling key, or a key that isn't even a string): stop,
                // don't misread -- but report it exactly like a corrupt VALUE, so a structural
                // truncation is never as silent as a same-position wrong-TYPE value.
                corrupted = true
                break
            }

            guard let category = PrimaryType(rawValue: rawKey) else { continue }   // forward-compat category name

            if let value = try? TTLOption(from: valueDecoder), value.isValid {
                result[category] = value
            } else {
                corrupted = true   // this one entry stays at its seeded default
            }
        }

        if corrupted {
            box?.record(CodingKeys.categoryTTLs.stringValue)
        }
        return result
    }

    /// The write-side close of `NoticeDecision.shouldPresent`'s read-side defense: a persisted
    /// `suppressedNotices` set must never carry a never-suppressible (permission) kind, even if it
    /// decoded cleanly as a `Set<String>`. An unrecognized raw value (a future `NoticeKind` this
    /// build doesn't know) is left alone -- it isn't ours to judge, and it isn't a suppressible kind
    /// either.
    private static func decodeSuppressedNotices(
        from container: KeyedDecodingContainer<CodingKeys>,
        default defaultValue: Set<String>,
        into box: SettingsFallbackBox?
    ) -> Set<String> {
        let decoded = Self.decodeOrDefault(Set<String>.self, key: .suppressedNotices, default: defaultValue, from: container, into: box)
        let sanitized = decoded.filter { raw in
            guard let kind = NoticeKind(rawValue: raw) else { return true }
            return kind.isSuppressible
        }
        if sanitized != decoded {
            box?.record("suppressedNotices.sanitized")
        }
        return sanitized
    }

    public init(
        maxItems: Int,
        maxImageBytes: Int,
        maxInlineTextBytes: Int,
        autoPasteEnabled: Bool,
        requireTouchIDOnOpen: Bool,
        requireTouchIDForCredentials: Bool,
        maskWhileRecording: Bool,
        idleLockSeconds: Int,
        categoryTTLs: [PrimaryType: TTLOption],
        deniedBundleIDs: Set<String>,
        syncEnabled: Bool,
        syncedCategories: Set<PrimaryType>,
        pollingIdleHz: Double,
        pollingBoostHz: Double,
        pollingBoostSeconds: TimeInterval,
        screenshotAutoCaptureEnabled: Bool,
        watchedFolders: [WatchedFolder],
        captureClipboardImages: Bool = true,   // appended, defaulted -> keeps the positional init source-compatible
        launchAtLogin: Bool = false,      // appended, defaulted -> keeps the positional init source-compatible
        previewPaneEnabled: Bool = true,
        rowDensity: RowDensity = .comfortable,
        typeIndicator: TypeIndicator = .chip,
        inlineActions: Bool = true,
        quickStripMode: Bool = false,
        pasteOnSelect: Bool = false,
        captureAnimationEnabled: Bool = true,
        captureAnimationCategories: Set<PrimaryType> = Set(PrimaryType.allCases),
        ocrImageText: Bool = false,
        suppressedNotices: Set<String> = [],
        showUpdateNotesOnLaunch: Bool = true,
        menuRecentItemCount: Int = 5,
        secretMaskStyle: SecretMaskStyle = .hideAll
    ) {
        self.maxItems = maxItems
        self.maxImageBytes = maxImageBytes
        self.maxInlineTextBytes = maxInlineTextBytes
        self.autoPasteEnabled = autoPasteEnabled
        self.requireTouchIDOnOpen = requireTouchIDOnOpen
        self.requireTouchIDForCredentials = requireTouchIDForCredentials
        self.maskWhileRecording = maskWhileRecording
        self.idleLockSeconds = idleLockSeconds
        self.categoryTTLs = categoryTTLs
        self.deniedBundleIDs = deniedBundleIDs
        self.syncEnabled = syncEnabled
        self.syncedCategories = syncedCategories
        self.pollingIdleHz = pollingIdleHz
        self.pollingBoostHz = pollingBoostHz
        self.pollingBoostSeconds = pollingBoostSeconds
        self.screenshotAutoCaptureEnabled = screenshotAutoCaptureEnabled
        self.watchedFolders = watchedFolders
        self.captureClipboardImages = captureClipboardImages
        self.launchAtLogin = launchAtLogin
        self.previewPaneEnabled = previewPaneEnabled
        self.rowDensity = rowDensity
        self.typeIndicator = typeIndicator
        self.inlineActions = inlineActions
        self.quickStripMode = quickStripMode
        self.pasteOnSelect = pasteOnSelect
        self.captureAnimationEnabled = captureAnimationEnabled
        self.captureAnimationCategories = captureAnimationCategories
        self.ocrImageText = ocrImageText
        self.suppressedNotices = suppressedNotices
        self.showUpdateNotesOnLaunch = showUpdateNotesOnLaunch
        self.menuRecentItemCount = menuRecentItemCount
        self.secretMaskStyle = secretMaskStyle
    }

    public static let `default` = AppSettings(
        maxItems: 25,
        maxImageBytes: 10 * 1024 * 1024,
        maxInlineTextBytes: 4 * 1024 * 1024,
        // Opt-in. Damaged or missing settings land here too, so they never press a key.
        autoPasteEnabled: false,
        requireTouchIDOnOpen: false,
        requireTouchIDForCredentials: true,
        maskWhileRecording: false,
        idleLockSeconds: 0,
        categoryTTLs: [
            .text: .days(7),
            .link: .days(30),
            .image: .hours(24),
            .code: .days(7),
            .credential: .minutes(10),
            .data: .days(7),
            .video: .hours(24),
            .music: .hours(24),
            .personalInfo: .days(7),
            .color: .forever,
            .file: .days(30),
            .other: .days(7)
        ],
        deniedBundleIDs: defaultDeniedBundleIDs,
        syncEnabled: false,
        syncedCategories: [.text, .link, .image, .code, .color],
        pollingIdleHz: 1.0,
        pollingBoostHz: 4.0,
        pollingBoostSeconds: 5.0,
        // Folder-watch is OPT-IN (consent-first, CLAUDE.md §1/§6). A fresh install watches
        // nothing, so launch never probes a TCC-protected directory (~/Desktop) and never trips
        // a folder permission prompt at startup. The user enables it and picks the folder in
        // Settings ▸ Capture, where the OS prompt at that moment is the expected consent gesture.
        // (Clipboard image capture below stays opt-out: it needs no folder/permission grant.)
        screenshotAutoCaptureEnabled: false,
        watchedFolders: [],
        // Opt-out, not opt-in: clipboard screenshots are a core use case, so capture is on by
        // default. The user can disable it here or straight from an oversize/failure notice.
        captureClipboardImages: true,
        // Damaged or missing settings land here, so they never add a login item. `fresh` turns it on.
        launchAtLogin: false,
        previewPaneEnabled: true,
        rowDensity: .comfortable,
        typeIndicator: .chip,
        inlineActions: true,
        quickStripMode: false,
        pasteOnSelect: false,
        captureAnimationEnabled: true,
        // Every category animates by default, so the master toggle alone behaves exactly as it
        // did before ui-14; muting a category is an explicit opt-out.
        captureAnimationCategories: Set(PrimaryType.allCases),
        // Consent-first and cost-aware: recognizing text in every image is extra work
        // and extra derived content; the user opts in (CLAUDE.md §6 concealed-by-default).
        ocrImageText: false,
        // Nothing muted until the user explicitly checks "Don't show this again" on an advisory.
        suppressedNotices: [],
        // The notes pop on an upgrade by default; opt out in General settings. Defaulting
        // to true on absence is safe (unlike a capture toggle): it only shows a changelog.
        showUpdateNotesOnLaunch: true,
        // 5 recent clips in the menu by default; user-tunable 0...15 in General ▸ Menu bar.
        menuRecentItemCount: 5,
        // Damaged or missing settings land here, so no fragment may show (CLAUDE.md §6).
        // `fresh` holds the first-launch choice. The real secret length is never shown at all.
        secretMaskStyle: .hideAll
    )

    /// First launch and Reset All Settings only. Never a fallback for settings that can't be read.
    public static let fresh: AppSettings = {
        var settings = AppSettings.default
        settings.secretMaskStyle = .showTail
        // `LoginItemOffer` decides when macOS gets the item.
        settings.launchAtLogin = true
        return settings
    }()

    /// What Reset All Settings writes. A reset never applies a History limit that would remove records.
    public static func reset(from previous: AppSettings, awaitingSetup: Bool, limitRemovesRecords: Bool) -> AppSettings {
        var settings = AppSettings.fresh
        settings.launchAtLogin = previous.launchAtLogin
        if awaitingSetup { settings.setupState = .pending }
        if limitRemovesRecords { settings.maxItems = previous.maxItems }
        return settings
    }
}

public extension AppSettings {
    /// False in a build without automatic paste, where nothing may offer it.
    static var offersAutoPaste: Bool {
        #if COPYFROST_AUTO_PASTE
        true
        #else
        false
        #endif
    }

    /// What using an item does right now. Until macOS allows the key press CopyFrost only copies, so
    /// labels and icons follow this and not the saved choice.
    func pastes(allowed: Bool) -> Bool {
        Self.offersAutoPaste && autoPasteEnabled && allowed
    }

    mutating func restoreRowButtons() {
        historyRowButtons = Self.default.historyRowButtons
        menuRowButtons = Self.default.menuRowButtons
    }

    /// The ui-14 pulse gate: pulse only when the master animation is on AND this category is animated.
    /// Pure, so the menu-bar pulse decision is unit-tested without a status item. The master `&&` is
    /// first, so a muted master silences every category regardless of the set (the single off switch).
    func shouldAnimateCapture(for category: PrimaryType) -> Bool {
        captureAnimationEnabled && captureAnimationCategories.contains(category)
    }

    /// The menu switch changes nothing below it: no source choice, no folder list, no grant.
    func togglingScreenshotMaster() -> AppSettings {
        guard !mediaSources.isEmpty else { return self }
        var updated = self
        updated.captureMediaEnabled.toggle()
        return updated
    }

    /// One metadata-only "Setting changed: …" line per field that differs from `old`. Pure, so the
    /// feature-16 settings observer can emit it from the single `update(settings:)` choke point and
    /// the "every field is covered" guard is a unit test. Settings hold no clipboard content, so
    /// every line is metadata (field name + new value, deny-list/synced counts, folder names).
    ///
    /// `suppressedNotices` is deliberately NOT reported here: the suppress action is already recorded
    /// through the notice trail, so emitting it again would double the entry.
    func changeMessages(since old: AppSettings) -> [String] {
        var messages: [String] = []
        func note(_ message: String) { messages.append("Setting changed: \(message)") }
        func bool(_ name: String, _ oldValue: Bool, _ newValue: Bool) {
            if oldValue != newValue { note("\(name) \(newValue ? "on" : "off")") }
        }

        if old.maxItems != maxItems { note("History limit \(old.maxItems) to \(maxItems)") }
        if old.maxImageBytes != maxImageBytes {
            note("Image cap \(LogMessage.formatBytes(old.maxImageBytes)) to \(LogMessage.formatBytes(maxImageBytes))")
        }
        if old.maxInlineTextBytes != maxInlineTextBytes {
            note("Text cap \(LogMessage.formatBytes(old.maxInlineTextBytes)) to \(LogMessage.formatBytes(maxInlineTextBytes))")
        }
        if contentFont != old.contentFont { note("Content font changed") }
        if contentFontSize != old.contentFontSize { note("Content size \(contentFontSize) pt") }
        bool("Paste to the previous app", old.autoPasteEnabled, autoPasteEnabled)
        bool("Touch ID on open", old.requireTouchIDOnOpen, requireTouchIDOnOpen)
        bool("Touch ID for credentials", old.requireTouchIDForCredentials, requireTouchIDForCredentials)
        bool("Mask while recording", old.maskWhileRecording, maskWhileRecording)
        bool("Manual masking option", old.manualMaskingEnabled, manualMaskingEnabled)
        bool("Mask records", old.maskRecords, maskRecords)
        if credentialRevealPolicy != old.credentialRevealPolicy { note("Reveal policy changed") }
        bool("Lock on screen lock", old.lockOnScreenLock, lockOnScreenLock)
        bool("Renew after paste", old.promoteAfterPaste, promoteAfterPaste)
        bool("Menu paste on click", old.menuPasteOnSelect, menuPasteOnSelect)
        bool("Peek on click", old.peekOnClick, peekOnClick)
        bool("History thumbnails", old.showImageThumbnails, showImageThumbnails)
        if quickStripRows != old.quickStripRows { note("Quick strip row limit changed") }
        bool("Quick strip type icons", old.quickStripShowsIcons, quickStripShowsIcons)
        if appAppearance != old.appAppearance { note("App appearance changed") }
        if iconAppearance != old.iconAppearance { note("Icon appearance changed") }
        if menuIconPreset != old.menuIconPreset { note("Menu bar icon set changed") }
        bool("Wrap filters", old.wrapFilters, wrapFilters)
        bool("Allow multiple filter matches", old.allowMultipleFilterMatches, allowMultipleFilterMatches)
        if setupState != old.setupState { note("Setup status changed") }
        bool("Capture media", old.captureMediaEnabled, captureMediaEnabled)
        if activitySelections != old.activitySelections { note("Activity selections changed") }
        if customHistoryFilters != old.customHistoryFilters { note("Custom filters changed") }
        if exportFolderBookmark != old.exportFolderBookmark { note("Default export folder changed") }
        if exportTextPreference != old.exportTextPreference { note("Export text format changed") }
        bool("Render Markdown", old.renderMarkdown, renderMarkdown)
        bool("Video capture", old.captureVideo, captureVideo)
        bool("Audio capture", old.captureAudio, captureAudio)
        bool("File capture", old.captureFiles, captureFiles)
        if proxyPolicy != old.proxyPolicy { note("Proxy policy changed") }
        if shortcuts != old.shortcuts { note("Local shortcuts changed") }
        if old.idleLockSeconds != idleLockSeconds { note("Idle lock \(old.idleLockSeconds)s to \(idleLockSeconds)s") }

        for type in PrimaryType.allCases where old.categoryTTLs[type] != categoryTTLs[type] {
            note("\(type.rawValue) TTL \(Self.ttlDescription(old.categoryTTLs[type])) to \(Self.ttlDescription(categoryTTLs[type]))")
        }

        if old.deniedBundleIDs != deniedBundleIDs {
            let added = deniedBundleIDs.subtracting(old.deniedBundleIDs).count
            let removed = old.deniedBundleIDs.subtracting(deniedBundleIDs).count
            note("Deny list +\(added) -\(removed)")
        }
        bool("Sync", old.syncEnabled, syncEnabled)
        if old.syncedCategories != syncedCategories {
            let added = syncedCategories.subtracting(old.syncedCategories).count
            let removed = old.syncedCategories.subtracting(syncedCategories).count
            note("Synced categories +\(added) -\(removed)")
        }
        if old.pollingIdleHz != pollingIdleHz { note("Idle polling \(old.pollingIdleHz) to \(pollingIdleHz) Hz") }
        if old.pollingBoostHz != pollingBoostHz { note("Boost polling \(old.pollingBoostHz) to \(pollingBoostHz) Hz") }
        if old.pollingBoostSeconds != pollingBoostSeconds { note("Boost window \(old.pollingBoostSeconds)s to \(pollingBoostSeconds)s") }
        bool("Watch video folders", old.watchFolderVideos, watchFolderVideos)
        bool("Watch image folders", old.screenshotAutoCaptureEnabled, screenshotAutoCaptureEnabled)

        if old.watchedFolders != watchedFolders {
            let oldIDs = Set(old.watchedFolders.map(\.id))
            let newIDs = Set(watchedFolders.map(\.id))
            let added = newIDs.subtracting(oldIDs).count
            let removed = oldIDs.subtracting(newIDs).count
            if added + removed > 0 { note("Watched image folders +\(added) -\(removed)") }
        }
        if old.watchedVideoFolders != watchedVideoFolders {
            let oldIDs = Set(old.watchedVideoFolders.map(\.id))
            let newIDs = Set(watchedVideoFolders.map(\.id))
            let added = newIDs.subtracting(oldIDs).count
            let removed = oldIDs.subtracting(newIDs).count
            if added + removed > 0 { note("Watched video folders +\(added) -\(removed)") }
        }
        bool("Clipboard image capture", old.captureClipboardImages, captureClipboardImages)
        bool("Launch at login", old.launchAtLogin, launchAtLogin)
        bool("Preview pane", old.previewPaneEnabled, previewPaneEnabled)
        if old.rowDensity != rowDensity { note("Row density \(old.rowDensity.rawValue) to \(rowDensity.rawValue)") }
        if old.typeIndicator != typeIndicator { note("Type indicator \(old.typeIndicator.rawValue) to \(typeIndicator.rawValue)") }
        bool("Inline actions", old.inlineActions, inlineActions)
        if historyRowButtons != old.historyRowButtons { note("History row buttons changed") }
        if menuRowButtons != old.menuRowButtons { note("Menu row buttons changed") }
        bool("Quick strip mode", old.quickStripMode, quickStripMode)
        bool("Paste on select", old.pasteOnSelect, pasteOnSelect)
        if stripPasteOnClick != old.stripPasteOnClick || stripAutomaticPeek != old.stripAutomaticPeek {
            note("Quick strip click " + (stripAutomaticPeek ? "opens Peek" : stripPasteOnClick ? "pastes" : "selects"))
        }
        bool("Capture animation", old.captureAnimationEnabled, captureAnimationEnabled)
        if old.captureAnimationCategories != captureAnimationCategories {
            let added = captureAnimationCategories.subtracting(old.captureAnimationCategories).count
            let removed = old.captureAnimationCategories.subtracting(captureAnimationCategories).count
            note("Animated categories +\(added) -\(removed)")
        }
        bool("OCR image text", old.ocrImageText, ocrImageText)
        bool("Show update notes on launch", old.showUpdateNotesOnLaunch, showUpdateNotesOnLaunch)
        if old.menuRecentItemCount != menuRecentItemCount {
            note("Menu recent items \(old.menuRecentItemCount) to \(menuRecentItemCount)")
        }
        if old.secretMaskStyle != secretMaskStyle {
            note("Secret mask style \(old.secretMaskStyle.rawValue) to \(secretMaskStyle.rawValue)")
        }

        return messages
    }

    /// Human, content-free rendering of a category TTL for the settings-change line.
    private static func ttlDescription(_ option: TTLOption?) -> String {
        guard let option else { return "default" }
        switch option {
        case .seconds(let s): return "\(s)s"
        case .minutes(let m): return "\(m)m"
        case .hours(let h): return "\(h)h"
        case .days(let d): return "\(d)d"
        case .weeks(let w): return "\(w)w"
        case .months(let m): return "\(m)mo"
        case .forever: return "Never"
        }
    }
}

/// Row height/spacing in the history panel. ui-01 wires this to row padding; the
/// full per-density layouts live in ui-04.
public enum RowDensity: String, Codable, Hashable, Sendable, CaseIterable {
    case compact, comfortable, rich
}

/// How a row signals its category: an icon chip (shipped), a leading color bar (ui-04), or
/// nothing at all (`none`, a plain text-only list). The field is the source of truth.
public enum TypeIndicator: String, Codable, Hashable, Sendable, CaseIterable {
    case chip, bar, none
}

/// feature-17: how a masked secret's row/detail rendering partially identifies the underlying
/// value. `.hideAll` (every fallback) shows no fragment; the other three reveal a head and/or tail
/// substring, gated by `SecretMaskPolicy`'s short-secret guard. String-raw so it round-trips
/// through `AppSettings`' JSON blob.
public enum SecretMaskStyle: String, Codable, CaseIterable, Sendable {
    case hideAll, showTail, showHead, showEnds
}

public enum TTLOption: Codable, Hashable, Sendable {
    case seconds(Int)
    case minutes(Int)
    case hours(Int)
    case days(Int)
    case weeks(Int)
    case months(Int)
    case forever

    public var isValid: Bool {
        if case .months(let count) = self { return (1...12).contains(count) }
        if case .forever = self { return true }
        guard let seconds = ttl() else { return false }
        return (1...31_536_000).contains(seconds)
    }

    /// The same reference date is used for duration and expiry so calendar months remain exact.
    public func expiration(from date: Date, calendar: Calendar = .current) -> Date? {
        guard let seconds = ttl(from: date, calendar: calendar) else { return nil }
        return date.addingTimeInterval(seconds)
    }

    public func ttl() -> TimeInterval? { ttl(from: Date()) }

    public func ttl(from date: Date, calendar: Calendar = .current) -> TimeInterval? {
        switch self {
        case .seconds(let s): return TimeInterval(s)
        case .minutes(let m): return TimeInterval(m) * 60
        case .hours(let h): return TimeInterval(h) * 3600
        case .days(let d): return TimeInterval(d) * 86400
        case .weeks(let w): return TimeInterval(w) * 604800
        case .months(let count):
            guard (1...12).contains(count),
                  let deadline = calendar.date(byAdding: .month, value: count, to: date) else { return 0 }
            return deadline.timeIntervalSince(date)
        case .forever: return nil
        }
    }
}
