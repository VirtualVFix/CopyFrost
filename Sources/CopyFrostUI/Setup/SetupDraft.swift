// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

enum SetupStep: Int, CaseIterable, Codable, Sendable {
    case activities, filters, transforms, layout, capture, privacy, review

    var title: String {
        switch self {
        case .activities: String(localized: "Activities")
        case .filters: String(localized: "Filters")
        case .transforms: String(localized: "Transforms")
        case .layout: String(localized: "Layout")
        case .capture: String(localized: "Capture")
        case .privacy: String(localized: "Privacy")
        case .review: String(localized: "setup.step.review", defaultValue: "Review",
                              comment: "Name of the last Setup step, under its dot. A noun: checking the choices")
        }
    }

    /// Spoken names. The labels under the dots are shorter.
    var longTitle: String {
        switch self {
        case .filters: String(localized: "History filters")
        case .capture where AppSettings.offersAutoPaste: String(localized: "Capture & paste")
        case .privacy: String(localized: "Privacy & locking")
        default: title
        }
    }

    var heading: String {
        switch self {
        case .activities: String(localized: "What do you use CopyFrost for?")
        case .filters: String(localized: "Choose your History filters")
        case .transforms: String(localized: "Pin your favorite transforms")
        case .layout: String(localized: "How should History look?")
        case .capture: AppSettings.offersAutoPaste ? String(localized: "Clipboard capture and paste")
            : String(localized: "Clipboard capture")
        case .privacy: String(localized: "Privacy and locking")
        case .review: String(localized: "Review your setup")
        }
    }

    var library: SetupLibrary? {
        switch self {
        case .filters: .filters
        case .transforms: .transforms
        default: nil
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
    // Optional, so a draft saved by an earlier version still opens.
    private var listed: [String: Rows]?
    private var firstCustom: [String: [String]]?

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

    enum ActivityAction: Equatable { case restore, useBasic, isDefault }

    /// The remembered choices stay within reach until the user takes them back or picks an activity.
    var activityAction: ActivityAction { canRestore ? .restore : startsFromBasic ? .isDefault : .useBasic }

    /// A reopened guide can start from another set, or from Custom, with no activity chosen.
    var startsFromBasic: Bool {
        value.activities.isEmpty && SetupLibrary.allCases.allSatisfy {
            (value[$0].suggestedBy ?? []).isEmpty && (firstRun || !value[$0].usesCustom)
        }
    }

    mutating func useBasic(_ catalog: SetupCatalog) {
        previous = value
        value.select([], catalog: catalog)
    }

    mutating func restore() {
        guard let previous else { return }
        value.activities = previous.activities
        for library in SetupLibrary.allCases {
            var pins = previous[library]
            // A Custom list edited after Use Basic keeps those edits.
            if let custom = value[library].custom, custom != pins.custom {
                pins.custom = custom
                pins.customOrigin = value[library].customOrigin
                if pins.usesCustom { pins.ids = custom }
            }
            value[library] = pins
        }
        self.previous = nil
    }

    func suggestions(_ library: SetupLibrary, catalog: SetupCatalog) -> [String] {
        catalog.suggestions(library, for: value[library].suggestedBy ?? value.activities)
    }

    /// The shortcuts a step lists. An unchecked one keeps its row, so it can be checked again.
    struct Rows: Codable, Equatable, Sendable {
        var base: [String]
        /// Checked in the All sheet and not part of the list before.
        var added: [String] = []

        var all: [String] { base + added }

        mutating func include(_ ids: [String], fromLibrary: Bool = false) {
            let known = Set(all)
            let new = ids.filter { !known.contains($0) }
            if fromLibrary { added += new } else { base += new }
        }
    }

    func rows(_ library: SetupLibrary, catalog: SetupCatalog) -> Rows {
        let pins = value[library]
        var rows = Rows(base: suggestions(library, catalog: catalog))
        if pins.usesCustom { rows = listed?[library.rawValue] ?? Rows(base: pins.custom ?? []) }
        rows.include(pins.ids)
        return rows
    }

    /// Every manual change belongs to that library's Custom list, whichever list was showing.
    private mutating func edit(_ library: SetupLibrary, _ ids: [String], catalog: SetupCatalog,
                               fromLibrary: Bool = false) {
        var rows = rows(library, catalog: catalog)
        rows.include(ids, fromLibrary: fromLibrary)
        listed = (listed ?? [:]).merging([library.rawValue: rows]) { $1 }
        value[library].ids = ids
        rememberFirstCustom(library)
        value[library].saveCustom()
    }

    private mutating func rememberFirstCustom(_ library: SetupLibrary) {
        guard value[library].custom == nil else { return }
        firstCustom = (firstCustom ?? [:]).merging([library.rawValue: value[library].ids]) { $1 }
    }

    mutating func togglePin(_ id: String, in library: SetupLibrary, catalog: SetupCatalog, fromLibrary: Bool = false) {
        var ids = value[library].ids
        if ids.contains(id) { ids.removeAll { $0 == id } } else { ids.append(id) }
        edit(library, ids, catalog: catalog, fromLibrary: fromLibrary)
    }

    mutating func pinAll(_ library: SetupLibrary, catalog: SetupCatalog) {
        let ids = value[library].ids
        let known = Set(ids)
        edit(library, ids + catalog[library].map(\.id).filter { !known.contains($0) },
             catalog: catalog, fromLibrary: true)
    }

    mutating func clearPins(_ library: SetupLibrary, catalog: SetupCatalog) {
        edit(library, [], catalog: catalog)
    }

    /// The first use of Custom starts with the checked shortcuts. Later uses resume its edits.
    mutating func use(custom: Bool, for library: SetupLibrary, catalog: SetupCatalog) {
        guard custom != value[library].usesCustom else { return }
        mergeAdded(library)
        guard custom else {
            value[library].ids = suggestions(library, catalog: catalog)
            value[library].usesCustom = false
            return
        }
        // Suggested keeps following the activities chosen in this guide, not the origin of the saved list.
        let suggested = value[library].suggestedBy
        rememberFirstCustom(library)
        value[library].useCustom()
        value[library].suggestedBy = suggested
    }

    /// Back to the suggestions, or to the Custom list as it was before this guide changed it.
    mutating func restorePins(_ library: SetupLibrary, catalog: SetupCatalog) {
        mergeAdded(library)
        guard value[library].usesCustom else {
            value[library].ids = suggestions(library, catalog: catalog)
            return
        }
        if let original = baseline[library].custom {
            value[library].ids = original
            value[library].customOrigin = baseline[library].customOrigin
        } else if let first = firstCustom?[library.rawValue] {
            value[library].ids = first
        }
        value[library].saveCustom()
    }

    /// Where the visible list comes from. The name of the set stands out.
    struct Context: Equatable {
        let lead: String
        var name = ""
        /// Words that a language puts after the name.
        var tail = ""

        var text: String { lead + name + tail }
    }

    func context(_ library: SetupLibrary, catalog: SetupCatalog) -> Context {
        if value[library].usesCustom {
            let list = library == .filters ? String(localized: "Your filters") : String(localized: "Your transforms")
            return Context(lead: String(localized: "Custom") + " · " + list)
        }
        let ids = value[library].suggestedBy ?? value.activities
        let names = ids.compactMap { catalog.activity($0)?.choice.name }.joined(separator: " + ")
        let shown = names.isEmpty ? catalog.basic.choice.name : names
        guard !value.activities.isEmpty || startsFromBasic else {
            return Context(lead: String(localized: "Current set") + " · ", name: shown)
        }
        let message = String(localized: "Suggested for \(shown)")
        guard let place = message.range(of: shown) else { return Context(lead: message) }
        return Context(lead: String(message[..<place.lowerBound]), name: shown, tail: String(message[place.upperBound...]))
    }

    private mutating func mergeAdded(_ library: SetupLibrary) {
        guard let rows = listed?[library.rawValue] else { return }
        listed?[library.rawValue] = Rows(base: rows.all)
    }

    /// Copies only the choices the guide shows. Everything else stays as stored, also in a saved draft:
    /// folder bookmarks, app exclusions, size limits and the Settings-only preferences.
    private static func projected(_ source: SetupSnapshot, onto current: SetupSnapshot,
                                  unchangedSince base: SetupSnapshot? = nil) -> SetupSnapshot {
        var result = current
        func copy<T: Equatable>(_ key: WritableKeyPath<SetupSnapshot, T>) {
            if let base, base[keyPath: key] != current[keyPath: key] || base[keyPath: key] == source[keyPath: key] {
                return
            }
            result[keyPath: key] = source[keyPath: key]
        }
        copy(\.activities)
        copy(\.filters)
        copy(\.transforms)
        copy(\.settings.allowMultipleFilterMatches)
        copy(\.settings.appAppearance)
        copy(\.settings.menuIconPreset)
        if base == nil || base?.layout == current.layout {
            copy(\.settings.quickStripMode)
            copy(\.settings.peekOnClick)
            copy(\.settings.previewPaneEnabled)
        }
        copy(\.settings.pasteOnSelect)
        // Clicking either pastes or opens a preview. A pair the guide did not touch stays as stored.
        if result.layout != current.layout || result.settings.pasteOnSelect != current.settings.pasteOnSelect,
           result.settings.pasteOnSelect || result.settings.previewPaneEnabled {
            result.settings.peekOnClick = false
        }
        // The two strip click choices exclude each other, so they move together.
        if base == nil || (base?.settings.stripPasteOnClick == current.settings.stripPasteOnClick &&
                           base?.settings.stripAutomaticPeek == current.settings.stripAutomaticPeek) {
            copy(\.settings.stripPasteOnClick)
            copy(\.settings.stripAutomaticPeek)
        }
        copy(\.settings.quickStripRows)
        copy(\.settings.quickStripShowsIcons)
        // Three switches that look the same as before write nothing, also not the main switch behind them.
        if base == nil || (base?.mediaChoices != source.mediaChoices &&
                           base?.settings.captureMediaEnabled == current.settings.captureMediaEnabled) {
            copy(\.settings.captureMediaEnabled)
            copy(\.settings.captureClipboardImages)
            copy(\.settings.captureVideo)
            copy(\.settings.captureAudio)
        }
        copy(\.settings.maxItems)
        copy(\.settings.proxyPolicy.largeFilesEnabled)
        copy(\.settings.autoPasteEnabled)
        copy(\.settings.lockOnScreenLock)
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

    /// Skip ends the first run. The choices stay available for a later visit.
    func skipped() -> SetupDraft? {
        guard var saved = closed() else { return nil }
        saved.firstRun = false
        return saved
    }

    /// Closing the window of a first run decides nothing: setup is still pending when it reopens.
    func closed() -> SetupDraft? {
        guard firstRun else { return nil }
        var saved = self
        let empty = SetupSnapshot(settings: .default, activities: [],
                                  filters: .init(ids: []), transforms: .init(ids: []))
        saved.previous = nil
        saved.value = Self.projected(value, onto: empty)
        saved.baseline = Self.projected(baseline, onto: empty)
        return saved
    }

    func resumed(over current: SetupSnapshot) -> SetupDraft {
        var draft = self
        draft.value = Self.projected(value, onto: current, unchangedSince: baseline)
        draft.baseline = current
        draft.previous = nil
        for library in SetupLibrary.allCases where draft.value[library] != value[library] {
            draft.listed?[library.rawValue] = nil
            draft.firstCustom?[library.rawValue] = nil
        }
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
