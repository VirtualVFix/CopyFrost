// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import XCTest
@testable import CopyFrostUI

final class CN84PredicateTests: XCTestCase {
    func testOrdinaryRulesStillTestAndSaveInBothBuilds() {
        var draft = ActivityFilterDraft(rule: nil)
        draft.apply(.wildcard)
        draft.run()
        XCTAssertEqual(draft.result, true)
        XCTAssertEqual(draft.validatedRule(excluding: []), draft.rule)
    }

}
