// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum AppearanceChoice: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case system, light, dark
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }
}

public enum CopyFrostSetupState: String, Codable, Hashable, Sendable {
    case pending, skipped, finished
}

public enum ExportTextPreference: String, CaseIterable, Codable, Hashable, Sendable {
    case automatic, plain, markdown
    public var title: String {
        switch self {
        case .automatic: String(localized: "Match content")
        case .plain: String(localized: "Plain text")
        case .markdown: String(localized: "Markdown")
        }
    }
}

/// A nil Custom selection has never been saved. An empty selection is intentional.
public struct ActivitySelections: Codable, Equatable, Hashable, Sendable {
    public var filters = "basic"
    public var transforms = "basic"
    public var customFilters: [String]?
    public var customTransforms: [String]?
    public var customFilterOrigin: String?
    public var customTransformOrigin: String?
    public var selectedActivities: [String] = []

    public init() {}

    /// Editing the active list replaces Custom. Choosing an existing Custom list keeps its origin.
    public mutating func saveCustomFilters(_ ids: [String]) {
        if filters != "custom" { customFilterOrigin = filters }
        customFilters = ids
        filters = "custom"
    }

    var isValid: Bool {
        guard [filters, transforms, customFilterOrigin, customTransformOrigin]
            .allSatisfy({ ($0?.count ?? 0) <= 80 }) else { return false }
        return [customFilters ?? [], customTransforms ?? [], selectedActivities].allSatisfy {
            $0.count <= 200 && Set($0).count == $0.count && $0.allSatisfy { !$0.isEmpty && $0.count <= 100 }
        }
    }
}
