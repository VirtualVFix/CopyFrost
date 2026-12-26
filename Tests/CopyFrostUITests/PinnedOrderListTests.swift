// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class PinnedOrderListTests: XCTestCase {
    private let ids = ["a", "b", "c", "d"]
    private let viewport = CGRect(x: 0, y: 0, width: 200, height: 200)
    /// Rows are 33 high with a gap of 5, so a row's middle is 16.5 below its top.
    private var frames: [String: CGRect] {
        Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
            (id, CGRect(x: 0, y: CGFloat(index) * 38, width: 200, height: 33))
        })
    }

    private func point(_ id: String, _ offset: CGFloat = 16.5, x: CGFloat = 60) throws -> CGPoint {
        CGPoint(x: x, y: try XCTUnwrap(frames[id]).minY + offset)
    }

    private func drag(_ reorder: ListReorder<String>, from start: CGPoint, to location: CGPoint,
                      trailingControl: CGFloat = 27) {
        reorder.update(start: start, location: location, frames: frames, ids: ids,
                       viewport: viewport, horizontal: false, trailingControl: trailingControl)
    }

    private func moves(_ reorder: ListReorder<String>, ids current: [String]? = nil) -> [[String]] {
        var moves: [[String]] = []
        reorder.finish(ids: current ?? ids) { moves.append([$0, $1]) }
        return moves
    }

    func testPointerHalfChoosesTheSideOfTheTargetRow() throws {
        for (offset, after) in [(CGFloat(4), false), (16, false), (16.5, true), (29, true)] {
            let reorder = ListReorder<String>(splitsRows: true)
            drag(reorder, from: try point("a"), to: try point("c", offset))
            XCTAssertEqual(reorder.source, "a")
            XCTAssertEqual(reorder.target, "c")
            XCTAssertEqual(reorder.after, after, "Offset \(offset)")
        }
    }

    func testDropNamesTheRowAtTheFinalIndex() throws {
        for (source, target, offset, expected) in [
            ("a", "c", CGFloat(25), "c"),
            ("a", "c", 8, "b"),
            ("d", "a", 25, "b"),
            ("d", "a", 8, "a"),
            ("a", "d", 25, "d")
        ] {
            let reorder = ListReorder<String>(splitsRows: true)
            drag(reorder, from: try point(source), to: try point(target, offset))
            XCTAssertEqual(moves(reorder), [[source, expected]], "\(source) to \(target) at \(offset)")
            XCTAssertFalse(reorder.dragging)
        }
    }

    func testDroppingARowOnItsOwnPlaceDoesNotMoveIt() throws {
        for (source, target, offset) in [("a", "b", CGFloat(8)), ("a", "a", 8), ("a", "a", 25),
                                         ("c", "b", 25), ("d", "c", 25)] {
            let reorder = ListReorder<String>(splitsRows: true)
            drag(reorder, from: try point(source), to: try point(target, offset))
            XCTAssertTrue(reorder.dragging)
            XCTAssertEqual(moves(reorder), [], "\(source) to \(target) at \(offset)")
        }
    }

    func testCancelledStaleAndOutsideDropsDoNotMove() throws {
        let reorder = ListReorder<String>(splitsRows: true)
        drag(reorder, from: try point("a"), to: try point("c", 25))
        reorder.cancel()
        XCTAssertEqual(moves(reorder), [])

        drag(reorder, from: try point("a"), to: try point("c", 25))
        XCTAssertEqual(moves(reorder, ids: ["b", "a", "c", "d"]), [])

        drag(reorder, from: try point("a"), to: CGPoint(x: 60, y: 260))
        XCTAssertNil(reorder.target)
        XCTAssertEqual(moves(reorder), [])

        drag(reorder, from: try point("a"), to: try point("c", 25))
        XCTAssertEqual(moves(reorder), [["a", "c"]], "A later drag works again")
    }

    func testDragStartingOnTheTrailingControlNeverStarts() throws {
        let reorder = ListReorder<String>(splitsRows: true)
        let control = try point("a", x: 190)
        drag(reorder, from: control, to: try point("c", 25))
        XCTAssertFalse(reorder.dragging)
        drag(reorder, from: control, to: try point("d", 25))
        XCTAssertFalse(reorder.dragging, "The same gesture stays ignored")
        XCTAssertEqual(moves(reorder), [])

        drag(reorder, from: try point("a", x: 150), to: try point("c", 25))
        XCTAssertTrue(reorder.dragging)
        XCTAssertEqual(moves(reorder), [["a", "c"]])
    }

    func testHintNamesAllOnlyForFilters() {
        XCTAssertEqual(PinnedOrderList.hint(for: .filters),
                       "Drag a row or select it and press ↑ or ↓ to reorder. All stays first. Changes save to Custom.")
        XCTAssertEqual(PinnedOrderList.hint(for: .transforms),
                       "Drag a row or select it and press ↑ or ↓ to reorder. Changes save to Custom.")
    }

    func testRowLabelSpeaksTheNameAndPosition() {
        XCTAssertEqual(PinnedOrderList.rowLabel("Code", index: 0, count: 3), "Code, 1 of 3")
        XCTAssertEqual(PinnedOrderList.rowLabel("Links", index: 2, count: 3), "Links, 3 of 3")
    }

    func testOnlyPlainUpAndDownArrowsMoveARow() {
        for extra: EventModifiers in [[], .numericPad] {
            XCTAssertEqual(PinnedOrderList.step(for: .upArrow, modifiers: extra), -1)
            XCTAssertEqual(PinnedOrderList.step(for: .downArrow, modifiers: extra), 1)
        }
        for key: KeyEquivalent in [.leftArrow, .rightArrow, .return, .space, "a"] {
            XCTAssertNil(PinnedOrderList.step(for: key, modifiers: []))
        }
        for modifier: EventModifiers in [.command, .option, .control, .shift] {
            for key: KeyEquivalent in [.upArrow, .downArrow] {
                XCTAssertNil(PinnedOrderList.step(for: key, modifiers: modifier))
                XCTAssertNil(PinnedOrderList.step(for: key, modifiers: modifier.union(.numericPad)))
            }
        }
    }
}
#endif
