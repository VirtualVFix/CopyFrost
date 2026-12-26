// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit) && (COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST)
import AppKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// Sizes measured on the studio's Help windows, below their title bar.
@MainActor
final class SupportFormLayoutTests: XCTestCase {

    func testWindowsTakeTheDesignHeights() {
        #if COPYFROST_FEEDBACK
        XCTAssertEqual(SupportFormView.height(.feedback, phase: .edit), 411)
        XCTAssertEqual(SupportFormView.height(.feedback, phase: .discard), 138)
        XCTAssertEqual(SupportFormView.height(.feedback, phase: .done(.copied)), 138)
        #endif
        #if COPYFROST_BUG_REPORT
        XCTAssertEqual(SupportFormView.height(.bug, phase: .edit), 658)
        XCTAssertEqual(SupportFormView.height(.bug, phase: .done(.saved)), 126)
        #endif
        #if COPYFROST_FEATURE_REQUEST
        XCTAssertEqual(SupportFormView.height(.feature, phase: .edit), 462)
        #endif
    }

    func testTextAreasTakeTheDesignHeights() {
        XCTAssertEqual([2, 3, 4, 6].map { SupportFormView.areaHeight(lines: $0) }, [54, 71, 89, 125])
    }

    #if COPYFROST_FEEDBACK
    func testFeedbackShowsThePencil() {
        XCTAssertEqual(SupportForm.feedback.symbol, "pencil")
    }

    func testReviewWindowHugsItsText() throws {
        let actions = SupportActions(openMail: { _, _ in false }, copy: { _ in false }, openPage: { _ in false },
                                     chooseFile: { _ in nil }, cancelChoosingFile: {}, write: { _, _ in false },
                                     loadLog: { nil })
        let model = SupportFormModel(form: .feedback, destination: nil,
                                     environment: SupportEnvironment(version: "0.1.0", build: "1",
                                                                     system: "macOS 15.6", chip: "Apple silicon"),
                                     actions: actions)
        model[.subject] = "Sample subject"
        model[.message] = "Sample message"
        model.review()
        var asked: [CGFloat] = []

        let view = LaidOutView(SupportFormView(model: model, close: {}, fit: { asked.append($0) }),
                               size: CGSize(width: 510, height: 411))
        defer { view.close() }

        XCTAssertEqual(try XCTUnwrap(asked.last), 271, accuracy: 4)
    }
    #endif

    #if DEBUG
    func testEveryFormWindowShowsTheDebugMarkInItsTitleBar() throws {
        _ = NSApplication.shared
        let support = SupportWindows(didClose: { _ in })
        defer { support.windows.forEach { $0.close() } }
        for form in SupportForm.allCases {
            support.show(form)
            let window = try XCTUnwrap(support.windows.first { $0.title == form.title })
            XCTAssertEqual(window.titlebarAccessoryViewControllers.map(\.layoutAttribute), [.trailing], form.id)
        }
    }
    #endif
}
#endif
