// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

/// Supply display metadata and synthetic examples only. A preview never evaluates a rule or recipe.
public struct SetupChoice: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let symbol: String
    public let sample: String
    public let result: String?
    /// Matching filter IDs for this synthetic sample, strongest match first.
    public let matches: [String]
    /// Made by the user, so the name can say something about them.
    public let isCustom: Bool

    public init(id: String, name: String, description: String, symbol: String, sample: String,
                result: String? = nil, matches: [String] = [], isCustom: Bool = false) {
        self.id = id
        self.name = name
        self.description = description
        self.symbol = symbol
        self.sample = sample
        self.result = result
        self.matches = matches
        self.isCustom = isCustom
    }
}

public struct SetupActivity: Identifiable, Equatable, Sendable {
    public let choice: SetupChoice
    public let filters: [String]
    public let transforms: [String]
    public var id: String { choice.id }

    public init(choice: SetupChoice, filters: [String], transforms: [String]) {
        self.choice = choice
        self.filters = filters
        self.transforms = transforms
    }
}

enum SetupLibrary: String, CaseIterable {
    case filters, transforms

    var title: String { self == .filters ? String(localized: "History filters") : String(localized: "Transforms") }

    /// Two texts, because "pinned" agrees with the noun in many languages.
    func pinned(_ count: Int) -> String {
        self == .filters
            ? String(localized: "filters.pinned", defaultValue: "\(count) pinned", comment: "Number of filters that are pinned")
            : String(localized: "transforms.pinned", defaultValue: "\(count) pinned", comment: "Number of transforms that are pinned")
    }
}

public struct SetupCatalog: Sendable {
    public let basic: SetupActivity
    public let activities: [SetupActivity]
    public let filters: [SetupChoice]
    public let transforms: [SetupChoice]

    public init(basic: SetupActivity, activities: [SetupActivity], filters: [SetupChoice], transforms: [SetupChoice]) {
        self.basic = basic
        var seen = Set([basic.id])
        self.activities = activities.filter { seen.insert($0.id).inserted }
        seen.removeAll()
        self.filters = filters.filter { seen.insert($0.id).inserted }
        seen.removeAll()
        self.transforms = transforms.filter { seen.insert($0.id).inserted }
    }

    /// The same shortcuts without anything the user wrote.
    var hidingCustomNames: SetupCatalog {
        func hidden(_ choices: [SetupChoice], as name: String) -> [SetupChoice] {
            choices.map {
                $0.isCustom ? SetupChoice(id: $0.id, name: name, description: "", symbol: $0.symbol,
                                          sample: name, matches: $0.matches, isCustom: true) : $0
            }
        }
        return SetupCatalog(basic: basic, activities: activities,
                            filters: hidden(filters, as: String(localized: "Custom filter")),
                            transforms: hidden(transforms, as: String(localized: "Custom transform")))
    }

    public func activity(_ id: String) -> SetupActivity? {
        id == basic.id ? basic : activities.first { $0.id == id }
    }

    /// An open guide may outlive edits to either library in a Settings window.
    public func permits(_ proposed: SetupSnapshot, over current: SetupSnapshot) -> Bool {
        guard proposed.activities == current.activities ||
              proposed.activities.allSatisfy({ activity($0) != nil }) else { return false }
        for library in SetupLibrary.allCases where proposed[library] != current[library] {
            // Disabled transforms can still be pinned. Preserve an existing slot so
            // re-enabling the transform restores its place, without accepting stale additions.
            let prior = Set(current[library].ids + (current[library].custom ?? []))
            let introduced = Set(proposed[library].ids + (proposed[library].custom ?? [])).subtracting(prior)
            guard introduced.isSubset(of: Set(self[library].map(\.id))) else { return false }
        }
        return true
    }

    func filterExample(for choice: SetupChoice) -> SetupChoice? {
        let matches = choice.matches.isEmpty ? Array(suggestions(.filters, for: [choice.id]).prefix(1)) : choice.matches
        guard let id = matches.first, let filter = filters.first(where: { $0.id == id }) else { return nil }
        return SetupChoice(id: id, name: filter.name, description: filter.description,
                           symbol: filter.symbol, sample: choice.sample, matches: matches)
    }

    func matchingFilters(for example: SetupChoice, in snapshot: SetupSnapshot) -> [SetupChoice] {
        let ranked = (example.matches.isEmpty ? [example.id] : example.matches).compactMap { id in
            filters.first { $0.id == id }
        }
        let pinned = ranked.filter { snapshot.filters.ids.contains($0.id) }
        let eligible = pinned.isEmpty ? ranked : pinned
        return snapshot.settings.allowMultipleFilterMatches ? eligible : Array(eligible.prefix(1))
    }

    subscript(_ library: SetupLibrary) -> [SetupChoice] {
        library == .filters ? filters : transforms
    }

    func suggestions(_ library: SetupLibrary, for ids: [String]) -> [String] {
        let selection = ids.compactMap { activity($0) }
        let available = Set(self[library].map(\.id))
        var seen = Set<String>()
        return (selection.isEmpty ? [basic] : selection)
            .flatMap { library == .filters ? $0.filters : $0.transforms }
            .filter { available.contains($0) && seen.insert($0).inserted }
    }
}

public struct SetupPins: Equatable, Codable, Sendable {
    public var ids: [String]
    public var custom: [String]?
    /// Belongs to the saved list even while another preset is in use.
    var customOrigin: String?
    public var usesCustom: Bool
    public var suggestedBy: [String]?

    public init(ids: [String], custom: [String]? = nil, usesCustom: Bool = false, suggestedBy: [String]? = nil) {
        self.ids = ids
        self.custom = custom
        self.usesCustom = usesCustom
        self.suggestedBy = suggestedBy
    }

    mutating func saveCustom() {
        if !usesCustom, let suggestedBy {
            customOrigin = suggestedBy.count == 1 ? suggestedBy[0] : "basic"
        }
        custom = ids
        usesCustom = true
    }

    mutating func restoreCustom() {
        guard let custom else { return }
        ids = custom
        usesCustom = true
        if let customOrigin {
            suggestedBy = customOrigin == "basic" ? [] : [customOrigin]
        }
    }

    /// The first use keeps the pins on screen. Later uses bring back the saved order, even an empty one.
    mutating func useCustom() {
        if custom == nil { saveCustom() } else { restoreCustom() }
    }

    mutating func suggest(_ library: SetupLibrary, activities: [String], catalog: SetupCatalog) {
        suggestedBy = activities
        ids = catalog.suggestions(library, for: activities)
        usesCustom = false
    }
}

public enum SetupTextFormat: String, Codable, CaseIterable, Sendable {
    case match, plain, markdown

    var title: String {
        switch self {
        case .match: String(localized: "Match content")
        case .plain: String(localized: "Plain text")
        case .markdown: "Markdown"
        }
    }
}

public enum SetupLayout: String, Codable, CaseIterable, Sendable {
    case side, peek, list, strip

    public init(settings: AppSettings) {
        if settings.quickStripMode { self = .strip }
        else if settings.previewPaneEnabled { self = .side }
        else if settings.peekOnClick && !settings.pasteOnSelect { self = .peek }
        else { self = .list }
    }

    public func apply(to settings: inout AppSettings) {
        settings.quickStripMode = self == .strip
        if self != .strip {
            settings.previewPaneEnabled = self == .side
            settings.peekOnClick = self == .peek
            if self == .peek { settings.pasteOnSelect = false }
        }
    }

    var choice: SetupChoice {
        let info: (String, String, String)
        switch self {
        case .side: info = (String(localized: "Side preview"), "sidebar.left",
                            String(localized: "Select a row to read it beside the list."))
        case .peek: info = (String(localized: "Space peek"), "eye",
                            String(localized: "Click or use ↑ ↓ to expand one item at a time."))
        case .list: info = (String(localized: "List only"), "list.bullet",
                            String(localized: "Press Space when you want a preview."))
        case .strip: info = (String(localized: "Quick strip"), "rectangle.split.3x1",
                             String(localized: "Browse cards and press Space to peek."))
        }
        return SetupChoice(id: rawValue, name: info.0, description: info.2, symbol: info.1,
                           sample: String(localized: "Review notes", comment: "Made-up sample record in Setup"))
    }
}

public struct SetupSnapshot: Equatable, Codable, Sendable {
    public var settings: AppSettings
    public var activities: [String]
    public var filters: SetupPins
    public var transforms: SetupPins
    public var textFormat: SetupTextFormat

    public init(settings: AppSettings, activities: [String],
                filters: SetupPins, transforms: SetupPins, textFormat: SetupTextFormat = .match) {
        self.settings = settings
        self.activities = activities
        self.filters = filters
        self.transforms = transforms
        self.textFormat = textFormat
    }

    subscript(_ library: SetupLibrary) -> SetupPins {
        get { library == .filters ? filters : transforms }
        set {
            if library == .filters { filters = newValue } else { transforms = newValue }
        }
    }

    mutating func select(_ ids: [String], catalog: SetupCatalog) {
        activities = ids
        for library in SetupLibrary.allCases {
            self[library].suggest(library, activities: ids, catalog: catalog)
        }
    }

    var layout: SetupLayout {
        get { SetupLayout(settings: settings) }
        set { newValue.apply(to: &settings) }
    }

    /// What the guide shows for images, videos and audio. Capture media off in the menu switches off all three.
    func keepsMedia(_ choice: KeyPath<AppSettings, Bool>) -> Bool {
        settings.captureMediaEnabled && settings[keyPath: choice]
    }

    var mediaChoices: [Bool] {
        [keepsMedia(\.captureClipboardImages), keepsMedia(\.captureVideo), keepsMedia(\.captureAudio)]
    }

    mutating func keepMedia(_ choice: WritableKeyPath<AppSettings, Bool>, _ on: Bool) {
        guard on != keepsMedia(choice) else { return }
        if !settings.captureMediaEnabled {
            // The other two showed off. Turning the main switch on must not bring them back.
            settings.captureClipboardImages = false
            settings.captureVideo = false
            settings.captureAudio = false
            settings.captureMediaEnabled = true
        }
        settings[keyPath: choice] = on
    }

    /// Quick strip and the History list each keep their own click choice.
    var pasteOnClick: Bool {
        get { layout == .strip ? settings.stripPasteOnClick : settings.pasteOnSelect }
        set {
            guard layout != .strip else {
                settings.stripPasteOnClick = newValue
                return
            }
            settings.pasteOnSelect = newValue
            if newValue { settings.peekOnClick = false }
        }
    }
}
