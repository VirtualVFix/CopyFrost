// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public struct TransformRecipe: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let source: String
    public let mode: RecipeMode
    public fileprivate(set) var enabled: Bool
    public var transformID: TransformID { TransformID("recipe." + id.uuidString) }

    fileprivate init(draft: TransformDraft) {
        id = draft.id
        name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        source = draft.source
        mode = draft.mode
        enabled = draft.enabled
    }
}

/// Session state only. Saving copies an explicit allowlist into TransformRecipe.
public struct TransformDraft: Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var enabled: Bool
    public var mode: RecipeMode { didSet { output = nil } }
    public var source: String { didSet { output = nil } }
    public var sample: String { didSet { output = nil } }
    public fileprivate(set) var output: String?

    public mutating func clearResult() { output = nil }

    public init(editing recipe: TransformRecipe? = nil) {
        id = recipe?.id ?? UUID()
        name = recipe?.name ?? ""
        enabled = recipe?.enabled ?? true
        mode = recipe?.mode ?? .steps
        source = recipe?.source ?? "trim()\nuppercase()"
        sample = "  " + String(localized: "Draft title", comment: "Made-up sample text for a transform") + "  "
    }
}

extension TransformEngine {
    public func test(_ draft: TransformDraft) async throws -> TransformDraft {
        var tested = draft
        tested.output = try await executeRecipe(source: draft.source, mode: draft.mode, input: draft.sample)
        return tested
    }
}

#if DEBUG
extension TransformDraft {
    /// For the native fixtures, which have no transform service to ask.
    public func answered(_ output: String) -> TransformDraft {
        var tested = self
        tested.output = output
        return tested
    }
}
#endif

public struct TransformConfig: Codable, Hashable, Sendable {
    public var userScripts: [UserScript]
    public var rulesByBundleID: [String: TransformID]
    public var options = TransformOptions()
    public var restoreTerminalOnCopy = false
    public var disabledBuiltins: Set<TransformID> = []
    public private(set) var recipes: [TransformRecipe] = []
    /// The last known name of each rule's app, shown after the app is removed from this Mac.
    public private(set) var ruleAppNames: [String: String] = [:]

    public init(userScripts: [UserScript] = [], rulesByBundleID: [String: TransformID] = [:]) {
        self.userScripts = userScripts
        self.rulesByBundleID = rulesByBundleID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userScripts = try c.decode([UserScript].self, forKey: .userScripts)
        rulesByBundleID = try c.decode([String: TransformID].self, forKey: .rulesByBundleID)
        options = try c.decodeIfPresent(TransformOptions.self, forKey: .options) ?? .init()
        restoreTerminalOnCopy = try c.decodeIfPresent(Bool.self, forKey: .restoreTerminalOnCopy) ?? false
        disabledBuiltins = try c.decodeIfPresent(Set<TransformID>.self, forKey: .disabledBuiltins) ?? []
        recipes = try c.decodeIfPresent([TransformRecipe].self, forKey: .recipes) ?? []
        // A damaged label must not cost anyone their rules.
        ruleAppNames = (try? c.decodeIfPresent([String: String].self, forKey: .ruleAppNames)) ?? [:]
    }

    public static let empty = TransformConfig()

    public mutating func save(_ draft: TransformDraft) throws {
        guard draft.output != nil else { throw TransformFailure("Run a successful test before saving.") }
        let recipe = TransformRecipe(draft: draft)
        guard !recipe.name.isEmpty, recipe.name.utf8.count <= 120,
              !recipe.name.contains(where: \.isNewline) else {
            throw TransformFailure("Choose a name of 1–120 UTF-8 bytes on one line.")
        }
        let names = BuiltinTransform.allCases.flatMap { [$0.title, $0.englishTitle] }
            + recipes.filter { $0.id != recipe.id }.map(\.name)
        guard !names.contains(where: { $0.lowercased() == recipe.name.lowercased() }) else {
            throw TransformFailure("Choose a unique transform name.")
        }
        if let index = recipes.firstIndex(where: { $0.id == recipe.id }) { recipes[index] = recipe }
        else { recipes.append(recipe) }
    }

    public mutating func setEnabled(_ enabled: Bool, for id: TransformID) {
        if let index = recipes.firstIndex(where: { $0.transformID == id }) {
            recipes[index].enabled = enabled
        } else if BuiltinTransform.allCases.contains(where: { $0.id == id }) {
            if enabled { disabledBuiltins.remove(id) } else { disabledBuiltins.insert(id) }
        }
    }

    public mutating func removeRecipe(id: TransformID) {
        recipes.removeAll { $0.transformID == id }
        rulesByBundleID = rulesByBundleID.filter { $0.value != id }
        ruleAppNames = ruleAppNames.filter { rulesByBundleID[$0.key] != nil }
    }

    public mutating func setRule(_ transform: TransformID, for bundleID: String, appName: String? = nil) {
        rulesByBundleID[bundleID] = transform
        if let appName { ruleAppNames[bundleID] = appName }
    }

    public mutating func removeRule(for bundleID: String) {
        rulesByBundleID[bundleID] = nil
        ruleAppNames[bundleID] = nil
    }

    public mutating func restoreDefaults() {
        for index in recipes.indices { recipes[index].enabled = false }
        rulesByBundleID = [:]
        ruleAppNames = [:]
        disabledBuiltins = []
        options = .init()
        restoreTerminalOnCopy = false
    }

    public func availableTransforms() -> [Transform] {
        let counts = Dictionary(grouping: recipes, by: \.id)
        let active = recipes.filter { $0.enabled && counts[$0.id]?.count == 1 }
        return BuiltinTransform.allCases.filter { !disabledBuiltins.contains($0.id) }.map(Transform.builtin)
            + active.map(Transform.recipe)
    }

    public func transform(withID id: TransformID) -> Transform? {
        availableTransforms().first { $0.id == id }
    }

    public func autoTransform(forBundleID bundleID: String?) -> Transform? {
        guard let bundleID, let id = rulesByBundleID[bundleID] else { return nil }
        return transform(withID: id)
    }

    public func resolve(explicit id: TransformID?, bundleID: String?) -> Transform? {
        id.flatMap(transform(withID:)) ?? autoTransform(forBundleID: bundleID)
    }
}

public struct TransformStore {
    private let defaults: UserDefaults
    private let key = "ai.copyfrost.transforms.v1"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() -> TransformConfig {
        guard let data = defaults.data(forKey: key),
              let config = try? JSONDecoder().decode(TransformConfig.self, from: data)
        else { return .empty }
        return config
    }

    public func save(_ config: TransformConfig) {
        guard let data = try? JSONEncoder().encode(config) else { return }
        defaults.set(data, forKey: key)
    }
}
