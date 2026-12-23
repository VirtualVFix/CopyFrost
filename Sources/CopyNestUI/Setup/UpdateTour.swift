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
                guard let custom = snapshot.transforms.custom else { return }
                snapshot.transforms.ids = custom
            } else {
                snapshot.transforms.ids = pins.ids
                snapshot.transforms.suggestedBy = pins.suggestedBy
            }
            snapshot.transforms.usesCustom = pins.usesCustom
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
    let onSetup: () -> Void
    let onEditFilter: (() -> Void)?

    public init(catalog: SetupCatalog, snapshot: @escaping () -> SetupSnapshot,
                onApply: @escaping @MainActor (TourChange) async -> Bool, onSetup: @escaping () -> Void,
                onEditFilter: (() -> Void)? = nil) {
        self.catalog = catalog
        self.snapshot = snapshot
        self.onApply = onApply
        self.onSetup = onSetup
        self.onEditFilter = onEditFilter
    }
}

enum TourSlide: Int, CaseIterable {
    case activities, filters, transforms, save, layout, appearance

    var title: String {
        switch self {
        case .activities: "Activity sets"
        case .filters: "Your own filters"
        case .transforms: "Favorite transforms"
        case .save: "Save to File"
        case .layout: "Choose your view"
        case .appearance: "CopyFrost in Light and Dark"
        }
    }

    var detail: String {
        switch self {
        case .activities: "Choose an activity or combine several to update both Custom lists when you apply."
        case .filters: "Pin a shortcut for the kinds of copies you look for most often."
        case .transforms: "Switch your transform shortcuts while keeping your History filters."
        case .save: "Choose a preferred format for saving text from an item’s More menu."
        case .layout: "Choose how History opens. Preview the list and the selected copy together."
        case .appearance: "Follow macOS or keep CopyFrost in Light or Dark."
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
        case .system: .init(id: "system", name: "System", description: "Follow the appearance of macOS.",
                            symbol: "desktopcomputer", sample: "System")
        case .light: .init(id: "light", name: "Light", description: "Keep light windows throughout the day.",
                           symbol: "sun.max", sample: "Light")
        case .dark: .init(id: "dark", name: "Dark", description: "Use dark windows throughout the day.",
                          symbol: "moon", sample: "Dark")
        }
    }
}

extension SetupTextFormat {
    var choice: SetupChoice {
        let detail: String
        let sample: String
        switch self {
        case .match: detail = "Keep the closest available text format."; sample = "Review.rtf"
        case .plain: detail = "Write the text in a UTF-8 file."; sample = "Review.txt"
        case .markdown: detail = "Save text in a Markdown file."; sample = "Review.md"
        }
        return .init(id: rawValue, name: title, description: detail, symbol: "doc.text", sample: sample)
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
            } else if let saved = pins.custom {
                pins.ids = saved
                pins.usesCustom = true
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
