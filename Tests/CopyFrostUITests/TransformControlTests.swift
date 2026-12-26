// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class TransformControlTests: XCTestCase {
    func testEveryBuiltinUsesItsGalleryGlyph() {
        let expected: [BuiltinTransform: TransformIcon] = [
            .terminalLayout: .terminal, .trimWhitespace: .text, .stripRichText: .document,
            .straightQuotes: .text, .jsonPretty: .code, .jsonMinify: .code,
            .base64Encode: .keyboard, .base64Decode: .keyboard, .urlDecode: .link, .colorFormat: .palette,
            .fence: .code, .ansi: .terminal, .prompt: .symbol("sparkle"), .context: .document,
            .extract: .code, .cleanmd: .text, .unwrap: .symbol("list.bullet"), .hyphens: .text,
            .bullets: .symbol("list.bullet"), .quote: .text, .linkmd: .link, .cite: .document,
            .dedupe: .symbol("list.bullet"), .sort: .symbol("list.bullet"),
            .csv: .symbol("tablecells"), .tablemd: .symbol("tablecells"), .cssToken: .palette,
            .imageMd: .symbol("photo"), .fileName: .document, .duration: .symbol("clock"),
            .timecode: .symbol("timer"), .srt: .symbol("video"),
            .untimed: .symbol("music.note"), .cueList: .symbol("music.note")
        ]
        for builtin in BuiltinTransform.allCases {
            let icon = TransformIcon(builtin)
            XCTAssertEqual(icon, expected[builtin])
            if case .symbol(let name) = icon {
                XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
            }
            XCTAssertEqual(NSHostingView(rootView: icon.fixedSize()).fittingSize, CGSize(width: 16, height: 16))
        }
    }

    func testEncodingAndDecodingExamplesUseTheSameCurrentProductName() throws {
        let encoding = TransformsSettingsPane.sample(for: .base64Encode)
        let decoding = TransformsSettingsPane.sample(for: .base64Decode)
        XCTAssertEqual(encoding, "CopyFrost")
        XCTAssertEqual(try BuiltinTransform.base64Decode.apply(decoding), encoding)
        XCTAssertEqual(try BuiltinTransform.base64Encode.apply(encoding), decoding)
    }

    func testEverySettingsExampleProducesAResult() throws {
        for builtin in BuiltinTransform.allCases {
            let sample = TransformsSettingsPane.sample(for: builtin)
            XCTAssertFalse(sample.isEmpty, builtin.title)
            XCTAssertFalse(try builtin.apply(sample).isEmpty, builtin.title)
        }
    }

    func testMethodAndReaderSwitchesHaveTheirDesignSizes() {
        for selected in [true, false] {
            let size = CGSize(width: 120, height: 27)
            #if DEBUG && COPYFROST_CODE_TOOLS
            let method = TransformMethodPicker(code: .constant(selected))
            XCTAssertEqual(NSHostingView(rootView: method.fixedSize()).fittingSize, CGSize(width: 114, height: 27))
            #else
            XCTAssertFalse(TransformEditorSession.allows(.code))
            #endif
            let reader = PreviewModePicker(title: "Markdown", preview: .constant(selected))
            XCTAssertEqual(NSHostingView(rootView: reader.fixedSize()).fittingSize, size)
            let editor = PreviewModePicker(title: "Editor mode", preview: .constant(selected), segmentWidth: 55)
            XCTAssertEqual(NSHostingView(rootView: editor.fixedSize()).fittingSize, CGSize(width: 114, height: 27))
        }
    }

    private func fields(in view: NSView) -> [NSTextView] {
        if let field = view as? NSTextView { return [field] }
        return view.subviews.flatMap { fields(in: $0) }
    }

    private func color(in field: NSTextView, at index: Int) -> NSColor? {
        field.layoutManager?.temporaryAttribute(.foregroundColor, atCharacterIndex: index,
                                                effectiveRange: nil) as? NSColor
    }

    func testTextAndImageEntriesUseOutlineGlyphs() throws {
        for (id, glyph) in [("text", TransformIcon.text), ("image", .picture), ("proxies", .external)] {
            let choice = try XCTUnwrap(PaperNestCatalog.filters.first { $0.id == id })
            XCTAssertEqual(TransformIcon(librarySymbol: choice.symbol), glyph, id)
        }
        XCTAssertNil(TransformIcon(librarySymbol: "link"))
    }

    func testOnlyEditableSourceIsHighlightedInBothModes() throws {
        for mode in RecipeMode.allCases {
            var draft = TransformDraft()
            draft.mode = mode
            // The comment keeps the Steps recipe in the text box.
            draft.source = mode == .steps ? #""RGB" # color"# : "def transform(text):\n    return text"
            draft.sample = "trim()"
            let host = NSHostingView(rootView: TransformEditor(config: .constant(.empty), initial: draft))
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = host
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            let editors = fields(in: host)
            #if !(DEBUG && COPYFROST_CODE_TOOLS)
            if mode == .code {
                XCTAssertFalse(editors.contains { $0.isEditable })
                continue
            }
            #endif
            let source = try XCTUnwrap(editors.first { $0.string == draft.source })
            let sample = try XCTUnwrap(editors.first { $0.string == draft.sample })
            XCTAssertTrue(source.isEditable && !source.isRichText)
            XCTAssertNil(color(in: sample, at: 0))
            let original = try XCTUnwrap(color(in: source, at: 0))
            XCTAssertTrue(window.makeFirstResponder(source))
            let undo = try XCTUnwrap(source.undoManager)
            XCTAssertFalse(undo.canUndo)
            source.insertText("# ", replacementRange: NSRange(location: 0, length: 0))
            source.breakUndoCoalescing()
            XCTAssertEqual(source.string, "# " + draft.source)
            XCTAssertNotEqual(try XCTUnwrap(color(in: source, at: 2)), original)
            XCTAssertTrue(undo.canUndo)
            undo.undo()
            XCTAssertEqual(source.string, draft.source)
            XCTAssertEqual(color(in: source, at: 0), original)
            XCTAssertEqual(sample.string, draft.sample)
        }
    }

    func testSourceColorsRespectEscapesRawPatternsAndUTF16Offsets() throws {
        let editor = NSTextView(usingTextLayoutManager: false)
        let source = #"""
        replaceAll("🪺 \"#1", 'final')
        if match(r"^[0-9]+[.]", text):
            return text.strip() + str(42) # comment "trim()"
        """#
        editor.string = source
        let selection = (source as NSString).range(of: "🪺")
        editor.setSelectedRange(selection)
        let original = NSAttributedString(attributedString: editor.attributedString())
        TransformSourceHighlight.apply(to: editor)
        XCTAssertEqual(editor.selectedRange(), selection)
        XCTAssertEqual(editor.attributedString(), original)
        func ink(_ token: String) throws -> NSColor {
            let range = (source as NSString).range(of: token)
            return try XCTUnwrap(color(in: editor, at: range.location))
        }
        func plain(_ token: String) -> Bool {
            color(in: editor, at: (source as NSString).range(of: token).location) == nil
        }
        let string = try ink("final")
        XCTAssertTrue(plain("replaceAll") && plain("strip") && plain("(r"), "The design colors no names or signs")
        XCTAssertEqual(try ink("#1"), string)
        XCTAssertEqual(try ink("[0-9]"), string)
        XCTAssertEqual(try ink("if"), try ink("return"))
        XCTAssertNotEqual(try ink("if"), string)
        XCTAssertNotEqual(try ink("42"), string)
        XCTAssertEqual(try ink("comment"), try ink("trim"))
        XCTAssertNotEqual(try ink("comment"), string)
    }

    func testOversizedSourceDropsStaleColorWithoutTruncating() {
        let editor = NSTextView(usingTextLayoutManager: false)
        let source = "# note" + String(repeating: "é", count: (TransformLimits.sourceBytes - 6) / 2)
        editor.string = source
        TransformSourceHighlight.apply(to: editor)
        XCTAssertNotNil(color(in: editor, at: 0))
        editor.insertText("!", replacementRange: NSRange(location: source.utf16.count, length: 0))
        TransformSourceHighlight.apply(to: editor)
        XCTAssertNil(color(in: editor, at: 0))
        XCTAssertEqual(editor.string, source + "!")
    }
}
