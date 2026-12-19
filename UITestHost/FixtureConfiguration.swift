// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import CopyNestCore
import CopyNestUI
import CryptoKit

struct FixtureConfiguration {
    enum Failure: Error { case invalidLaunch, inconsistentSeed }
    enum Scene: String {
        case keyboard, empty, history, peek, resize, strip, menu, recent, about, permissions, notices, proxies
        case terminalReview = "terminal-review"
        case colorReview = "color-review"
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
        case proxyHistory = "proxy-history"
        case firstUse = "first-use"
        case general = "settings-general"
        case view = "settings-view"
        case capture = "settings-capture"
        case security = "settings-security"
        case transforms = "settings-transforms"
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
            case .security: .security
            case .transforms: .transforms
            case .keyboardSettings: .keyboard
            case .permissions, .permissionsSettings: .permissions
            case .telemetry: .telemetry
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
                 .mediaStrip, .mediaMenu, .proxyHistory: true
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
    let filtered: Bool
    let noIcons: Bool
    let recording: Bool
    let masked: Bool
    let locked: Bool

    init(process: ProcessInfo = .processInfo) throws {
        let arguments = process.arguments
        var flags: Set<String> = []
        var values: [String: String] = [:]
        for (index, key) in arguments.enumerated() where key.hasPrefix("--fixture-") {
            guard flags.insert(key).inserted else { throw Failure.invalidLaunch }
            switch key {
            case "--fixture-appearance", "--fixture-scene", "--fixture-state", "--fixture-strip-rows":
                guard arguments.indices.contains(index + 1) else { throw Failure.invalidLaunch }
                values[key] = arguments[index + 1]
            case "--fixture-filtered", "--fixture-no-icons", "--fixture-recording", "--fixture-mask",
                 "--fixture-locked": break
            default: throw Failure.invalidLaunch
            }
        }
        let requested = values["--fixture-scene"] ?? process.environment["COPYNEST_UI_SCENE"] ?? "keyboard"
        let state = values["--fixture-state"] ?? "before"
        let style = values["--fixture-appearance"] ?? "system"
        guard let scene = Scene(rawValue: requested), ["before", "after"].contains(state),
              ["system", "light", "dark"].contains(style),
              let rows = Int(values["--fixture-strip-rows"] ?? "1"), (1...4).contains(rows)
        else { throw Failure.invalidLaunch }
        self.scene = scene
        self.rows = rows
        appearance = style
        after = state == "after"
        filtered = flags.contains("--fixture-filtered")
        noIcons = flags.contains("--fixture-no-icons")
        recording = flags.contains("--fixture-recording")
        masked = flags.contains("--fixture-mask")
        locked = flags.contains("--fixture-locked")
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
    }

    @MainActor func configureSession() throws {
        configureAppearance()
        guard scene.section != nil || scene.detailedPanel else { return }
        // Override only this launch, including a previous fixture's sidebar or consent setting.
        let defaults = UserDefaults.standard
        let domain = UserDefaults.argumentDomain
        var overrides = defaults.volatileDomain(forName: domain)
        if let section = scene.section {
            overrides[SettingsSection.selectionDefaultsKey] = section.rawValue
            overrides["ai.copynest.debug.usage.enabled"] = false
        }
        if scene.detailedPanel {
            overrides["history.geometry.wide"] = ""
            overrides["history.geometry.split"] = 310.0
        }
        if defaults.volatileDomainNames.contains(domain) {
            defaults.removeVolatileDomain(forName: domain)
        }
        defaults.setVolatileDomain(overrides, forName: domain)
        if let section = scene.section {
            guard defaults.string(forKey: SettingsSection.selectionDefaultsKey) == section.rawValue,
                  !defaults.bool(forKey: "ai.copynest.debug.usage.enabled") else { throw Failure.invalidLaunch }
            // The production pane uses the shared object. Disable opt-in without mutating consent.
            guard !DebugUsage.shared.enabled else { throw Failure.invalidLaunch }
            DebugUsage.shared.setLocked(true)
        }
    }

    var settings: AppSettings {
        var settings = AppSettings.default
        settings.deniedBundleIDs = []
        settings.previewPaneEnabled = scene == .history || scene == .resize || scene == .expiration || scene.detailedPanel ||
            (scene == .view && !after)
        if scene == .markdownPreview { settings.renderMarkdown = !after }
        settings.peekOnClick = scene == .peek || (scene == .view && after)
        settings.pasteOnSelect = false
        settings.menuPasteOnSelect = false
        settings.quickStripMode = scene == .strip || scene == .mediaStrip
        if scene == .imageCompact { settings.rowDensity = .compact }
        if scene == .imageRich { settings.rowDensity = .rich }
        settings.quickStripRows = rows
        settings.quickStripShowsIcons = !noIcons
        settings.inlineActions = true
        if scene == .security && after {
            settings.lockOnScreenLock = true
            settings.credentialRevealPolicy = .everyTime
        }
        return settings
    }

    var notices: [UserNotice] {
        switch scene {
        case .empty, .firstUse: [.screenRecordingNeeded()]
        case .notices: after ? [.clipboardAccessNeeded()] : [.screenRecordingNeeded(), .clipboardAccessNeeded()]
        default: []
        }
    }
}

/// All identities, ordering, content and relative ages are independent of insertion timing.
@MainActor
final class FixtureHistory {
    let store: ClipStore
    let query: HistoryQuery
    let options: FixtureConfiguration
    private let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
    private(set) var ids: [UUID] = []

    init(options: FixtureConfiguration) throws {
        self.options = options
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        self.store = store
        query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
    }

    func seed() async throws {
        guard options.scene != .empty, options.scene != .firstUse,
              options.scene.section == nil, options.scene != .about,
              options.scene != .terminalReview, options.scene != .colorReview else { return }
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
                    capturedAt: now.addingTimeInterval(-TimeInterval((index + 1) * 60)), byteSize: item.bytes.count,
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
        if options.scene == .proxyHistory && options.after {
            guard let revision = try await query.deliveryRow(for: ids[1])?.revision,
                  try await store.setFileAvailability(.inBin, id: ids[1], revision: revision)
            else { throw FixtureConfiguration.Failure.inconsistentSeed }
        }
        let pins = options.scene == .keyboard ? [] : [2, 12]
        for slot in pins + (options.after && options.scene != .proxyHistory ? [4] : []) {
            guard try await store.setPinned(true, id: ids[slot - 1]) else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
        }
    }

    func togglePin(_ id: UUID) async throws {
        guard let pinned = try await query.isPinned(id), try await store.setPinned(!pinned, id: id)
        else { throw FixtureConfiguration.Failure.inconsistentSeed }
    }
}
#endif
