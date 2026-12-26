// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(ApplicationServices)
import XCTest
@testable import CopyFrostCore

/// The system request is replaced by a counter, so nothing here can show a prompt.
final class PasteAccessQuestionTests: XCTestCase {
    private final class Asks {
        var granted = false
        var count = 0
        var question: PasteAccessQuestion {
            PasteAccessQuestion(isGranted: { self.granted }, request: { self.count += 1 })
        }
    }

    private func settings(paste: Bool) -> AppSettings {
        var value = AppSettings.fresh
        value.autoPasteEnabled = paste
        return value
    }

    func testTurningPasteOnInSettingsAsksOnce() {
        let asks = Asks()
        asks.question.settingsChanged(from: settings(paste: false), to: settings(paste: true))
        XCTAssertEqual(asks.count, 1)
    }

    func testNothingElseInSettingsAsks() {
        let asks = Asks()
        let question = asks.question
        var other = settings(paste: true)
        other.maxItems = 200
        question.settingsChanged(from: settings(paste: true), to: settings(paste: true))
        question.settingsChanged(from: settings(paste: true), to: other)
        question.settingsChanged(from: settings(paste: false), to: settings(paste: false))
        question.settingsChanged(from: settings(paste: true), to: settings(paste: false))
        question.settingsChanged(from: settings(paste: true), to: .reset(
            from: settings(paste: true), awaitingSetup: false, limitRemovesRecords: false))
        XCTAssertEqual(asks.count, 0)
    }

    private func setup(_ state: CopyFrostSetupState, paste: Bool) -> AppSettings {
        var value = settings(paste: paste)
        value.setupState = state
        return value
    }

    func testFinishingTheFirstSetupAsksOnceWhenPasteIsOn() {
        for (before, after, count) in [(false, false, 0), (false, true, 1), (true, true, 1), (true, false, 0)] {
            let asks = Asks()
            asks.question.settingsChanged(from: setup(.pending, paste: before), to: setup(.finished, paste: after))
            XCTAssertEqual(asks.count, count, "\(before) to \(after)")
            XCTAssertEqual(PasteAccessQuestion.asks(from: setup(.pending, paste: before),
                                                    to: setup(.finished, paste: after)), count == 1)
        }
    }

    func testSkippingSetupNeverAsks() {
        let asks = Asks()
        for paste in [false, true] {
            asks.question.settingsChanged(from: setup(.pending, paste: paste), to: setup(.skipped, paste: paste))
        }
        XCTAssertEqual(asks.count, 0)
    }

    func testARepeatedSetupAsksOnlyWhenItTurnsPasteOn() {
        for state in [CopyFrostSetupState.finished, .skipped] {
            let asks = Asks()
            asks.question.settingsChanged(from: setup(state, paste: true), to: setup(.finished, paste: true))
            XCTAssertEqual(asks.count, 0)
            asks.question.settingsChanged(from: setup(state, paste: false), to: setup(.finished, paste: true))
            XCTAssertEqual(asks.count, 1)
        }
    }

    func testAnAlreadyAllowedAppIsNeverAsked() {
        let asks = Asks()
        asks.granted = true
        asks.question.settingsChanged(from: settings(paste: false), to: settings(paste: true))
        asks.question.settingsChanged(from: setup(.pending, paste: true), to: setup(.finished, paste: true))
        XCTAssertEqual(asks.count, 0)
    }
}
#endif
