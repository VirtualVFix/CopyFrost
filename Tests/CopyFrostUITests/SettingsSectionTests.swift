// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import XCTest
@testable import CopyFrostUI

// Sidebar order drives navigation. AppStorage saves the section's raw string independently.
final class SettingsSectionTests: XCTestCase {

    func testSidebarOmitsUnavailableSync() {
        var expected: [SettingsSection] = [
            .general, .view, .activities, .filters, .transforms, .capture, .cleanup, .security, .keyboard, .permissions
        ]
        #if DEBUG && COPYFROST_TELEMETRY
        expected.append(.telemetry)
        #endif
        #if COPYFROST_LOGS
        expected.append(.logs)
        #endif
        XCTAssertEqual(SettingsSection.allCases, expected)
    }

    // #2: every section has a non-empty title, and the titles are the exact pre-refactor
    // .tabItem labels (a relabel that diverges from the shipped wording is caught here).
    func testEveryCaseHasNonEmptyTitle() {
        for section in SettingsSection.allCases {
            XCTAssertFalse(section.title.isEmpty, "\(section) has an empty title")
        }
        XCTAssertEqual(SettingsSection.general.title, "General")
        XCTAssertEqual(SettingsSection.view.title, "View")
        XCTAssertEqual(SettingsSection.capture.title, "Capture")
        XCTAssertEqual(SettingsSection.cleanup.title, "Clean Up History")
        XCTAssertEqual(SettingsSection.security.title, "Security")
        XCTAssertEqual(SettingsSection.sync.title, "Sync")
        XCTAssertEqual(SettingsSection.keyboard.title, "Keyboard")
        XCTAssertEqual(SettingsSection.permissions.title, "Permissions")
        #if COPYFROST_LOGS
        XCTAssertEqual(SettingsSection.logs.title, "Logs")
        #endif
    }

    // #3: every section has a non-empty SF Symbol, matching the pre-refactor .tabItem symbols
    // (a swapped or emptied symbol would ship the wrong sidebar icon).
    func testEveryCaseHasSystemImage() {
        for section in SettingsSection.allCases {
            XCTAssertFalse(section.systemImage.isEmpty, "\(section) has an empty systemImage")
        }
        XCTAssertEqual(SettingsSection.general.systemImage, "gearshape")
        XCTAssertEqual(SettingsSection.view.systemImage, "slider.horizontal.3")
        XCTAssertEqual(SettingsSection.capture.systemImage, "doc.on.clipboard")
        XCTAssertEqual(SettingsSection.cleanup.systemImage, "trash")
        XCTAssertEqual(SettingsSection.cleanup.sidebarImage, "trash")
        XCTAssertEqual(SettingsSection.general.sidebarImage, "gearshape")
        XCTAssertEqual(SettingsSection.security.systemImage, "lock")
        XCTAssertEqual(SettingsSection.sync.systemImage, "icloud")
        XCTAssertEqual(SettingsSection.keyboard.systemImage, "keyboard")
        XCTAssertEqual(SettingsSection.permissions.systemImage, "checkmark.shield")
        #if COPYFROST_LOGS
        XCTAssertEqual(SettingsSection.logs.systemImage, "list.bullet.rectangle")
        #endif
    }

    // #4: rawValues are stable identifiers and round-trip. The @AppStorage selection key
    // persists the rawValue; assert each one so a rename that would silently reset a user's
    // saved section to General is caught, and confirm SettingsSection(rawValue:) decodes back
    // to the same case.
    func testRawValuesAreStableForAppStorage() {
        var expected: [SettingsSection: String] = [
            .general: "general",
            .view: "view",
            .capture: "capture",
            .cleanup: "cleanup",
            .security: "security",
            .activities: "activities",
            .filters: "filters",
            .sync: "sync",
            .transforms: "transforms",
            .keyboard: "keyboard",
            .permissions: "permissions",
        ]
        #if COPYFROST_LOGS
        expected[.logs] = "logs"
        #endif
        #if DEBUG && COPYFROST_TELEMETRY
        expected[.telemetry] = "telemetry"
        #endif
        XCTAssertEqual(Set(expected.keys), Set(SettingsSection.allCases + [.sync]))
        for (section, savedID) in expected {
            XCTAssertEqual(section.rawValue, savedID)
            let restored = SettingsSection(rawValue: savedID)
            XCTAssertEqual(restored, section)
            XCTAssertEqual(restored?.availableSection, section == .sync ? .general : section)
        }
    }

    // #5: id == rawValue for every case (the List/Identifiable contract the sidebar relies on).
    func testIDMatchesRawValue() {
        for section in SettingsSection.allCases {
            XCTAssertEqual(section.id, section.rawValue)
        }
    }

    #if COPYFROST_LOGS
    func testLogsIsLastCase() {
        XCTAssertEqual(SettingsSection.allCases.last, .logs, "the Logs section must be appended LAST")
    }
    #else
    func testBuildWithoutLogsHasNoLogsSection() {
        XCTAssertNil(SettingsSection(rawValue: "logs"), "a stored Logs selection must fall back to General")
        XCTAssertFalse(SettingsSection.allCases.map(\.title).contains("Logs"))
        XCTAssertEqual(SettingsSection.allCases.last, lastWithoutLogs)
    }
    #endif

    private var lastWithoutLogs: SettingsSection {
        #if DEBUG && COPYFROST_TELEMETRY
        .telemetry
        #else
        .permissions
        #endif
    }

    func testLegacySyncSelectionStillDecodes() {
        XCTAssertEqual(SettingsSection(rawValue: "sync"), .sync)
        XCTAssertEqual(SettingsSection(rawValue: "sync")?.availableSection, .general)
        for section in SettingsSection.allCases {
            XCTAssertEqual(section.availableSection, section)
        }
    }

    // P2 (ui-13): the new Permissions section has the spec title + SF Symbol.
    func testPermissionsHasTitleAndSymbol() {
        XCTAssertEqual(SettingsSection.permissions.title, "Permissions")
        XCTAssertEqual(SettingsSection.permissions.systemImage, "checkmark.shield")
        XCTAssertFalse(SettingsSection.permissions.systemImage.isEmpty)
    }

    func testPermissionsRawValueStableAndLogsStillLast() {
        XCTAssertEqual(SettingsSection.permissions.rawValue, "permissions")
        XCTAssertEqual(SettingsSection(rawValue: "permissions"), .permissions)
        #if COPYFROST_LOGS
        XCTAssertEqual(SettingsSection.allCases.last, .logs, "the Logs section must stay LAST")
        #else
        XCTAssertEqual(SettingsSection.allCases.last, lastWithoutLogs)
        #endif
    }

    // P4 (ui-13): the @AppStorage selection key is exposed as one constant so the deep-link helper
    // (AppDelegate.openSettings(to:)) and the SettingsView @AppStorage write the SAME string.
    func testSelectionDefaultsKeyMatchesAppStorage() {
        XCTAssertEqual(SettingsSection.selectionDefaultsKey, "settings.selectedSection")
    }
}
#endif
