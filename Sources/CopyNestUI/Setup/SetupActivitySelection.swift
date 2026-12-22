// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import CopyNestCore

/// Settings commits each edit immediately. The setup wizard keeps its own draft.
struct SetupActivitySelection {
    let catalog: SetupCatalog

    enum Action {
        case use(String, only: SetupLibrary?)
        case restore(SetupLibrary)
        case pin(String, in: SetupLibrary)
        case unpin(String, in: SetupLibrary)
        case move(String, by: Int, in: SetupLibrary)
        case pinAll(SetupLibrary)
    }

    func applying(_ action: Action, to snapshot: SetupSnapshot) -> SetupSnapshot {
        var next = snapshot
        switch action {
        case let .use(id, library):
            // A card can outlive a catalog refresh. Only an explicit Basic choice means Basic.
            guard catalog.activity(id) != nil else { return snapshot }
            let ids = id == catalog.basic.id ? [] : [id]
            if let library {
                next[library].suggest(library, activities: ids, catalog: catalog)
            } else {
                next.select(ids, catalog: catalog)
            }
        case .restore(let library):
            guard let saved = snapshot[library].custom else { return snapshot }
            next[library].ids = saved
            next[library].usesCustom = true
        case let .pin(id, library):
            guard catalog[library].contains(where: { $0.id == id }),
                  !snapshot[library].ids.contains(id) else { return snapshot }
            next[library].ids.append(id)
            next[library].saveCustom()
        case let .unpin(id, library):
            guard snapshot[library].ids.contains(id) else { return snapshot }
            next[library].ids.removeAll { $0 == id }
            next[library].saveCustom()
        case let .move(id, offset, library):
            let ids = snapshot[library].ids
            guard offset == -1 || offset == 1, let index = ids.firstIndex(of: id),
                  ids.indices.contains(index + offset) else { return snapshot }
            next[library].ids.swapAt(index, index + offset)
            next[library].saveCustom()
        case .pinAll(let library):
            guard !catalog[library].isEmpty else { return snapshot }
            next[library].ids = catalog[library].map(\.id)
            next[library].saveCustom()
        }
        return next
    }

    func activeName(_ library: SetupLibrary, in snapshot: SetupSnapshot) -> String {
        let pins = snapshot[library]
        if pins.usesCustom { return "Custom" }
        let source = pins.suggestedBy ?? snapshot.activities
        if source.isEmpty { return catalog.basic.choice.name }
        let names = source.compactMap { catalog.activity($0)?.choice.name }
        return names.isEmpty ? "Unavailable set" : names.joined(separator: " + ")
    }

    func available(_ library: SetupLibrary, query: String) -> [SetupChoice] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return catalog[library] }
        let matches: (String, String) -> Bool = HistoryTextMatch.matches
        return catalog[library].filter {
            matches($0.name, term) || matches($0.description, term) || matches($0.id, term)
        }
    }

    func recommendedNames(_ library: SetupLibrary, for activity: SetupActivity) -> [String] {
        catalog.suggestions(library, for: [activity.id]).compactMap { id in
            catalog[library].first { $0.id == id }?.name
        }
    }
}
