// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostUI

/// The accessibility calls, on whatever object SwiftUI puts in the tree.
@objc private protocol BarElement {
    @objc optional func accessibilityChildren() -> [Any]?
    @objc optional func accessibilityIdentifier() -> String?
    @objc optional func accessibilityFrame() -> NSRect
    @objc optional func accessibilityValue() -> Any?
    @objc optional func isAccessibilityEnabled() -> Bool
    @objc optional func accessibilityPerformPress() -> Bool
}

@MainActor
final class CleanupSelectionBarTests: XCTestCase {
    private struct Fixture: View {
        var start: CleanupFocus?
        var moved: (CleanupFocus?) -> Void = { _ in }
        @State private var selected = 1
        @FocusState private var focus: CleanupFocus?

        var body: some View {
            CleanupSelectionBar(matched: 3, selected: selected, busy: false, focus: $focus,
                                selectMatches: { selected = $0 ? 3 : 0 })
                .onAppear { focus = start }
                .onChange(of: focus) { _, new in moved(new) }
        }
    }

    private let enhanced = NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")

    override func setUp() async throws {
        // SwiftUI builds its accessibility tree only once a client asks for it.
        NSApplication.shared.accessibilitySetValue(true, forAttribute: enhanced)
    }

    override func tearDown() async throws {
        NSApplication.shared.accessibilitySetValue(false, forAttribute: enhanced)
    }

    private func only(_ identifier: String, in view: LaidOutView,
                      file: StaticString = #filePath, line: UInt = #line) throws -> BarElement {
        var queue: [AnyObject] = [view.host], found: [BarElement] = [], seen: Set<ObjectIdentifier> = []
        while let next = queue.popLast() {
            guard seen.insert(ObjectIdentifier(next)).inserted else { continue }
            let element = unsafeBitCast(next, to: BarElement.self)
            if (element.accessibilityIdentifier?() ?? nil) == identifier { found.append(element) }
            queue += (element.accessibilityChildren?() ?? nil)?.map { $0 as AnyObject } ?? []
        }
        XCTAssertEqual(found.count, 1, identifier, file: file, line: line)
        return try XCTUnwrap(found.first, identifier, file: file, line: line)
    }

    private func midY(_ identifier: String, in view: LaidOutView) throws -> CGFloat {
        try XCTUnwrap(only(identifier, in: view).accessibilityFrame?()).midY
    }

    /// The card is 375 points wide in the 908 point window. At 260 the line does not fit.
    func testEachLinkStandsOnceBesideTheCountsOrUnderThem() throws {
        for (width, oneLine): (CGFloat, Bool) in [(375, true), (260, false)] {
            let view = LaidOutView(Fixture(), size: CGSize(width: width, height: 70))
            defer { view.close() }
            let counts = try midY("cleanup.matched", in: view)
            let all = try midY("cleanup.selectAll", in: view)
            XCTAssertEqual(try midY("cleanup.deselectAll", in: view), all, accuracy: 1)
            if oneLine {
                XCTAssertEqual(all, counts, accuracy: 2)
            } else {
                // Screen coordinates grow upward.
                XCTAssertLessThan(all, counts - 10)
            }
        }
    }

    /// Presses the link and waits for what it does on a later turn of the main actor.
    private func press(_ identifier: String, in view: LaidOutView) async throws {
        _ = try only(identifier, in: view).accessibilityPerformPress?()
        try await Task.sleep(for: .milliseconds(300))
        view.host.layoutSubtreeIfNeeded()
    }

    private func expect(_ selected: Int, off: String, on: String, in view: LaidOutView,
                        file: StaticString = #filePath, line: UInt = #line) throws {
        let count = try only("cleanup.selected", in: view, file: file, line: line).accessibilityValue?() ?? nil
        XCTAssertEqual(count as? String, "\(selected) selected", file: file, line: line)
        XCTAssertEqual(try only(off, in: view).isAccessibilityEnabled?(), false, off, file: file, line: line)
        XCTAssertEqual(try only(on, in: view).isAccessibilityEnabled?(), true, on, file: file, line: line)
    }

    func testAPressedLinkWithTheFocusHandsItToTheOneThatStaysEnabled() async throws {
        var moved: [CleanupFocus?] = []
        let view = LaidOutView(Fixture(start: .selectAll, moved: { moved.append($0) }),
                               size: CGSize(width: 375, height: 70))
        defer { view.close() }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(moved, [.selectAll], "The start focus did not arrive")
        guard moved == [.selectAll] else { return }

        try await press("cleanup.selectAll", in: view)
        try expect(3, off: "cleanup.selectAll", on: "cleanup.deselectAll", in: view)
        XCTAssertEqual(moved.last, .deselectAll)
        try await press("cleanup.deselectAll", in: view)
        try expect(0, off: "cleanup.deselectAll", on: "cleanup.selectAll", in: view)
        XCTAssertEqual(moved.last, .selectAll)
    }

    func testAPressedLinkWithoutTheFocusOnlyChangesTheSelection() async throws {
        var moved: [CleanupFocus?] = []
        let view = LaidOutView(Fixture(moved: { moved.append($0) }), size: CGSize(width: 375, height: 70))
        defer { view.close() }
        try await press("cleanup.selectAll", in: view)
        try expect(3, off: "cleanup.selectAll", on: "cleanup.deselectAll", in: view)
        try await press("cleanup.deselectAll", in: view)
        try expect(0, off: "cleanup.deselectAll", on: "cleanup.selectAll", in: view)
        XCTAssertEqual(moved, [])
    }
}
#endif
