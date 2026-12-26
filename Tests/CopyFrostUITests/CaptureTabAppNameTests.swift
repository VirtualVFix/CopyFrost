// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

// The Capture tab shows a friendly name for each denied bundle id, falling back to the bundle id
// itself when the app is not installed (a default-list app the user never had). The real lookup is
// NSWorkspace, which a unit test can't drive, so the lookup is injectable; here we feed a lookup
// that returns nil to pin the fallback. Metadata only; the helper never touches clipboard content.
@MainActor
final class CaptureTabAppNameTests: XCTestCase {

    // Unknown bundle id (lookup returns nil) -> the bundle id is shown verbatim, unchanged.
    func testUnknownBundleIDFallsBackToBundleID() {
        let unknown = "com.example.not-installed.copyfrost-fallback-test"
        let name = CaptureTab.appDisplayName(forBundleID: unknown, lookup: { _ in nil })
        XCTAssertEqual(name, unknown, "an uninstalled app must fall back to its bundle id")
    }

    private func rows(_ denied: Set<String>) -> [IgnoredApp] { IgnoredApp.rows(denied, lookup: { _ in nil }) }

    func testEveryDefaultIdentifierHasANameAndOneNameMakesOneRow() {
        XCTAssertEqual(Set(IgnoredApp.knownNames.keys), AppSettings.defaultDeniedBundleIDs)
        let apps = rows(AppSettings.defaultDeniedBundleIDs)
        XCTAssertEqual(apps.map(\.name),
                       ["1Password", "Bitwarden", "Dashlane", "KeePassXC", "Keychain Access", "LastPass", "Passwords"])
        XCTAssertEqual(apps.first?.identifiers, [
            "com.1password.1password", "com.agilebits.onepassword-osx-helper", "com.agilebits.onepassword7"
        ])
        XCTAssertTrue(apps.allSatisfy { $0.note == nil })
    }

    func testRemovingARowRemovesItsIdentifiersAndAddingOneBringsThemAllBack() throws {
        let password = try XCTUnwrap(rows(AppSettings.defaultDeniedBundleIDs).first)
        var denied = AppSettings.defaultDeniedBundleIDs.subtracting(password.identifiers)
        XCTAssertFalse(rows(denied).contains { $0.name == "1Password" })
        XCTAssertEqual(denied.count, AppSettings.defaultDeniedBundleIDs.count - 3)

        denied.formUnion(IgnoredApp.identifiers(for: "com.agilebits.onepassword7"))
        XCTAssertEqual(denied, AppSettings.defaultDeniedBundleIDs)
        XCTAssertEqual(IgnoredApp.identifiers(for: "com.example.unknown"), ["com.example.unknown"])
    }

    func testAppsThatOnlyShareAnInstalledNameKeepTheirOwnRows() {
        let denied: Set = ["com.example.one", "com.example.two", "com.1password.1password"]
        let apps = IgnoredApp.rows(denied, lookup: { _ in URL(fileURLWithPath: "/1Password") })
        XCTAssertEqual(apps.map(\.identifiers),
                       [["com.1password.1password"], ["com.example.one"], ["com.example.two"]])
        XCTAssertEqual(apps.count, IgnoredApp.count(denied))
        XCTAssertEqual(denied.subtracting(apps[1].identifiers), ["com.1password.1password", "com.example.two"])
    }

    func testUnknownIdentifiersKeepTheirOwnRows() {
        let apps = rows(["com.example.one", "com.example.two"])
        XCTAssertEqual(apps.map(\.name), ["com.example.one", "com.example.two"])
        XCTAssertEqual(apps.map(\.note), ["Not installed", "Not installed"])
        let installed = IgnoredApp.rows(["com.example.one"], lookup: { _ in URL(fileURLWithPath: "/Synthetic App") })
        XCTAssertEqual(installed.map(\.name), ["Synthetic App"])
        XCTAssertEqual(installed.map(\.note), [nil])
    }
}
#endif
