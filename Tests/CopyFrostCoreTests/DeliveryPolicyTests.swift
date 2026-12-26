// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class DeliveryPolicyTests: XCTestCase {
    private func read(_ settings: AppSettings) throws -> SettingsLoadResult {
        let suite = "CopyFrostTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(try JSONEncoder().encode(settings), forKey: "settings")
        return SettingsStore(defaults: defaults, key: "settings").loadReporting()
    }

    func testInvalidNumericSettingsCannotDisableExpiryOrPurgeAllItems() throws {
        var settings = AppSettings.default
        settings.maxItems = 0
        settings.maxImageBytes = -1
        settings.maxInlineTextBytes = Int.max
        settings.idleLockSeconds = -10
        settings.pollingIdleHz = 0
        settings.pollingBoostHz = 1e-200
        settings.pollingBoostSeconds = -2
        settings.requireTouchIDOnOpen = true
        settings.categoryTTLs[.text] = .days(-1)
        settings.categoryTTLs[.image] = .hours(Int.max)
        let result = try read(settings)
        let restored = result.settings
        XCTAssertTrue(AppSettings.maxItemsRange.contains(restored.maxItems))
        XCTAssertEqual(restored.maxImageBytes, AppSettings.default.maxImageBytes)
        XCTAssertEqual(restored.maxInlineTextBytes, AppSettings.default.maxInlineTextBytes)
        XCTAssertEqual(restored.idleLockSeconds, AppSettings.default.idleLockSeconds)
        XCTAssertEqual(restored.pollingIdleHz, AppSettings.default.pollingIdleHz)
        XCTAssertEqual(restored.pollingBoostHz, AppSettings.default.pollingBoostHz)
        XCTAssertEqual(restored.pollingBoostSeconds, AppSettings.default.pollingBoostSeconds)
        XCTAssertTrue(restored.requireTouchIDOnOpen)
        XCTAssertEqual(restored.categoryTTLs, AppSettings.default.categoryTTLs)
        XCTAssertTrue(result.report.fields.isSuperset(of: [
            "maxItems", "maxImageBytes", "maxInlineTextBytes", "idleLockSeconds",
            "pollingIdleHz", "pollingBoostHz", "pollingBoostSeconds", "categoryTTLs"
        ]))
        XCTAssertTrue(result.report.hasSecurityRelevantFallback)
    }

    func testCapacityOutOfRangeReportsRiskEvenAsOnlyCorruptField() throws {
        var settings = AppSettings.default
        settings.maxItems = Int.max
        let result = try read(settings)
        XCTAssertTrue(result.report.hasSecurityRelevantFallback)
        XCTAssertEqual(result.report.fields, ["maxItems"])
    }

    func testValidHistoricalValuesSurvive() throws {
        var settings = AppSettings.default
        settings.maxItems = 999
        settings.idleLockSeconds = 0
        settings.categoryTTLs[.text] = .minutes(12)
        let result = try read(settings)
        XCTAssertTrue(result.report.isEmpty)
        XCTAssertEqual(settings, result.settings)
    }

    func testAmbiguousScriptIDsAreNotOfferedOrAutoApplied() {
        let script = UserScript(name: "Sample", source: "function transform(i){return i}", enabled: true)
        let config = TransformConfig(userScripts: [script, script], rulesByBundleID: ["sample": script.transformID])
        XCTAssertNil(config.autoTransform(forBundleID: "sample"))
        XCTAssertFalse(config.availableTransforms().contains { $0.id == script.transformID })
        XCTAssertNotNil(config.transform(withID: BuiltinTransform.trimWhitespace.id))
    }

    func testProtectedCaptureLogOmitsExactSize() {
        for kind in [PrimaryType.credential, .text] {
            let item = ClipItem(contentRefs: [], primaryType: kind, byteSize: 987,
                                contentHash: Data(), classifierLabels: [.apiKey],
                                encryption: EncryptionMetadata(keyID: UUID()))
            let message = LogMessage.stored(item: item, sourceAppName: "Example")
            XCTAssertFalse(message.contains("987"))
            XCTAssertFalse(message.contains("bytes"))
        }
    }

    func testRecordingNoticeDoesNotGuaranteeProtection() {
        let notice = UserNotice.screenRecordingNeeded()
        XCTAssertFalse(notice.message.contains("hidden from capture"))
    }
}
