// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

struct TransformEditorSession {
    private(set) var draft: TransformDraft
    let editing: Bool
    /// The rows of a Steps recipe. Nil while the recipe is edited as text.
    private(set) var steps: [TransformStep]?
    private(set) var runID: UUID?
    private(set) var errorText: String?
    private(set) var hasRun = false
    private var lastExample: TransformExample?
    /// The name the editor chose. It changes with the example until someone types another one.
    private var givenName: String?

    init(_ draft: TransformDraft, in config: TransformConfig = .empty) {
        self.draft = draft
        editing = config.recipes.contains { $0.id == draft.id }
        lastExample = selectedExample
        givenName = editing ? nil : draft.name
        showSteps()
    }

    static func allows(_ mode: RecipeMode) -> Bool {
        mode == .steps
    }

    func canEdit(in config: TransformConfig) -> Bool {
        Self.allows(draft.mode) && !config.recipes.contains {
            $0.id == draft.id && !Self.allows($0.mode)
        }
    }

    func saveTitle(canPin: Bool) -> String {
        if editing { return String(localized: "Save changes") }
        return canPin && draft.enabled ? String(localized: "Save & pin") : String(localized: "Save transform")
    }

    func pinCandidate(in saved: TransformConfig) -> TransformID? {
        guard !editing, draft.enabled, let recipe = saved.recipes.first(where: { $0.id == draft.id }),
              saved.transform(withID: recipe.transformID) == .recipe(recipe) else { return nil }
        return recipe.transformID
    }

    var status: String {
        if runID != nil { return String(localized: "Running…") }
        if draft.output != nil { return String(localized: "Passed") }
        if errorText != nil { return String(localized: "Failed") }
        return hasRun ? String(localized: "Run again") : String(localized: "Not tested")
    }

    var name: String {
        get { draft.name }
        set { draft.name = newValue }
    }

    var enabled: Bool {
        get { draft.enabled }
        set { draft.enabled = newValue }
    }

    var sample: String {
        get { draft.sample }
        set {
            draft.sample = newValue
            invalidate()
        }
    }

    /// The recipe as text or code. Typing here drops the rows, so they never show an older recipe.
    var source: String {
        get { draft.source }
        set {
            draft.source = newValue
            steps = nil
            invalidate()
        }
    }

    // MARK: Steps

    var canShowSteps: Bool {
        draft.mode == .steps && steps == nil && TransformStep.rows(from: draft.source) != nil
    }

    /// Showing the rows leaves the saved text as it is. Only an edited row changes it.
    mutating func showSteps() {
        steps = draft.mode == .steps ? TransformStep.rows(from: draft.source) : nil
    }

    mutating func showText() { steps = nil }

    mutating func editSteps(_ edit: (inout [TransformStep]) -> Void) {
        guard var rows = steps else { return }
        edit(&rows)
        guard rows != steps else { return }
        steps = rows
        draft.source = TransformStep.source(of: rows)
        invalidate()
    }

    // MARK: Test

    private mutating func invalidate() {
        runID = nil
        errorText = nil
        draft.clearResult()
    }

    mutating func beginTest(in config: TransformConfig) {
        guard runID == nil, canEdit(in: config) else { return }
        invalidate()
        hasRun = true
        runID = UUID()
    }

    mutating func finishTest(_ token: UUID, result: Result<TransformDraft, Error>) {
        guard token == runID else { return }
        runID = nil
        switch result {
        case .success(var tested):
            // The name and the menu choice stay editable during a run.
            tested.name = draft.name
            tested.enabled = draft.enabled
            draft = tested
        case .failure(let error):
            errorText = (error as? TransformFailure).map { message(for: $0) } ?? String(localized: "The test could not finish.")
        }
    }

    /// Rows have numbers, not lines. Blank lines of the source have no row.
    private func message(for failure: TransformFailure) -> String {
        guard steps != nil, let line = failure.line else { return failure.presentationMessage }
        let row = draft.source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).prefix(line)
            .filter { !$0.allSatisfy(\.isWhitespace) }.count
        return String(localized: "Step \(row)") + " · " + failure.shownReason
    }

    mutating func rejectSave() {
        invalidate()
        errorText = String(localized: "Check the name and run the test again.")
    }

    mutating func clear() {
        invalidate()
        draft.sample = ""
    }

    // MARK: Examples

    var examples: [TransformExample] { TransformExample.examples(for: draft.mode) }

    var selectedExample: TransformExample? {
        examples.first { $0.source.utf8.elementsEqual(draft.source.utf8) }
    }

    mutating func select(_ example: TransformExample) {
        guard examples.contains(example) else { return }
        if !editing, draft.name.isEmpty || draft.name == givenName {
            draft.name = example.title
            givenName = example.title
        }
        draft.source = example.source
        draft.sample = example.sample
        lastExample = example
        showSteps()
        invalidate()
    }

    /// The second sample of the example, and back. A custom recipe goes through the samples of all of them.
    mutating func tryAnother() {
        // Several examples share a sample. Each text counts once, or the search below would start over at it.
        let samples = (selectedExample.map { [$0] } ?? examples).flatMap { [$0.sample, $0.counter] }
            .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        guard let first = samples.first else { return }
        let next = samples.firstIndex(of: draft.sample).map { $0 + 1 } ?? 0
        sample = next < samples.count ? samples[next] : first
    }

}

struct TransformExample: Equatable {
    let title: String
    let source: String
    let sample: String
    /// A second sample for the same recipe.
    let counter: String

    static func examples(for mode: RecipeMode) -> [Self] {
        switch mode {
        case .steps: return steps
        case .code:
            return []
        }
    }

    /// Keeps the spaces and markers of a sample out of its translation.
    private static func framed(_ before: String, _ text: String, _ after: String = "") -> String {
        before + text + after
    }

    private static let steps: [Self] = [
        Self(title: String(localized: "Tidy heading"), source: "trim()\nuppercase()",
             sample: framed("  ", String(localized: "harbor light", comment: "Made-up sample text. Keep line breaks, tabs and markers."), "  "),
             counter: framed("  ", String(localized: "Second draft", comment: "Made-up sample text. Keep line breaks, tabs and markers."), " ")),
        Self(title: String(localized: "Quote a line"), source: "trim()\nprefix(\"> \")",
             sample: framed("  ", String(localized: "A good day for sailing.", comment: "Made-up sample text. Keep line breaks, tabs and markers."), " "),
             counter: String(localized: "Notes from the pier", comment: "Made-up sample text. Keep line breaks, tabs and markers.")),
        Self(title: String(localized: "Review label"), source: #"replaceAll("TODO", "Review")"#,
             sample: framed("TODO: ", String(localized: "Verify three saved files.", comment: "Made-up sample text. Keep line breaks, tabs and markers.")),
             counter: framed("TODO: ", String(localized: "Send updated notes.", comment: "Made-up sample text. Keep line breaks, tabs and markers."))),
        Self(title: String(localized: "Clean lines"), source: "removeBlankLines()",
             sample: String(localized: "Harbor\n\nShore\n\nDunes", comment: "Made-up sample text. Keep line breaks, tabs and markers."),
             counter: "Alpha\n\nBeta")
    ] + TransformColorFormat.allCases.map { format in
        Self(title: String(localized: "Color to \(format.rawValue)"), source: "color(\"\(format.rawValue)\")",
             sample: "#0A84FF", counter: "#FFB13A")
    }

}
