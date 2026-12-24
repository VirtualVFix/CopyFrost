// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore

/// The app commits one explicitly selected action against its current settings.
public enum TourChange: Equatable, Sendable {
    case activities(ids: [String], filters: [String], transforms: [String])
    case pinFilter(String)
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
        case .pinFilter(let id):
            guard !snapshot.filters.ids.contains(id) else { return }
            snapshot.filters.ids.append(id)
            snapshot.filters.saveCustom()
        case .transforms(let pins):
            if pins.usesCustom {
                snapshot.transforms.restoreCustom()
            } else {
                snapshot.transforms.ids = pins.ids
                snapshot.transforms.suggestedBy = pins.suggestedBy
                snapshot.transforms.usesCustom = false
            }
        case .textFormat(let format): snapshot.textFormat = format
        case .layout(let layout): layout.apply(to: &snapshot.settings)
        case .appearance(let appearance): snapshot.settings.appAppearance = appearance
        }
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
        case .filters: "Your own filters"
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
        case .filters: "Keep an eye on action items, project files or quoted text." + Self.filterBuilder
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

    /// Only what the filter editor of this build can do.
    private static var filterBuilder: String {
        #if DEBUG && COPYFROST_NEW_FILTER && COPYFROST_CODE_TOOLS
        " Start with conditions, or write a text-only match and try a sample."
        #elseif COPYFROST_NEW_FILTER
        " Start with conditions and try a sample."
        #else
        ""
        #endif
    }

    /// The name above the choices.
    var label: String {
        switch self {
        case .activities: "Activity set"
        case .filters: "Add a History shortcut"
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
        case .filters: "Pin filter"
        case .transforms: "Use these pins"
        case .save: "Apply format"
        case .layout: "Use this view"
        case .appearance: "Apply appearance"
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
                            symbol: "desktopcomputer", sample: "System")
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
        case .filters:
            let examples = Self.filterChoices(in: catalog)
            let filter = examples.first { !snapshot.filters.ids.contains($0.id) } ?? examples.first
            selected = filter.map { [$0.id] } ?? []
        case .transforms:
            let source = snapshot.transforms.suggestedBy ?? snapshot.activities
            selected = snapshot.transforms.usesCustom ? [] : [source.first ?? catalog.basic.id]
        case .save: selected = [snapshot.textFormat.rawValue]
        case .layout: selected = [snapshot.layout.rawValue]
        case .appearance: selected = [snapshot.settings.appAppearance.setupChoice.id]
        }
    }

    private static func filterChoices(in catalog: SetupCatalog) -> [SetupChoice] {
        let featured = ["todo", "prompt", "pdf", "proxies", "media", "json", "tables",
                        "markdown", "missing", "screenshot", "terminal"]
        let choices = Dictionary(uniqueKeysWithValues: catalog.filters.map { ($0.id, $0) })
        return featured.compactMap { choices[$0] } + catalog.filters.filter { !featured.contains($0.id) }
    }

    var choices: [SetupChoice] {
        switch slide {
        case .activities, .transforms: ([catalog.basic] + catalog.activities).map(\.choice)
        case .filters: Self.filterChoices(in: catalog)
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

    mutating func chooseCustomTransforms() {
        guard slide == .transforms, current.transforms.custom != nil else { return }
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
        case .filters:
            guard let id = choice?.id, !current.filters.ids.contains(id) else { return nil }
            return .pinFilter(id)
        case .transforms:
            var pins = current.transforms
            if let id = choice?.id {
                pins.suggest(.transforms, activities: id == catalog.basic.id ? [] : [id], catalog: catalog)
            } else if pins.custom != nil {
                pins.restoreCustom()
            } else { return nil }
            return .transforms(pins)
        case .save:
            return choice.flatMap { SetupTextFormat(rawValue: $0.id) }.map(TourChange.textFormat)
        case .layout:
            return choice.flatMap { SetupLayout(rawValue: $0.id) }.map(TourChange.layout)
        case .appearance:
            return Self.appearances.first { $0.setupChoice.id == selected.last }.map(TourChange.appearance)
        }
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
