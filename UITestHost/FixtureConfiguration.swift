// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import CopyFrostCore
import CopyFrostUI
import CryptoKit

struct FixtureConfiguration {
    enum Failure: Error { case invalidLaunch, inconsistentSeed }
    enum Scene: String {
        case keyboard, empty, history, peek, resize, strip, menu, recent, about, permissions, notices, proxies
        case terminalReview = "terminal-review"
        case colorReview = "color-review"
        case jsonReview = "json-review"
        case textReview = "text-review"
        case invalidReview = "invalid-review"
        case expiration
        case pasteSlots = "paste-slots"
        case imagePreview = "image-preview"
        case imageCompact = "image-compact"
        case imageRich = "image-rich"
        case videoPreview = "video-preview"
        case audioPreview = "audio-preview"
        case pdfPreview = "pdf-preview"
        case mediaStrip = "media-strip"
        case mediaMenu = "media-menu"
        case captureMenu = "capture-menu"
        case editableFile = "editable-file"
        case linkPreview = "link-preview"
        case proxyHistory = "proxy-history"
        case firstUse = "first-use"
        case general = "settings-general"
        case view = "settings-view"
        case capture = "settings-capture"
        case cleanup = "settings-cleanup"
        case security = "settings-security"
        case transforms = "settings-transforms"
        case filters = "settings-filters"
        case activities = "settings-activities"
        case filterEditor = "filter-editor"
        case keyboardSettings = "settings-keyboard"
        case telemetry = "settings-telemetry"
        case logs = "settings-logs"
        case permissionsSettings = "settings-permissions"
        case colorPreview = "color-preview"
        case codePreview = "code-preview"
        case markdownPreview = "markdown-preview"
        case codeEditor = "code-editor"
        case markdownEditor = "markdown-editor"
        case textEditor = "text-editor"

        var section: SettingsSection? {
            switch self {
            case .general: .general
            case .view: .view
            case .capture: .capture
            case .cleanup: .cleanup
            case .security: .security
            case .transforms: .transforms
            case .filters: SettingsSection(rawValue: "filters")
            case .activities: SettingsSection(rawValue: "activities")
            case .keyboardSettings: .keyboard
            case .permissions, .permissionsSettings: .permissions
            case .telemetry: SettingsSection(rawValue: "telemetry")
            case .logs: .logs
            default: nil
            }
        }

        var opensEditor: Bool {
            self == .codeEditor || self == .markdownEditor || self == .textEditor
        }

        var document: (PrimaryType, String)? {
            switch self {
            case .colorPreview: (.color, "#0A84FF")
            case .linkPreview: (.link, FixtureHistory.reviewAddress)
            case .codePreview, .codeEditor:
                (.code, """
                struct Trail {
                    let name: String
                    let distance: Int

                    var caption: String {
                        return name + " · " + String(distance) + " km"
                    }
                }
                """)
            case .markdownPreview, .markdownEditor:
                (.text, """
                # Ridge walk

                Meet at the **lake** before sunrise.

                ## Packing list
                - [x] Trail map
                - [ ] Water
                - [ ] Notebook

                > Leave the trail as you found it.
                """)
            case .textEditor:
                (.text, "Trail notes\n\nThe eastern path follows the lake to the ridge.")
            default: nil
            }
        }

        var includesMedia: Bool {
            switch self {
            case .imagePreview, .imageCompact, .imageRich, .videoPreview, .audioPreview, .pdfPreview,
                 .mediaStrip, .mediaMenu, .proxyHistory, .editableFile: true
            default: false
            }
        }

        var detailedPanel: Bool {
            document != nil || (includesMedia && self != .mediaStrip && self != .mediaMenu)
        }

        var panel: Bool {
            switch self {
            case .keyboard, .empty, .history, .peek, .resize, .strip, .notices, .expiration, .pasteSlots: true
            default: detailedPanel || self == .mediaStrip
            }
        }
    }

    let scene: Scene
    let appearance: String
    let after: Bool
    let rows: Int
    let stripCount: Int?
    let largeContent: Bool
    let legacyMedia: Bool
    enum Comparison: String {
        case allProxies, filterProxies, inBin, deleted, unavailable, stripProxies, stripStatus
        case mixed, secret, personal, document, plainFile, swift, python, html, yaml, xml, json
        case stripPeek, later, third, fourth, oneRow, photo, manualCopy
        case setBasic, setCode, setAI, setDocs, setWriting, setData, setDesign, setVideo, setAudio, setMedia

        var activity: (name: String, filter: String, type: PrimaryType)? {
            switch self {
            case .setBasic: ("basic", "all", .text)
            case .setCode: ("code", "code", .code)
            case .setAI: ("ai", "prompt", .text)
            case .setDocs: ("docs", "documents", .file)
            case .setWriting: ("writing", "notes", .text)
            case .setData: ("data", "data", .data)
            case .setDesign: ("design", "image", .image)
            case .setVideo: ("video", "video", .video)
            case .setAudio: ("audio", "audio", .music)
            case .setMedia: ("media", "media", .video)
            default: nil
            }
        }

        var usesReferences: Bool {
            switch self {
            case .allProxies, .filterProxies, .inBin, .deleted, .unavailable, .stripProxies, .stripStatus: true
            default: false
            }
        }

        var sample: Int {
            switch self {
            case .allProxies, .filterProxies, .stripProxies, .deleted, .json: 2
            case .inBin, .unavailable, .stripStatus, .plainFile: 1
            case .mixed: 8
            case .secret: 6
            case .personal: 7
            case .document, .later: 9
            case .swift: 10
            case .html: 11
            case .yaml: 12
            case .xml: 13
            case .python: 14
            case .third: 18
            case .fourth: 53
            case .oneRow, .setBasic, .setWriting, .manualCopy: 0
            case .setCode: 12
            case .setAI: 4
            case .setDocs: 9
            case .setData: 16
            case .setDesign, .photo, .stripPeek: 3
            case .setVideo, .setMedia: 5
            case .setAudio: 14
            }
        }
    }

    let comparison: Comparison?
    let menuAlerts: Bool
    let followsSystem: Bool
    let listOnly: Bool
    let wrapFilters: Bool
    let emptySearch: Bool
    let wildcardSearch: Bool
    let recipeOptions: Bool
    let historyFull: Bool
    let setupSkipped: Bool
    let filtered: Bool
    let noIcons: Bool
    let noThumbnails: Bool
    let recording: Bool
    let masked: Bool
    let locked: Bool
    let menuOnlyLock: Bool
    let gateOnly: Bool
    let spacePeek: Bool
    let gallery: Bool
    /// Screenshots only: the records, stored choices and desktop of the design. UI tests keep the plain fixture.
    let design: Bool
    let steps: String?
    let paused: Bool
    let largeHistory: Bool
    let fallbackPanes: Bool
    let libraryExamples: Bool
    let manualDelivery: Bool
    let expireOriginal: Bool
    let shiftPeek: Bool
    let pasteOnClick: Bool
    /// Pictures only: Paste into active app is on, and the buttons say Paste.
    let autoPaste: Bool
    let smallSettings: Bool
    let restrictedResult: Bool
    /// Pictures only: the JSON item after Replace item… in JSON pretty-print.
    let tidy: Bool
    let rowChoices: Bool
    let minimalMaskButtons: Bool
    let unversioned: Bool
    let missingNotes: Bool
    let revealCycle: Bool
    let tallPhoto: Bool
    let damaged: Bool
    let recordsOpenMenus: Bool
    let settingsOffset: Int?
    let settingsPart: String?
    /// Chosen in the popup already, so the row that asks for a restart shows.
    let language: String?
    let originalStatus: FileAvailability?
    let sample: ReviewSample?
    var loadsMedia: Bool { scene.includesMedia || gallery }

    init(process: ProcessInfo = .processInfo) throws {
        let arguments = process.arguments
        var flags: Set<String> = []
        var values: [String: String] = [:]
        for (index, key) in arguments.enumerated() where key.hasPrefix("--fixture-") {
            guard flags.insert(key).inserted else { throw Failure.invalidLaunch }
            switch key {
            case "--fixture-appearance", "--fixture-scene", "--fixture-state", "--fixture-strip-rows", "--fixture-original",
                 "--fixture-strip-count", "--fixture-scroll", "--fixture-match", "--fixture-part", "--fixture-steps",
                 "--fixture-sample", "--fixture-language":
                guard arguments.indices.contains(index + 1) else { throw Failure.invalidLaunch }
                values[key] = arguments[index + 1]
            case "--fixture-filtered", "--fixture-no-icons", "--fixture-recording", "--fixture-mask",
                 "--fixture-locked", "--fixture-menu-auth", "--fixture-space-peek", "--fixture-gallery", "--fixture-shift-peek",
                 "--fixture-paste-click", "--fixture-auto-paste", "--fixture-small-settings", "--fixture-gate-only",
                 "--fixture-restricted-result", "--fixture-row-buttons", "--fixture-no-thumbnails", "--fixture-mask-pair",
                 "--fixture-unversioned", "--fixture-missing-notes", "--fixture-reveal-cycle", "--fixture-tidy",
                 "--fixture-large-content", "--fixture-legacy-media",
                 "--fixture-manual-delivery", "--fixture-expire-original",
                 "--fixture-library", "--fixture-pane-fallback",
                 "--fixture-history-full", "--fixture-setup-skipped", "--fixture-system-theme",
                 "--fixture-list-only", "--fixture-wrap-filters", "--fixture-no-match", "--fixture-menu-alerts",
                 "--fixture-wildcard", "--fixture-recipe-options", "--fixture-design", "--fixture-paused",
                 "--fixture-large-history", "--fixture-tall-photo", "--fixture-record-menus", "--fixture-damaged": break
            default: throw Failure.invalidLaunch
            }
        }
        let requested = values["--fixture-scene"] ?? process.environment["COPYFROST_UI_SCENE"] ?? "keyboard"
        let state = values["--fixture-state"] ?? "before"
        let style = values["--fixture-appearance"] ?? "system"
        guard let scene = Scene(rawValue: requested), ["before", "after"].contains(state),
              ["system", "light", "dark"].contains(style),
              let rows = Int(values["--fixture-strip-rows"] ?? "1"), (1...4).contains(rows)
        else { throw Failure.invalidLaunch }
        if (scene == .filters || scene == .activities) && scene.section == nil { throw Failure.invalidLaunch }
        if let status = values["--fixture-original"] {
            guard scene == .proxyHistory, let availability = FileAvailability(rawValue: status) else {
                throw Failure.invalidLaunch
            }
            originalStatus = availability
        } else {
            originalStatus = nil
        }
        if let name = values["--fixture-sample"] {
            guard scene == .textReview, let found = ReviewSample(rawValue: name) else { throw Failure.invalidLaunch }
            sample = found
        } else {
            sample = nil
        }
        gallery = flags.contains("--fixture-gallery")
        if let key = values["--fixture-match"] {
            guard gallery, let selected = Comparison(rawValue: key) else { throw Failure.invalidLaunch }
            guard !flags.contains("--fixture-mask"), !flags.contains("--fixture-locked") else { throw Failure.invalidLaunch }
            if selected.activity != nil && scene != .history { throw Failure.invalidLaunch }
            comparison = selected
        } else { comparison = nil }
        design = flags.contains("--fixture-design")
        steps = values["--fixture-steps"]
        paused = flags.contains("--fixture-paused")
        largeHistory = flags.contains("--fixture-large-history")
        if steps != nil && !design || paused && (!design || scene != .menu) ||
            largeHistory && (!design || scene != .cleanup) { throw Failure.invalidLaunch }
        libraryExamples = flags.contains("--fixture-library")
        fallbackPanes = flags.contains("--fixture-pane-fallback")
        if libraryExamples && scene != .transforms || fallbackPanes && scene != .general { throw Failure.invalidLaunch }
        manualDelivery = flags.contains("--fixture-manual-delivery")
        expireOriginal = flags.contains("--fixture-expire-original")
        if manualDelivery && ![Scene.menu, .proxies, .proxyHistory].contains(scene) { throw Failure.invalidLaunch }
        if expireOriginal {
            guard gallery, scene == .proxyHistory, comparison == .filterProxies,
                  !manualDelivery, originalStatus == nil else { throw Failure.invalidLaunch }
        }
        if let number = values["--fixture-strip-count"] {
            guard gallery, scene == .mediaStrip, let count = Int(number), (7...54).contains(count)
            else { throw Failure.invalidLaunch }
            stripCount = count
        } else { stripCount = nil }
        largeContent = flags.contains("--fixture-large-content")
        legacyMedia = flags.contains("--fixture-legacy-media")
        if legacyMedia && scene != .capture && scene != .captureMenu { throw Failure.invalidLaunch }
        historyFull = flags.contains("--fixture-history-full")
        setupSkipped = flags.contains("--fixture-setup-skipped")
        menuAlerts = flags.contains("--fixture-menu-alerts")
        if menuAlerts && (!gallery || scene != .menu) { throw Failure.invalidLaunch }
        followsSystem = flags.contains("--fixture-system-theme")
        listOnly = flags.contains("--fixture-list-only")
        wrapFilters = flags.contains("--fixture-wrap-filters")
        emptySearch = flags.contains("--fixture-no-match")
        wildcardSearch = flags.contains("--fixture-wildcard")
        recipeOptions = flags.contains("--fixture-recipe-options")
        if (historyFull || setupSkipped) && ![.menu, .history, .capture, .cleanup].contains(scene) { throw Failure.invalidLaunch }
        if (listOnly || wrapFilters) && scene != .peek { throw Failure.invalidLaunch }
        if (emptySearch || wildcardSearch) && (scene != .history || !gallery) { throw Failure.invalidLaunch }
        if recipeOptions && scene != .transforms { throw Failure.invalidLaunch }
        tallPhoto = flags.contains("--fixture-tall-photo")
        if tallPhoto && (!gallery || scene != .peek) { throw Failure.invalidLaunch }
        damaged = flags.contains("--fixture-damaged")
        if damaged && (!gallery || scene != .history) { throw Failure.invalidLaunch }
        recordsOpenMenus = flags.contains("--fixture-record-menus")
        if recordsOpenMenus && (!gallery || !scene.panel) { throw Failure.invalidLaunch }
        if let part = values["--fixture-part"] {
            guard gallery, let section = scene.section, !recipeOptions,
                  SettingsView.hasPart(part, in: section) else { throw Failure.invalidLaunch }
            settingsPart = part
        } else {
            settingsPart = nil
        }
        language = values["--fixture-language"]
        if language != nil && settingsPart != "startup" { throw Failure.invalidLaunch }
        if let position = values["--fixture-scroll"] {
            guard gallery, scene.section != nil, let offset = Int(position), (0...20_000).contains(offset)
            else { throw Failure.invalidLaunch }
            settingsOffset = offset
        } else {
            settingsOffset = nil
        }
        revealCycle = flags.contains("--fixture-reveal-cycle")
        if revealCycle {
            guard gallery, scene == .expiration, !flags.contains("--fixture-mask"),
                  !flags.contains("--fixture-recording"), !flags.contains("--fixture-locked")
            else { throw Failure.invalidLaunch }
        }
        unversioned = flags.contains("--fixture-unversioned")
        missingNotes = flags.contains("--fixture-missing-notes")
        if unversioned || missingNotes {
            guard unversioned != missingNotes, scene == .about || scene == .menu else { throw Failure.invalidLaunch }
        }
        rowChoices = flags.contains("--fixture-row-buttons")
        self.scene = scene
        self.rows = rows
        appearance = style
        after = state == "after"
        filtered = flags.contains("--fixture-filtered")
        noIcons = flags.contains("--fixture-no-icons")
        noThumbnails = flags.contains("--fixture-no-thumbnails")
        recording = flags.contains("--fixture-recording")
        masked = flags.contains("--fixture-mask")
        minimalMaskButtons = flags.contains("--fixture-mask-pair")
        if minimalMaskButtons && (scene != .history || !masked) { throw Failure.invalidLaunch }
        gateOnly = flags.contains("--fixture-gate-only")
        menuOnlyLock = flags.contains("--fixture-menu-auth")
        if menuOnlyLock && (scene != .menu || gateOnly || flags.contains("--fixture-locked")) {
            throw Failure.invalidLaunch
        }
        locked = flags.contains("--fixture-locked") || gateOnly || menuOnlyLock
        shiftPeek = flags.contains("--fixture-shift-peek")
        spacePeek = flags.contains("--fixture-space-peek") || shiftPeek
        autoPaste = flags.contains("--fixture-auto-paste")
        pasteOnClick = flags.contains("--fixture-paste-click")
        smallSettings = flags.contains("--fixture-small-settings")
        restrictedResult = flags.contains("--fixture-restricted-result")
        tidy = flags.contains("--fixture-tidy")
        if restrictedResult && scene != .terminalReview { throw Failure.invalidLaunch }
        if filtered && (masked || locked || (scene != .history && scene != .resize)) {
            throw Failure.invalidLaunch
        }
    }

    @MainActor func configureAppearance() {
        switch appearance {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
        // Only this test process simulates the desktop. The production per-window policy
        // still handles the app's own System, Light and Dark choice.
        CopyFrostAppearance.shared.apply(settings)
    }

    private var sampleUsage: Bool { scene == .telemetry && after }

    #if COPYFROST_TELEMETRY
    /// Fictional totals for the Telemetry layout. Nothing is read from a clipboard or history.
    @MainActor private static func seedUsage() {
        let usage = DebugUsage.shared
        usage.setEnabled(true)
        let copies: [(PrimaryType, Int)] = [(.text, 120), (.link, 46), (.image, 55), (.code, 42), (.data, 27),
                                            (.file, 23), (.color, 4), (.video, 28), (.music, 1)]
        for (kind, total) in copies {
            for _ in 0..<total { usage.countCopy(kind) }
        }
        for (index, feature) in DebugUsage.Feature.allCases.enumerated() where feature != .copy && feature != .move {
            for _ in 0..<(index + 1) { usage.count(feature) }
        }
    }
    #endif

    @MainActor func configureSession() throws {
        configureAppearance()
        guard scene.section != nil || scene.detailedPanel else { return }
        // Override only this launch, including a previous fixture's sidebar or consent setting.
        let defaults = UserDefaults.standard
        let domain = UserDefaults.argumentDomain
        var overrides = defaults.volatileDomain(forName: domain)
        if let section = scene.section {
            guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else { throw Failure.invalidLaunch }
            // Only initialize the synthetic host's selection. Putting it into NSArgumentDomain
            // would override every subsequent sidebar click and keyboard navigation.
            overrides.removeValue(forKey: SettingsSection.selectionDefaultsKey)
            defaults.set(section.rawValue, forKey: SettingsSection.selectionDefaultsKey)
            // Drop the sample of an earlier launch before the shared counter reads it.
            defaults.removeObject(forKey: "ai.copyfrost.debug.usage.enabled")
            defaults.removeObject(forKey: "ai.copyfrost.debug.usage.totals")
            overrides.removeValue(forKey: "ai.copyfrost.debug.usage.enabled")
            if !sampleUsage { overrides["ai.copyfrost.debug.usage.enabled"] = false }
        }
        if scene.detailedPanel && !gallery {
            overrides["history.geometry.wide"] = ""
            overrides["history.geometry.split"] = 310.0
        }
        if defaults.volatileDomainNames.contains(domain) {
            defaults.removeVolatileDomain(forName: domain)
        }
        defaults.setVolatileDomain(overrides, forName: domain)
        if sampleUsage {
            #if COPYFROST_TELEMETRY
            Self.seedUsage()
            #endif
        } else if let section = scene.section {
            guard defaults.string(forKey: SettingsSection.selectionDefaultsKey) == section.rawValue,
                  !defaults.bool(forKey: "ai.copyfrost.debug.usage.enabled") else { throw Failure.invalidLaunch }
            #if COPYFROST_TELEMETRY
            // The production pane uses the shared object. Disable opt-in without mutating consent.
            guard !DebugUsage.shared.enabled else { throw Failure.invalidLaunch }
            DebugUsage.shared.setLocked(true)
            #endif
        }
    }

    var settings: AppSettings {
        var settings = design ? AppSettings.fresh : .default
        if !followsSystem, let choice = AppearanceChoice(rawValue: appearance) { settings.appAppearance = choice }
        if ![.capture, .permissions].contains(scene.section) { settings.deniedBundleIDs = [] }
        if setupSkipped { settings.setupState = .skipped }
        if scene == .captureMenu { settings.captureMediaEnabled = !after }
        if largeContent { settings.contentFont = .serif; settings.contentFontSize = 20 }
        if legacyMedia {
            settings.captureVideo = false
            settings.screenshotAutoCaptureEnabled = true
            settings.watchFolderVideos = false
            // A display-only selection. No real bookmark, folder access or watcher is used.
            settings.watchedFolders = [WatchedFolder(displayName: "Desktop", bookmarkData: Data())]
        }
        settings.previewPaneEnabled = scene == .history || scene == .resize || scene == .expiration ||
            scene.detailedPanel || (scene == .view && !after) || (gallery && scene == .empty) ||
            (design && scene == .notices)
        if scene == .markdownPreview { settings.renderMarkdown = !after }
        settings.peekOnClick = !listOnly && (scene == .peek || (scene == .view && after) || spacePeek)
        settings.wrapFilters = wrapFilters
        // A picture for the design comparison starts like a new install, which only copies. The
        // interaction tests check Paste unless they ask for Copy.
        settings.autoPasteEnabled = design ? pasteOnClick || autoPaste || comparison == .manualCopy
            : comparison != .manualCopy && !manualDelivery
        if fallbackPanes {
            settings.activitySelections.filters = "writing"
            settings.activitySelections.transforms = "docs"
            settings.activitySelections.selectedActivities = ["code", "ai"]
        }
        if let activity = comparison?.activity {
            settings.activitySelections.selectedActivities = activity.name == "basic" ? [] : [activity.name]
            settings.activitySelections.filters = activity.name
            settings.activitySelections.transforms = activity.name
        }
        settings.pasteOnSelect = pasteOnClick
        // Fixtures keep clicks selecting unless a scene asks for delivery. The product default is Paste on click.
        settings.stripPasteOnClick = pasteOnClick
        settings.menuPasteOnSelect = pasteOnClick
        // The View pane shows the choice itself, so its pictures keep the product default.
        if design && (scene == .view || scene == .mediaStrip || scene == .strip) { settings.stripPasteOnClick = AppSettings.default.stripPasteOnClick }
        if shiftPeek { settings.shortcuts.bindings[.peek] = LocalShortcut(key: "space", modifiers: .shift) }
        settings.quickStripMode = scene == .strip || scene == .mediaStrip
        if scene == .imageCompact { settings.rowDensity = .compact }
        if scene == .imageRich { settings.rowDensity = .rich }
        settings.quickStripRows = rows
        settings.quickStripShowsIcons = !noIcons
        settings.showImageThumbnails = !noThumbnails
        settings.inlineActions = true
        if minimalMaskButtons {
            settings.historyRowButtons[.pin] = false
            settings.historyRowButtons[.more] = false
        }
        // Only the in-memory countdown scene can opt into this local interaction.
        // No production authentication preference is read or changed.
        if revealCycle { settings.requireTouchIDForCredentials = false }
        // The revealed-Secret picture has nobody to answer a macOS prompt; the record is synthetic.
        if design && steps == "press:Reveal…" { settings.requireTouchIDForCredentials = false }
        if rowChoices {
            settings.historyRowButtons[.moveToSecrets] = false
            settings.historyRowButtons[.delete] = false
            settings.menuRowButtons[.transform] = false
            settings.menuRowButtons[.pin] = false
        }
        if scene == .security && after {
            settings.lockOnScreenLock = true
            settings.credentialRevealPolicy = .everyTime
        }
        return settings
    }

    var notices: [UserNotice] {
        if gallery && scene == .empty { return [] }
        if gallery && (scene == .notices || menuAlerts) {
            let folder = UserNotice.watchedFolderAccessLost(folderID: UUID(), folderDisplayName: "Example screenshots")
            // The design lists one error and two warnings.
            let failed = design ? [UserNotice.captureFailed(reason: .storeWrite)] : []
            return after ? [folder] : failed + [folder, .oversizedImage(limitBytes: 10_000_000)]
        }
        // The design's setup reminder has the permission already.
        if design && scene == .firstUse { return [] }
        return switch scene {
        case .empty, .firstUse: [.screenRecordingNeeded()]
        case .notices: after ? [.clipboardAccessNeeded()] : [.screenRecordingNeeded(), .clipboardAccessNeeded()]
        default: []
        }
    }
}

/// All identities, ordering, content and relative ages are independent of insertion timing.
@MainActor
final class FixtureHistory {
    nonisolated static let reviewAddress = "https://example.org/review/42"
    let store: ClipStore
    let query: HistoryQuery
    let options: FixtureConfiguration
    let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
    var ids: [UUID] = []
    private(set) var originals: FixtureOriginals?

    func makeOriginals(_ media: [FixtureMedia]) throws -> [FixtureMedia] {
        let sources = try FixtureOriginals()
        originals = sources
        return try sources.references(media)
    }

    func makeOriginal(_ media: FixtureMedia, named name: String) throws -> FixtureMedia {
        let sources = try FixtureOriginals()
        originals = sources
        return try sources.reference(media, named: name)
    }

    init(options: FixtureConfiguration) throws {
        self.options = options
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        self.store = store
        query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
    }

    func seed() async throws {
        guard options.scene != .empty, options.scene != .firstUse,
              options.scene.section == nil, options.scene != .about,
              ![.terminalReview, .colorReview, .jsonReview, .textReview, .invalidReview, .filterEditor].contains(options.scene)
        else { return }
        if options.scene == .editableFile {
            let files = try FixtureOriginals()
            originals = files
            guard let photo = try FixtureMedia.examples(for: .proxyHistory).first else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
            let document = try files.document(markdown: options.comparison != .plainFile)
            for (index, sample) in [photo, document].enumerated() {
                guard let ref = sample.reference else { throw FixtureConfiguration.Failure.inconsistentSeed }
                let value = ContentRef(uti: sample.uti, storage: .inline(sample.bytes), byteSize: sample.bytes.count)
                let item = ClipItem(contentRefs: [value], primaryType: sample.type, sourceAppName: "Finder",
                                    capturedAt: Date().addingTimeInterval(-Double(index + 1) * 60),
                                    byteSize: sample.bytes.count,
                                    contentHash: sample.uti == PasteboardUTI.originalFile
                                        ? ref.originalFingerprint(using: crypto) : ref.fingerprint(using: crypto),
                                    encryption: EncryptionMetadata(keyID: crypto.keyID))
                try await store.insert(item)
                ids.append(item.id)
            }
            return
        }
        if options.gallery && options.scene == .expiration {
            try await seedCountdown()
            return
        }
        if options.gallery && (![.keyboard, .pasteSlots, .proxyHistory].contains(options.scene)
                                || options.comparison?.usesReferences == true) {
            try await seedGallery()
            return
        }
        let now = Date()
        var samples: [(PrimaryType, String)] = [
            (.text, "alpine lake"), (.text, "river bend"), (.text, "meadow trail"), (.text, "cedar grove")
        ]
        if let document = options.scene.document { samples[0] = document }
        if options.scene != .keyboard {
            samples += [
                (.color, "#0A84FF"), (.link, "https://example.invalid/field-notes"),
                (.code, "let count = 42"), (.data, #"{"weather":"clear"}"#),
                (.text, "marsh grass"), (.text, "cedar ridge"), (.credential, "synthetic covered record"),
                (.text, "sunrise map"), (.text, "# Field notes\n\nA **quiet** trail.")
            ]
            if options.scene == .colorPreview { samples[4] = (.color, "#854DCC") }
            for number in 14...30 { samples.append((.text, "Observation \(number)")) }
        }
        let media = try FixtureMedia.examples(for: options.scene)
        for (index, sample) in samples.enumerated() {
            let (type, text) = sample
            let suffix = String(format: "%012d", index + 1)
            guard let id = UUID(uuidString: "C0FFEE00-0000-4000-8000-" + suffix) else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
            ids.append(id)
            if media.indices.contains(index) {
                let item = media[index]
                let value = ContentRef(uti: item.uti, storage: .inline(item.bytes), byteSize: item.bytes.count)
                try await store.insert(ClipItem(
                    id: id, contentRefs: [value], primaryType: item.type, sourceAppName: "Field Notes",
                    capturedAt: now.addingTimeInterval(-TimeInterval((index + 1) * 60)),
                    expiresAt: now.addingTimeInterval(86_400), byteSize: item.bytes.count,
                    contentHash: item.reference?.fingerprint(using: crypto) ?? crypto.mac(item.bytes),
                    encryption: EncryptionMetadata(keyID: crypto.keyID), fileName: item.name
                ))
                continue
            }
            let deadlines: [TimeInterval] = [2_516_400, 0, 7_440, 1_890, 225, 49, 88_200, 540]
            let remaining = options.scene == .expiration && deadlines.indices.contains(index) ? deadlines[index] : 0
            let bytes = Data(text.utf8)
            let value = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)
            try await store.insert(ClipItem(
                id: id, contentRefs: [value], primaryType: type,
                sourceBundleID: "invalid.example.notes", sourceAppName: "Field Notes",
                capturedAt: now.addingTimeInterval(-TimeInterval((index + 1) * 60)),
                expiresAt: remaining > 0 ? now.addingTimeInterval(remaining) : nil,
                redacted: type == .credential, byteSize: bytes.count,
                contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID),
                charCount: text.count, retention: remaining > 0 ? .seconds(Int(remaining)) : nil
            ))
        }
        if options.scene == .proxyHistory {
            for (index, status) in [FileAvailability.available,
                                     options.originalStatus ?? (options.after ? .inBin : .available)].enumerated()
            where status != .available {
                guard let revision = try await query.deliveryRow(for: ids[index])?.revision,
                      try await store.setFileAvailability(status, id: ids[index], revision: revision)
                else { throw FixtureConfiguration.Failure.inconsistentSeed }
            }
        }
        let pins: [Int]
        switch options.scene {
        case .keyboard: pins = []
        case .peek: pins = options.after ? [1, 2, 3, 4] : []
        case .proxyHistory: pins = options.gallery ? [] : [2]
        case .strip, .mediaStrip, .menu, .mediaMenu, .history, .resize, .pasteSlots, .notices:
            pins = options.after ? [2, 4, 12] : [2, 12]
        default: pins = [12]
        }
        for slot in pins {
            guard try await store.setPinned(true, id: ids[slot - 1]) else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
        }
    }

    /// Four valid records and one whose signature no longer matches.
    func seedDamage() async throws {
        for id in ids.dropFirst(5) {
            guard try await store.delete(id: id) else { throw FixtureConfiguration.Failure.inconsistentSeed }
        }
        let id = ids[1].uuidString
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET source_bundle_id = 'changed' WHERE id = ?", arguments: [id])
        }
    }

    func togglePin(_ id: UUID) async throws {
        guard let pinned = try await query.deliveryRow(for: id)?.pinned, try await store.setPinned(!pinned, id: id)
        else { throw FixtureConfiguration.Failure.inconsistentSeed }
    }
}
#endif
