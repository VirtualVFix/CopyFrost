// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore

/// The app commits one explicitly selected action against its current settings.
public enum TourChange: Equatable, Sendable {
    case activities(ids: [String], filters: [String], transforms: [String])
    case filters(SetupPins)
    case transforms(SetupPins)
    case textFormat(SetupTextFormat)
    case layout(SetupLayout)
    case appearance(CopyNestAppearance)

    public func apply(to snapshot: inout SetupSnapshot) {
        switch self {
        case let .activities(ids, filters, transforms):
            snapshot.activities = ids
            for library in SetupLibrary.allCases {
                snapshot[library].ids = library == .filters ? filters : transforms
                snapshot[library].suggestedBy = ids
                snapshot[library].usesCustom = false
                if ids.count > 1 { snapshot[library].saveCustom() }
            }
        case .filters(let pins): Self.use(pins, in: &snapshot.filters)
        case .transforms(let pins): Self.use(pins, in: &snapshot.transforms)
        case .textFormat(let format): snapshot.textFormat = format
        case .layout(let layout): layout.apply(to: &snapshot.settings)
        case .appearance(let appearance): snapshot.settings.appAppearance = appearance
        }
    }

    /// The saved Custom list can have changed since the slide was drawn, so the current one wins.
    private static func use(_ pins: SetupPins, in current: inout SetupPins) {
        guard !pins.usesCustom else { return current.useCustom() }
        current.ids = pins.ids
        current.suggestedBy = pins.suggestedBy
        current.usesCustom = false
    }
}

@MainActor
public struct WhatsNewTour {
    let catalog: SetupCatalog
    let snapshot: () -> SetupSnapshot
    let onApply: @MainActor (TourChange) async -> Bool
    let onEditFilter: (() -> Void)?
    let onEditPins: (() -> Void)?
    let onOpenHistory: (() -> Void)?
    let onSetup: () -> Void
    /// The sample says Paste or Copy, as History would.
    let canPaste: () -> Bool

    public init(catalog: SetupCatalog, snapshot: @escaping () -> SetupSnapshot,
                onApply: @escaping @MainActor (TourChange) async -> Bool, onSetup: @escaping () -> Void,
                onEditFilter: (() -> Void)? = nil, onEditPins: (() -> Void)? = nil,
                onOpenHistory: (() -> Void)? = nil, canPaste: @escaping () -> Bool = { false }) {
        self.catalog = catalog
        self.snapshot = snapshot
        self.onApply = onApply
        self.onSetup = onSetup
        self.onEditFilter = onEditFilter
        self.onEditPins = onEditPins
        self.onOpenHistory = onOpenHistory
        self.canPaste = canPaste
    }
}

enum TourSlide: Int, CaseIterable {
    case activities, filters, transforms, save, layout, appearance

    var title: String {
        switch self {
        case .activities: "Activity sets"
        case .filters: "Favorite filters"
        case .transforms: "Favorite transforms"
        case .save: "Save any record to a file"
        case .layout: "Choose your view"
        case .appearance: "CopyFrost in Light and Dark"
        }
    }

    /// The keys in these lines are the ones History answers to.
    func detail(_ settings: AppSettings) -> String {
        switch self {
        case .activities: "Choose an activity. Combining several updates your two Custom lists when you apply."
        case .filters: "Choose which filters appear above History. Each set pins the filters that suit one kind of work."
        case .transforms: "Put often-used actions at the top of Transform. The menu shows compatible pins for the selected item."
        case .save: "Choose Save to File from an item’s More menu or press "
            + RowMenuEntry.KeyHint.save.shortcut(in: settings.shortcuts).label
            + ". Verified proxies save a complete copy of the original."
        case .layout: "Keep a preview beside the list, expand one item with \(settings.shortcuts[.peek].label), "
            + "or use compact cards in Quick strip."
        case .appearance: "Match CopyFrost to macOS or keep it in Light or Dark. "
            + "The Ice Fold icon follows the app unless you choose a separate look in View."
        }
    }

    /// The name above the choices.
    var label: String {
        switch self {
        case .activities: "Activity set"
        case .filters: "Pinned filters"
        case .transforms: "Pinned transforms"
        case .save: "Default for text"
        case .layout: "Open History in"
        case .appearance: "App appearance"
        }
    }

    var symbol: String {
        switch self {
        case .activities: "square.stack.3d.up"
        case .filters: "slider.horizontal.3"
        case .transforms: "wand.and.stars"
        case .save: "square.and.arrow.down"
        case .layout: "sidebar.left"
        case .appearance: "paintpalette"
        }
    }

    var action: String {
        switch self {
        case .activities: "Use both lists"
        case .filters, .transforms: "Use these pins"
        case .save: "Apply format"
        case .layout: "Use this view"
        case .appearance: "Apply appearance"
        }
    }

    /// The list a slide pins a set for.
    var library: SetupLibrary? {
        switch self {
        case .filters: .filters
        case .transforms: .transforms
        case .activities, .save, .layout, .appearance: nil
        }
    }

    var identifier: String { "updates.slide.\(rawValue + 1)" }

    func offset(_ distance: Int) -> TourSlide {
        Self.allCases[min(max(0, rawValue + distance), Self.allCases.count - 1)]
    }
}

extension CopyNestAppearance {
    var setupChoice: SetupChoice {
        switch self {
        case .system: .init(id: "system", name: "System",
                            description: "Follow macOS as it switches between Light and Dark.",
                            symbol: "display", sample: "System")
        case .light: .init(id: "light", name: "Light", description: "Keep CopyFrost in Light as macOS changes.",
                           symbol: "sun.max", sample: "Light")
        case .dark: .init(id: "dark", name: "Dark", description: "Keep CopyFrost in Dark as macOS changes.",
                          symbol: "moon", sample: "Dark")
        }
    }
}

extension SetupTextFormat {
    var choice: SetupChoice {
        let detail: String
        let symbol: String
        let sample: String
        switch self {
        case .match:
            (detail, symbol, sample) = ("Keep the closest available text format.", "square.stack.3d.up", "Review.rtf")
        case .plain:
            (detail, symbol, sample) = ("Save just the text in a UTF-8 file.", "textformat", "Review.txt")
        case .markdown:
            (detail, symbol, sample) = ("Use a Markdown file for supported text.", "doc", "Review.md")
        }
        return .init(id: rawValue, name: title, description: detail, symbol: symbol, sample: sample)
    }
}

struct TourDraft {
    static let appearances: [CopyNestAppearance] = [.system, .light, .dark]
    private(set) var slide: TourSlide
    private(set) var selected: [String]
    private(set) var applied = false
    private(set) var current: SetupSnapshot
    private var choseAppearance = false
    let catalog: SetupCatalog

    init(snapshot: SetupSnapshot, catalog: SetupCatalog, slide: TourSlide = .activities) {
        self.catalog = catalog
        current = snapshot
        self.slide = slide
        switch slide {
        case .activities:
            selected = snapshot.activities.isEmpty ? [catalog.basic.id] : snapshot.activities
        case .filters, .transforms:
            let pins = slide == .filters ? snapshot.filters : snapshot.transforms
            let source = pins.suggestedBy ?? snapshot.activities
            selected = pins.usesCustom ? [] : [source.first ?? catalog.basic.id]
        case .save: selected = [snapshot.textFormat.rawValue]
        case .layout: selected = [snapshot.layout.rawValue]
        case .appearance: selected = [snapshot.settings.appAppearance.setupChoice.id]
        }
    }

    var choices: [SetupChoice] {
        switch slide {
        case .activities, .filters, .transforms: ([catalog.basic] + catalog.activities).map(\.choice)
        case .save: SetupTextFormat.allCases.map(\.choice)
        case .layout: SetupLayout.allCases.map(\.choice)
        case .appearance: Self.appearances.map(\.setupChoice)
        }
    }

    var choice: SetupChoice? { choices.first { $0.id == selected.last } }

    mutating func choose(_ id: String) {
        guard choices.contains(where: { $0.id == id }) else { return }
        if slide == .appearance { choseAppearance = true }
        applied = false
        if slide == .activities, id != catalog.basic.id {
            selected.removeAll { $0 == catalog.basic.id }
            if selected.contains(id) { selected.removeAll { $0 == id } } else { selected.append(id) }
            if selected.isEmpty { selected = [catalog.basic.id] }
        } else {
            selected = [id]
        }
    }

    mutating func chooseCustom() {
        guard slide.library != nil else { return }
        selected = []
        applied = false
    }

    mutating func visit(_ destination: TourSlide, snapshot: SetupSnapshot) {
        guard slide != destination else { return }
        self = TourDraft(snapshot: snapshot, catalog: catalog, slide: destination)
    }

    var change: TourChange? {
        switch slide {
        case .activities:
            let ids = selected.filter { $0 != catalog.basic.id }
            return .activities(ids: ids, filters: catalog.suggestions(.filters, for: ids),
                               transforms: catalog.suggestions(.transforms, for: ids))
        case .filters: return .filters(pins(.filters))
        case .transforms: return .transforms(pins(.transforms))
        case .save:
            return choice.flatMap { SetupTextFormat(rawValue: $0.id) }.map(TourChange.textFormat)
        case .layout:
            return choice.flatMap { SetupLayout(rawValue: $0.id) }.map(TourChange.layout)
        case .appearance:
            return Self.appearances.first { $0.setupChoice.id == selected.last }.map(TourChange.appearance)
        }
    }

    private func pins(_ library: SetupLibrary) -> SetupPins {
        var pins = current[library]
        if let id = choice?.id {
            pins.suggest(library, activities: id == catalog.basic.id ? [] : [id], catalog: catalog)
        } else {
            pins.useCustom()
        }
        return pins
    }

    var preview: SetupSnapshot {
        if applied { return current }
        var value = current
        change?.apply(to: &value)
        return value
    }

    mutating func refreshAppearance(from live: AppSettings) {
        current.settings.iconAppearance = live.iconAppearance
        current.settings.appAppearance = live.appAppearance
        if slide == .appearance && !choseAppearance {
            selected = [live.appAppearance.setupChoice.id]
        }
    }

    mutating func acknowledge(_ saved: SetupSnapshot) {
        choseAppearance = false
        current = saved
        applied = true
    }
}
