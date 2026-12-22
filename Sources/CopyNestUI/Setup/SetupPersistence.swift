// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyNestCore
import Foundation

public extension SetupCatalog {
    func snapshot(_ settings: AppSettings, captureEnabled: Bool) -> SetupSnapshot {
        let selections = settings.activitySelections
        func pins(_ library: SetupLibrary, _ id: String, _ custom: [String]?) -> SetupPins {
            let group = id == "custom" ? selections.selectedActivities : id == "basic" ? [] : [id]
            let useCustom = id == "custom" && custom != nil
            let active = useCustom ? custom ?? [] : suggestions(library, for: group)
            return SetupPins(ids: active, custom: custom, usesCustom: useCustom, suggestedBy: group)
        }
        let format: SetupTextFormat = switch settings.exportTextPreference {
        case .automatic: .match
        case .plain: .plain
        case .markdown: .markdown
        }
        return .init(settings: settings, captureEnabled: captureEnabled, activities: selections.selectedActivities,
                     filters: pins(.filters, selections.filters, selections.customFilters),
                     transforms: pins(.transforms, selections.transforms, selections.customTransforms),
                     textFormat: format)
    }
}

public extension SetupSnapshot {
    var appliedSettings: AppSettings {
        var next = settings
        var lists = next.activitySelections
        lists.selectedActivities = activities
        func store(_ pins: SetupPins, custom: inout [String]?) -> String {
            custom = pins.custom
            let origin = pins.suggestedBy ?? activities
            if pins.usesCustom || origin.count > 1 {
                custom = pins.ids
                return "custom"
            }
            return origin.first ?? "basic"
        }
        lists.filters = store(filters, custom: &lists.customFilters)
        lists.transforms = store(transforms, custom: &lists.customTransforms)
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
