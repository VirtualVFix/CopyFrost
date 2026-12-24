// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore
import Foundation

struct TransformEditorSession {
    var draft: TransformDraft
    let editing: Bool
    private(set) var runID: UUID?
    private(set) var errorText: String?
    private(set) var hasRun = false
    #if DEBUG && COPYFROST_CODE_TOOLS
    private var alternate: (source: String, sample: String)?
    #endif

    init(_ draft: TransformDraft, in config: TransformConfig = .empty) {
        self.draft = draft
        editing = config.recipes.contains { $0.id == draft.id }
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
        if editing { return "Save changes" }
        return canPin && draft.enabled ? "Save & pin" : "Save transform"
    }

    func pinCandidate(in saved: TransformConfig) -> TransformID? {
        guard !editing, draft.enabled, let recipe = saved.recipes.first(where: { $0.id == draft.id }),
              saved.transform(withID: recipe.transformID) == .recipe(recipe) else { return nil }
        return recipe.transformID
    }

    var status: String {
        if runID != nil { return "Running…" }
        if draft.output != nil { return "Passed" }
        if errorText != nil { return "Failed" }
        return hasRun ? "Run again" : "Not tested"
    }

    mutating func invalidate() {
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
        case .success(let tested):
            draft = tested
        case .failure(let error):
            errorText = (error as? TransformFailure)?.presentationMessage ?? "The test could not finish."
        }
    }

    mutating func rejectSave() {
        invalidate()
        errorText = "Check the name and run the test again."
    }

    mutating func clear() {
        invalidate()
        draft.sample = ""
        #if DEBUG && COPYFROST_CODE_TOOLS
        alternate = nil
        #endif
    }

    var examples: [TransformExample] { TransformExample.examples(for: draft.mode) }

    var selectedExample: TransformExample? {
        examples.first { $0.source.utf8.elementsEqual(draft.source.utf8) }
    }

    mutating func select(_ example: TransformExample) {
        guard examples.contains(example) else { return }
        if !editing && (draft.name.isEmpty || draft.name == selectedExample?.suggestedName) {
            draft.name = example.suggestedName
        }
        draft.source = example.source
        draft.sample = example.sample
        invalidate()
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    mutating func switchMode(_ mode: RecipeMode) {
        guard mode != draft.mode, let first = TransformExample.examples(for: mode).first else { return }
        let previous = (draft.source, draft.sample)
        draft.mode = mode
        draft.source = alternate?.source ?? first.source
        draft.sample = alternate?.sample ?? first.sample
        if draft.name.isEmpty { draft.name = first.suggestedName }
        alternate = previous
        invalidate()
    }
    #endif
}

struct TransformExample: Equatable {
    let title: String
    let source: String
    let sample: String
    var failureName: String?
    var suggestedName: String { failureName ?? title }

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
    static func newDraft() -> TransformDraft {
        var draft = TransformDraft()
        draft.source = replace.source
        draft.sample = replace.sample
        return draft
    }
    #endif

    private static let replace = Self(title: "Replace text", source: #"replaceAll("draft", "final")"#,
                                      sample: "  release_draft_notes  ")

    private static let steps: [Self] = [
        replace,
        Self(title: "Trim and uppercase", source: "trim()\nuppercase()", sample: "  Draft title  "),
        Self(title: "Clean a title", source: "trim()\nreplaceAll(\"_\", \" \")", sample: "  draft_title  ")
    ] + TransformColorFormat.allCases.map { format in
        Self(title: "Color to \(format.rawValue)", source: "color(\"\(format.rawValue)\")", sample: "#0A84FF")
    } + [
        Self(title: "Unsupported operation", source: "trim()\ncapitalizeWords()",
             sample: "   field notes  ", failureName: "Short title"),
        Self(title: "Result too large",
             source: Array(repeating: #"replaceAll("x", "xxxxxxxxxx")"#, count: 4).joined(separator: "\n"),
             sample: "xxxxxxxxx", failureName: "Repeat a pattern")
    ]

    #if DEBUG && COPYFROST_CODE_TOOLS
    private static let code: [Self] = [
        Self(title: "Numbered list to bullets", source: #"""
            def transform(text):
                out = []
                for line in text.splitlines():
                    item = line.strip()
                    if match(r"^[0-9]+[.]", item):
                        value = sub(r"^[0-9]+[.] *", "", item)
                        out.append("- " + value)
                return "\n".join(out)
            """#, sample: "1. Read the brief\n2. Choose a palette\n3. Export the proof"),
        Self(title: "Clean a list", source: #"""
            def transform(text):
                out = []
                for name in text.split(","):
                    value = name.strip()
                    if value != "":
                        out.append(value.upper())
                return " · ".join(out)
            """#, sample: " coast, harbor, , lake "),
        Self(title: "Group by prefix", source: #"""
            def transform(text):
                out = []
                for line in text.splitlines():
                    if line.startswith("TODO "):
                        out.append("[ ] " + line.replace("TODO ", ""))
                    else:
                        out.append("[x] " + line)
                return "\n".join(out)
            """#, sample: "Review notes\nTODO Send artwork"),
        Self(title: "Collapse spaces", source: #"""
            def transform(text):
                return sub(r"\s+", " ", text.strip())
            """#, sample: "  Draft   title   for  review  "),
        Self(title: "Blocked operation", source: #"""
            def transform(text):
                return read_document(text)
            """#, sample: "Sample title", failureName: "Read a document"),
        Self(title: "Loop limit", source: #"""
            def transform(text):
                out = []
                for i in range(1001):
                    out.append(text)
                return "\n".join(out)
            """#, sample: "Coast", failureName: "Repeat lines")
    ]
    #endif
}
