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
    #if DEBUG && COPYFROST_CODE_TOOLS
    private var alternate: (source: String, sample: String)?
    #endif

    init(_ draft: TransformDraft, in config: TransformConfig = .empty) {
        self.draft = draft
        editing = config.recipes.contains { $0.id == draft.id }
        lastExample = selectedExample
        givenName = editing ? nil : draft.name
        showSteps()
    }

    static func allows(_ mode: RecipeMode) -> Bool {
        #if DEBUG && COPYFROST_CODE_TOOLS
        true
        #else
        mode == .steps
        #endif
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
        #if DEBUG && COPYFROST_CODE_TOOLS
        alternate = nil
        #endif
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

    #if DEBUG && COPYFROST_CODE_TOOLS
    mutating func switchMode(_ mode: RecipeMode) {
        guard mode != draft.mode, let first = TransformExample.examples(for: mode).first else { return }
        let previous = (draft.source, draft.sample)
        draft.mode = mode
        draft.source = alternate?.source ?? first.source
        draft.sample = alternate?.sample ?? first.sample
        if draft.name.isEmpty {
            draft.name = first.title
            givenName = first.title
        }
        alternate = previous
        lastExample = selectedExample ?? first
        showSteps()
        invalidate()
    }

    /// Code that fails the next test, or the code of the last example again.
    mutating func showCodeExample(_ example: EditorCodeTools.Example) {
        guard draft.mode == .code else { return }
        let header = "def transform(text):\n    "
        switch example {
        case .type: source = header + "return 42"
        case .limit: source = header + "out = []\n    for i in range(1001):\n        out.append(text)\n    return \"\\n\".join(out)"
        case .restore: source = (lastExample ?? examples.first)?.source ?? source
        }
    }
    #endif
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
            #if DEBUG && COPYFROST_CODE_TOOLS
            return code
            #else
            return []
            #endif
        }
    }

    #if COPYFROST_NEW_TRANSFORM
    /// Starts with the first example. Its name gets a number while another transform has it.
    static func newDraft(in config: TransformConfig) -> TransformDraft {
        var draft = TransformDraft()
        draft.source = steps[0].source
        draft.sample = steps[0].sample
        let taken = Set(config.recipes.map { $0.name.lowercased() })
        let title = steps[0].title
        draft.name = ([title] + (2...).lazy.prefix(taken.count + 1).map { "\(title) \($0)" })
            .first { !taken.contains($0.lowercased()) } ?? title
        return draft
    }
    #endif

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

    #if DEBUG && COPYFROST_CODE_TOOLS
    private static let code: [Self] = [
        Self(title: "Tidy heading", source: #"""
            def transform(text):
                title = text.strip()
                return title.upper()
            """#, sample: steps[0].sample, counter: steps[0].counter),
        Self(title: "Quote a line", source: #"""
            def transform(text):
                return "> " + text.strip()
            """#, sample: steps[1].sample, counter: steps[1].counter),
        Self(title: "Review label", source: #"""
            def transform(text):
                return text.replace("TODO", "Review")
            """#, sample: steps[2].sample, counter: steps[2].counter),
        Self(title: "Clean lines", source: #"""
            def transform(text):
                return sub("\n+", "\n", text.strip())
            """#, sample: steps[3].sample, counter: steps[3].counter),
        Self(title: "Numbered list to bullets", source: #"""
            def transform(text):
                out = []
                for line in text.splitlines():
                    item = line.strip()
                    if match(r"^[0-9]+[.]", item):
                        value = sub(r"^[0-9]+[.] *", "", item)
                        out.append("- " + value)
                return "\n".join(out)
            """#, sample: "1. Read the brief\n2. Choose a palette\n3. Export the proof",
             counter: "1. Pack the camera\n2. Check the tide"),
        Self(title: "Clean a list", source: #"""
            def transform(text):
                out = []
                for name in text.split(","):
                    value = name.strip()
                    if value != "":
                        out.append(value.upper())
                return " · ".join(out)
            """#, sample: " coast, harbor, , lake ", counter: "dunes,, pier , shore"),
        Self(title: "Group by prefix", source: #"""
            def transform(text):
                out = []
                for line in text.splitlines():
                    if line.startswith("TODO "):
                        out.append("[ ] " + line.replace("TODO ", ""))
                    else:
                        out.append("[x] " + line)
                return "\n".join(out)
            """#, sample: "Review notes\nTODO Send artwork", counter: "TODO Book the boat\nPrint the map"),
        Self(title: "Collapse spaces", source: #"""
            def transform(text):
                return sub(r"\s+", " ", text.strip())
            """#, sample: "  Draft   title   for  review  ", counter: "Two   words")
    ]
    #endif
}
