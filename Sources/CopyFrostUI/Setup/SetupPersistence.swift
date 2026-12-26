// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyFrostCore
import Foundation

public extension SetupCatalog {
    func snapshot(_ settings: AppSettings) -> SetupSnapshot {
        let selections = settings.activitySelections
        func pins(_ library: SetupLibrary, _ id: String, _ custom: [String]?, _ origin: String?) -> SetupPins {
            let group = id == basic.id || id == "custom" ? [] : [id]
            let useCustom = id == "custom" && custom != nil
            var pins = SetupPins(ids: useCustom ? [] : suggestions(library, for: group),
                                 custom: custom, suggestedBy: group)
            if custom != nil {
                // Older preferences have only the shared Setup selection.
                let selected = selections.selectedActivities
                let legacy = selected.count == 1 ? selected[0] : basic.id
                pins.customOrigin = activity(origin ?? legacy)?.id ?? basic.id
                if id == "custom" { pins.restoreCustom() }
            }
            return pins
        }
        let format: SetupTextFormat = switch settings.exportTextPreference {
        case .automatic: .match
        case .plain: .plain
        case .markdown: .markdown
        }
        return .init(settings: settings, activities: selections.selectedActivities,
                     filters: pins(.filters, selections.filters, selections.customFilters, selections.customFilterOrigin),
                     transforms: pins(.transforms, selections.transforms, selections.customTransforms,
                                      selections.customTransformOrigin),
                     textFormat: format)
    }
}

public extension SetupSnapshot {
    var appliedSettings: AppSettings {
        var next = settings
        var lists = next.activitySelections
        let changedActivities = lists.selectedActivities != activities
        lists.selectedActivities = activities
        func store(_ pins: SetupPins, active: String, custom: inout [String]?, origin: inout String?) -> String {
            let group = pins.suggestedBy ?? activities
            let useCustom = pins.usesCustom || group.count > 1
            let id = useCustom ? "custom" : group.first ?? "basic"
            let saved = useCustom ? pins.ids : pins.custom
            // Leave an untouched legacy list alone until its shared fallback would change.
            if saved == nil {
                origin = nil
            } else if !pins.usesCustom && group.count > 1 {
                origin = "basic"
            } else if origin != nil || custom != saved || active != id || changedActivities {
                origin = pins.customOrigin ?? (group.count == 1 ? group[0] : "basic")
            }
            custom = saved
            return id
        }
        lists.filters = store(filters, active: lists.filters, custom: &lists.customFilters,
                              origin: &lists.customFilterOrigin)
        lists.transforms = store(transforms, active: lists.transforms, custom: &lists.customTransforms,
                                 origin: &lists.customTransformOrigin)
        next.activitySelections = lists
        next.exportTextPreference = switch textFormat {
        case .match: .automatic
        case .plain: .plain
        case .markdown: .markdown
        }
        return next
    }
}
#endif
