// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore

enum SetupStep: Int, CaseIterable, Codable, Sendable {
    case activities, filters, transforms, layout, capture, privacy, review

    var title: String {
        switch self {
        case .activities: "Activities"
        case .filters: "Filters"
        case .transforms: "Transforms"
        case .layout: "Layout"
        case .capture: "Capture"
        case .privacy: "Privacy"
        case .review: "Review"
        }
    }

    var heading: String {
        switch self {
        case .activities: "What do you use CopyFrost for?"
        case .filters: "Choose your History filters"
        case .transforms: "Pin your favorite transforms"
        case .layout: "How should History look?"
        case .capture: "Capture and delivery"
        case .privacy: "Privacy and locking"
        case .review: "Review your setup"
        }
    }

    var detail: String {
        switch self {
        case .activities: "Choose one or more activities for suggested shortcuts, or continue with Basic."
        case .filters: "Choose which shortcuts appear above History. All stays available even with no pins."
        case .transforms: "A transform makes a new version of a copy, such as plain text from a formatted paragraph."
        case .layout: "Choose how to browse saved copies and what happens when you click one."
        case .capture: "Saving starts off. Turn it on to reuse an earlier copy after you’ve copied something else."
        case .privacy: "Choose when History locks and what happens when you reveal a secret or share your screen."
        case .review: "Use Edit to revisit a step. Your choices take effect only when you finish."
        }
    }

    var help: String {
        switch self {
        case .activities:
            "Suggestions follow the order you select. Shared shortcuts appear once. Combine activities to save both lists as Custom. Switching activities leaves saved copies and rules alone."
        case .filters:
            "A copy can match several filters. Turn off multiple matches to count it only under the best match. Use the info buttons to try examples without changing pins."
        case .transforms:
            "Compatible pins come first when you open Transform. Choose an example to compare the input and result. Setup never runs your own code."
        case .layout:
            "Use the arrow keys to select an item. Return uses it. Quick strip grows only when it needs another row. Open full History for a larger view."
        case .capture:
            "After you finish and allow access, only eligible new copies can be saved on this Mac. Pausing or locking stops collection. Automatic paste needs Accessibility access. Otherwise use ⌘V."
        case .privacy:
            "Locking CopyFrost stops capture until you unlock it. Manual masking works without recording detection. Some recorders ignore exclusion or escape detection. Check before sharing."
        case .review:
            "Finishing applies these choices together. Changes that reduce protection may require authentication. Skipping a reopened guide leaves your existing settings alone."
        }
    }

    func offset(_ distance: Int) -> SetupStep {
        Self.allCases[min(max(0, rawValue + distance), Self.allCases.count - 1)]
    }
}

public struct SetupDraft: Codable, Sendable {
    private(set) var baseline: SetupSnapshot
    var value: SetupSnapshot
    private(set) var step: SetupStep = .activities
    private(set) var firstRun: Bool
    private var previous: SetupSnapshot?

    init(snapshot: SetupSnapshot, catalog: SetupCatalog, firstRun: Bool) {
        baseline = snapshot
        value = snapshot
        self.firstRun = firstRun && snapshot.settings.setupState != .skipped
        // A pending guide can reopen after the user granted consent in the menu.
        // On a fresh install the session already starts with capture off and Basic selected.
        if self.firstRun && snapshot.settings.setupState != .pending {
            value.select([], catalog: catalog)
        }
    }

    mutating func visit(_ destination: SetupStep) { step = destination }

    mutating func toggleActivity(_ id: String, catalog: SetupCatalog) {
        guard catalog.activities.contains(where: { $0.id == id }) else { return }
        previous = nil
        var ids = value.activities.filter { $0 != catalog.basic.id }
        if ids.contains(id) { ids.removeAll { $0 == id } } else { ids.append(id) }
        value.select(ids, catalog: catalog)
    }

    var canRestore: Bool { previous != nil }

    mutating func useBasic(_ catalog: SetupCatalog) {
        previous = value
        value.select([], catalog: catalog)
    }

    mutating func restore() {
        guard let previous else { return }
        value.activities = previous.activities
        value.filters = previous.filters
        value.transforms = previous.transforms
        self.previous = nil
    }

    func suggestions(_ library: SetupLibrary, catalog: SetupCatalog) -> [String] {
        catalog.suggestions(library, for: value[library].suggestedBy ?? value.activities)
    }

    mutating func restoreList(_ library: SetupLibrary, custom: Bool, catalog: SetupCatalog) {
        if custom {
            guard let saved = value[library].custom else { return }
            value[library].ids = saved
        } else {
            value[library].ids = suggestions(library, catalog: catalog)
        }
        value[library].usesCustom = custom
    }

    mutating func togglePin(_ id: String, in library: SetupLibrary) {
        if value[library].ids.contains(id) { value[library].ids.removeAll { $0 == id } }
        else { value[library].ids.append(id) }
    }

    mutating func move(_ id: String, in library: SetupLibrary, by offset: Int) {
        let ids = value[library].ids
        guard let index = ids.firstIndex(of: id), ids.indices.contains(index + offset) else { return }
        value[library].ids.swapAt(index, index + offset)
    }

    /// Keep unrelated preferences, folder bookmarks and app exclusions out of a saved draft.
    private static func projected(_ source: SetupSnapshot, onto current: SetupSnapshot,
                                  unchangedSince base: SetupSnapshot? = nil) -> SetupSnapshot {
        var result = current
        func copy<T: Equatable>(_ key: WritableKeyPath<SetupSnapshot, T>) {
            if let base, base[keyPath: key] != current[keyPath: key] { return }
            result[keyPath: key] = source[keyPath: key]
        }
        copy(\.activities)
        copy(\.filters)
        copy(\.transforms)
        copy(\.captureEnabled)
        copy(\.settings.allowMultipleFilterMatches)
        copy(\.settings.wrapFilters)
        copy(\.settings.appAppearance)
        copy(\.settings.menuIconPreset)
        if base == nil || base?.layout == current.layout {
            copy(\.settings.quickStripMode)
            copy(\.settings.peekOnClick)
            copy(\.settings.previewPaneEnabled)
        }
        copy(\.settings.pasteOnSelect)
        if result.settings.pasteOnSelect || result.settings.previewPaneEnabled {
            result.settings.peekOnClick = false
        }
        copy(\.settings.quickStripRows)
        copy(\.settings.quickStripShowsIcons)
        copy(\.settings.captureMediaEnabled)
        copy(\.settings.captureClipboardImages)
        copy(\.settings.captureVideo)
        copy(\.settings.captureAudio)
        copy(\.settings.maxItems)
        copy(\.settings.proxyPolicy.largeFilesEnabled)
        copy(\.settings.proxyPolicy.thresholdBytes)
        copy(\.settings.autoPasteEnabled)
        copy(\.settings.lockOnScreenLock)
        copy(\.settings.idleLockSeconds)
        copy(\.settings.categoryTTLs[.credential])
        copy(\.settings.credentialRevealPolicy)
        if base == nil || base?.settings.recordingMode == current.settings.recordingMode {
            copy(\.settings.recordingMode)
            copy(\.settings.maskRecords)
        }
        return result
    }

    /// Called on each committed Settings change, even after Skip. Comparing only the
    /// final values would miss Fox → Paws → Fox and could revive an older draft choice.
    mutating func receiveMenuIconPreset(_ preset: MenuIconPreset) {
        baseline.settings.menuIconPreset = preset
        value.settings.menuIconPreset = preset
    }

    func skipped() -> SetupDraft? {
        guard firstRun else { return nil }
        var saved = self
        let empty = SetupSnapshot(settings: .default, captureEnabled: false, activities: [],
                                  filters: .init(ids: []), transforms: .init(ids: []))
        saved.previous = nil
        saved.value = Self.projected(value, onto: empty)
        saved.baseline = Self.projected(baseline, onto: empty)
        saved.firstRun = false
        return saved
    }

    func resumed(over current: SetupSnapshot) -> SetupDraft {
        var draft = self
        draft.value = Self.projected(value, onto: current, unchangedSince: baseline)
        draft.baseline = current
        draft.previous = nil
        return draft
    }

    func finished(over current: SetupSnapshot, catalog: SetupCatalog) -> SetupSnapshot {
        var proposed = value
        for library in SetupLibrary.allCases where proposed[library] != baseline[library] {
            let pins = proposed[library]
            if pins.usesCustom || (pins.suggestedBy?.count ?? 0) > 1 || pins.ids != suggestions(library, catalog: catalog) {
                proposed[library].saveCustom()
            }
        }
        return Self.projected(proposed, onto: current, unchangedSince: baseline)
    }
}
