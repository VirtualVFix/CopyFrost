// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest

// The package test target cannot import the executable's private delivery method.
final class CN91TransformWiringTests: XCTestCase {
    private func deliverySource() throws -> String {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyFrostApp/AppDelegate.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        let start = try XCTUnwrap(source.range(of: "private func deliver("))
        let end = try XCTUnwrap(source[start.upperBound...].range(of: "func reportFailure("))
        return String(source[start.lowerBound..<end.lowerBound])
    }

    func testDelegateBindsSelectionBeforeSchedulingAnyReads() throws {
        let body = try deliverySource()
        let task = try XCTUnwrap(body.range(of: "delivery = Task"))
        let read = try XCTUnwrap(body.range(of: "query.pasteRequest("))
        XCTAssertTrue(body[..<task.lowerBound].contains("approval.revision"))
        XCTAssertTrue(body[..<task.lowerBound].contains("accessTicket("))
        XCTAssertFalse(body[read.upperBound...].contains("accessTicket("),
                       "A new ticket after the payload read can authorize a different selection")
    }

    func testReplacementAndFinalPasteCarrySelectionBeyondConfirmation() throws {
        let body = try deliverySource()
        let replace = try XCTUnwrap(body.range(of: "case .replace("))
        let use = try XCTUnwrap(body[replace.upperBound...].range(of: "case .use("))
        let branch = body[replace.upperBound..<use.lowerBound]
        XCTAssertTrue(branch.contains("saveText("))
        XCTAssertTrue(branch.contains("ifCurrent:"), "Replacement must receive the initiating permission")
        let lastRead = try XCTUnwrap(body.range(of: "query.deliveryRow(", options: .backwards))
        let paste = try XCTUnwrap(body[lastRead.upperBound...].range(of: "pasteCoordinator.paste("))
        XCTAssertTrue(body[lastRead.upperBound..<paste.lowerBound].contains("selection("),
                      "Recheck the initiating selection in the coordinator's delivery predicate")
    }
}
