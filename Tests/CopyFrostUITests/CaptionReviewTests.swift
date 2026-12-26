// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CopyFrostCore
@testable import CopyFrostUI

final class CaptionReviewTests: XCTestCase {
    private func row(_ type: PrimaryType, file: Bool = false, hasText: Bool = true,
                     redacted: Bool = false, expiresAt: Date? = nil) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: Date(), expiresAt: expiresAt, pinned: false, redacted: redacted,
                   byteSize: 1, preview: "", labels: [], hasPlainText: hasText && !file, revision: UUID(),
                   hasFileURL: file)
    }

    @MainActor
    func testOtherTransformsKeepsTrimButCannotSwitchToMediaOnCaptions() {
        let config = TransformConfig()
        let reserved: [BuiltinTransform] = [.fileName, .imageMd, .duration]
        for type in [PrimaryType.text, .image, .video, .music] {
            let item = row(type)
            let available = config.textReviewChoices(for: item)
            let choices = TransformReviewContainer.orderedTransforms(available, pinnedIDs: [])
            XCTAssertTrue(choices.contains(.builtin(.trimWhitespace)))
            for action in reserved {
                XCTAssertEqual(choices.contains(.builtin(action)), item.primaryType == .text)
            }
        }
    }

    func testStaleExplicitAndSourceRuleChoicesCannotUseCaptionText() throws {
        let source = "example.source"
        let name = BuiltinTransform.fileName.id
        let trim = BuiltinTransform.trimWhitespace.id
        var config = TransformConfig(rulesByBundleID: [source: name])
        let caption = row(.image)
        let rule = try XCTUnwrap(config.resolve(explicit: nil, bundleID: source))
        XCTAssertFalse(config.textReviewChoices(for: caption).contains(rule))
        XCTAssertTrue(config.textReviewChoices(for: row(.text)).contains(rule))

        let manual = try XCTUnwrap(config.resolve(explicit: trim, bundleID: source))
        XCTAssertTrue(config.textReviewChoices(for: caption).contains(manual))
        config.rulesByBundleID[source] = trim
        let allowedRule = try XCTUnwrap(config.resolve(explicit: nil, bundleID: source))
        XCTAssertTrue(config.textReviewChoices(for: caption).contains(allowedRule))
        let stale = try XCTUnwrap(config.resolve(explicit: name, bundleID: source))
        XCTAssertFalse(config.textReviewChoices(for: caption).contains(stale))
        config.setEnabled(false, for: trim)
        XCTAssertFalse(config.textReviewChoices(for: caption).contains(manual))
        XCTAssertNil(config.autoTransform(forBundleID: source))
        config.restoreDefaults()
        XCTAssertTrue(config.textReviewChoices(for: caption).contains(manual))
        XCTAssertFalse(config.textReviewChoices(for: caption).contains(rule))
    }

    func testCaptionHasExplicitOriginalCommandInBothDeliveryModes() throws {
        for (autoPaste, title) in [(false, "Copy original"), (true, "Copy without pasting")] {
            let entries = RowMenuModel.sections(for: row(.image), isLocked: false,
                                                autoPasteEnabled: autoPaste).flatMap { $0 }
            let original = try XCTUnwrap(entries.first { $0.action == .copyWithoutPasting })
            XCTAssertEqual(original.title, title)
            XCTAssertEqual(entries.first?.action, .paste)
        }
    }

    func testAutomaticMediaRuleExplainsHowToCopyOriginalInsteadOfDeliveringCaption() {
        let source = "example.source"
        for action in [BuiltinTransform.fileName, .imageMd, .duration] {
            let config = TransformConfig(rulesByBundleID: [source: action.id])
            for autoPaste in [false, true] {
                let command = autoPaste ? "Copy without pasting" : "Copy original"
                let message = "This source app rule can’t transform a caption. To copy the original, right-click the item in History and choose “\(command)”."
                for type in [PrimaryType.image, .video, .music] {
                    let caption = row(type)
                    XCTAssertEqual(config.resolve(explicit: nil, bundleID: source, for: caption,
                                                  autoPasteEnabled: autoPaste), .incompatibleRule(message))
                    XCTAssertEqual(config.resolve(explicit: BuiltinTransform.trimWhitespace.id, bundleID: source,
                                                  for: caption, autoPasteEnabled: autoPaste), .review(.builtin(.trimWhitespace)))
                }
                XCTAssertEqual(config.resolve(explicit: nil, bundleID: source, for: row(.text),
                                              autoPasteEnabled: autoPaste), .review(.builtin(action)))
            }
        }
    }

    func testValidCaptionRuleAndStaleExplicitChoicesStayDistinct() {
        let source = "example.source"
        let trim = BuiltinTransform.trimWhitespace.id
        let name = BuiltinTransform.fileName.id
        var config = TransformConfig(rulesByBundleID: [source: trim])
        let caption = row(.image)
        for autoPaste in [false, true] {
            XCTAssertEqual(config.resolve(explicit: nil, bundleID: source, for: caption,
                                          autoPasteEnabled: autoPaste), .review(.builtin(.trimWhitespace)))
            XCTAssertEqual(config.resolve(explicit: name, bundleID: source, for: caption,
                                          autoPasteEnabled: autoPaste), .cancel)
            XCTAssertEqual(config.resolve(explicit: nil, bundleID: nil, for: caption,
                                          autoPasteEnabled: autoPaste), .noRule)
        }
        config.setEnabled(false, for: name)
        XCTAssertEqual(config.resolve(explicit: name, bundleID: source, for: row(.text),
                                      autoPasteEnabled: true), .cancel)
        config.rulesByBundleID[source] = name
        XCTAssertEqual(config.resolve(explicit: nil, bundleID: source, for: caption,
                                      autoPasteEnabled: false), .noRule)
        config.setEnabled(true, for: name)
        for item in [row(.image, redacted: true), row(.image, expiresAt: .distantPast),
                     row(.image, hasText: false)] {
            XCTAssertEqual(config.resolve(explicit: nil, bundleID: source, for: item,
                                          autoPasteEnabled: true), .cancel)
        }
    }

    func testBinaryProtectedAndExpiredRowsHaveNoTextReview() {
        let config = TransformConfig()
        XCTAssertFalse(config.textReviewChoices(for: row(.image)).isEmpty)
        XCTAssertTrue(config.textReviewChoices(for: row(.image, hasText: false)).isEmpty)
        XCTAssertTrue(config.textReviewChoices(for: row(.image, redacted: true)).isEmpty)
        XCTAssertTrue(config.textReviewChoices(for: row(.image, expiresAt: .distantPast)).isEmpty)
    }

    func testFileContentsNeedVerificationAndKeepSupportedTextActions() {
        let config = TransformConfig()
        let document = row(.file, file: true)
        XCTAssertTrue(config.textReviewChoices(for: document).isEmpty)
        let choices = config.textReviewChoices(for: document, verifiedFile: true)
        XCTAssertEqual(choices, config.availableTransforms().filter { $0 != .builtin(.fileName) })
        XCTAssertTrue(config.textReviewChoices(for: row(.image), verifiedFile: true).isEmpty)
    }
}
