// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostUI

/// Japanese, Chinese and Korean input shows marked text that the bound text does not have yet.
@MainActor
final class PlaceholderCompositionTests: XCTestCase {
    private final class Entry: ObservableObject { @Published var text = "" }

    private struct Form: View {
        @ObservedObject var entry: Entry

        var body: some View {
            TextField("", text: $entry.text)
                .textFieldStyle(.plain)
                .mutedPlaceholder("Synthetic placeholder", shown: entry.text.isEmpty)
                .font(.system(size: 13))
                .padding(8).frame(width: 260, height: 40).background(.white)
        }
    }

    private func descendant<T: NSView>(_ type: T.Type, of view: NSView) -> T? {
        if let match = view as? T { return match }
        return view.subviews.lazy.compactMap { self.descendant(type, of: $0) }.first
    }

    private func settle() async throws { try await Task.sleep(for: .milliseconds(250)) }

    private func open(_ entry: Entry) async throws -> (NSWindow, NSTextView) {
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 260, height: 40), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = NSHostingView(rootView: Form(entry: entry))
        window.makeKeyAndOrderFront(nil)
        try await settle()
        let field = try XCTUnwrap(descendant(NSTextField.self, of: XCTUnwrap(window.contentView)))
        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
        editor.insertionPointColor = .clear
        try await settle()
        return (window, editor)
    }

    /// Dark points to the right of the two composed characters, where only the longer placeholder draws.
    private func inkAfterTheText(_ window: NSWindow) throws -> Int {
        let view = try XCTUnwrap(window.contentView)
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scale = bitmap.pixelsWide / Int(view.bounds.width)
        var ink = 0
        for x in (70 * scale)..<(200 * scale) {
            for y in (12 * scale)..<(28 * scale) where (bitmap.colorAt(x: x, y: y)?.brightnessComponent ?? 1) < 0.8 {
                ink += 1
            }
        }
        return ink
    }

    func testThePlaceholderLeavesWhileTextIsComposed() async throws {
        _ = NSApplication.shared
        let entry = Entry()
        let (window, editor) = try await open(entry)
        defer { window.close() }
        XCTAssertGreaterThan(try inkAfterTheText(window), 0, "The placeholder shows in an empty field")

        editor.setMarkedText("にほ", selectedRange: NSRange(location: 2, length: 0),
                             replacementRange: NSRange(location: NSNotFound, length: 0))
        try await settle()
        XCTAssertTrue(editor.hasMarkedText())
        XCTAssertEqual(entry.text, "", "The bound text follows only when the composition is committed")
        XCTAssertEqual(try inkAfterTheText(window), 0, "The placeholder must not lie over composed text")

        editor.setMarkedText("", selectedRange: NSRange(location: 0, length: 0),
                             replacementRange: NSRange(location: NSNotFound, length: 0))
        editor.unmarkText()
        try await settle()
        XCTAssertGreaterThan(try inkAfterTheText(window), 0, "An abandoned composition brings the placeholder back")
    }
}
#endif
