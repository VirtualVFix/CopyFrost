// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class TransformResetTests: XCTestCase {
    func testBuiltinsRequiresConfirmationBeforeWriting() throws {
        var original = TransformConfig(rulesByBundleID: ["example.app": BuiltinTransform.jsonPretty.id])
        original.setEnabled(false, for: BuiltinTransform.urlDecode.id)
        original.options.colorFormat = .cmyk
        original.restoreTerminalOnCopy = true
        var current = original
        var writes = 0
        var opens = 0
        let binding = Binding(get: { current }, set: { current = $0; writes += 1 })
        let pane = TransformsSettingsPane(config: binding, onOpenHistory: { opens += 1 })
        try XCTUnwrap(pane.onOpenHistory)()
        XCTAssertEqual(opens, 1)
        let review = pane.restoreReview
        XCTAssertEqual(review.identifier, "transforms.reset")
        XCTAssertEqual(review.title, "Restore transform defaults?")
        XCTAssertEqual(writes, 0)
        XCTAssertEqual(current, original)

        pane.finish(review, confirmed: false)
        XCTAssertEqual(writes, 0)
        XCTAssertEqual(current, original)
        current.restoreTerminalOnCopy = false
        pane.finish(review, confirmed: true)
        XCTAssertEqual(writes, 0)
        XCTAssertEqual(current.rulesByBundleID, original.rulesByBundleID)

        pane.finish(pane.restoreReview, confirmed: true)
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(current, .empty)
    }
}
