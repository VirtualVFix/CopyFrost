// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
@testable import CopyNestUI

final class AboutCopyTests: XCTestCase {
    func testAboutUsesCopyFrostIdentityAndEnglishSetupAction() {
        XCTAssertEqual(AboutCopy.productName, "CopyFrost")
        XCTAssertEqual(AboutCopy.description, "Private clipboard history for your Mac.")
        XCTAssertEqual(AboutCopy.setup, "Set Up CopyFrost…")
    }

    func testProtectionExplainsLocalContentAndKeychain() {
        XCTAssertEqual(AboutCopy.protection,
                       "Saved content is encrypted on this Mac. Keychain protects the encryption key.")
    }

    func testAboutPreservesLicenseTermsAndDependencyNotice() {
        XCTAssertEqual(AboutCopy.license, "© 2026 CopyFrost · GNU GPL v3 or later")
        XCTAssertEqual(AboutCopy.attribution, "Copyright 2026 CopyNest contributors")
        XCTAssertEqual(AboutCopy.acknowledgements,
                       "CopyFrost uses the GNU GPL v3 or later. Bundled libraries retain their own licenses.")
    }

    func testProjectLinksStillOpenTheExistingRepositoryAndReadme() {
        XCTAssertEqual(AboutLinks.website.absoluteString, "https://github.com/VirtualVFix/CopyNest#readme")
        XCTAssertEqual(AboutLinks.sourceRepo.absoluteString, "https://github.com/VirtualVFix/CopyNest")
    }

    // MARK: - Version line

    func testVersionLineFull() {
        XCTAssertEqual(AboutCopy.versionLine(short: "0.1.0", build: "1"), "Version 0.1.0 (build 1)")
        XCTAssertEqual(AboutCopy.versionLine(short: "2.4.7", build: "103"), "Version 2.4.7 (build 103)")
    }

    func testVersionLineMissingBuildDropsSuffix() {
        XCTAssertEqual(AboutCopy.versionLine(short: "0.1.0", build: nil), "Version 0.1.0")
        XCTAssertEqual(AboutCopy.versionLine(short: "0.1.0", build: ""), "Version 0.1.0",
                       "an empty build string is treated the same as a missing one")
    }

    func testVersionLineMissingShortUsesFallback() {
        XCTAssertEqual(AboutCopy.versionLine(short: nil, build: nil), "Version 0.0.0")
        XCTAssertEqual(AboutCopy.versionLine(short: nil, build: "103"), "Version 0.0.0 (build 103)")
        XCTAssertEqual(AboutCopy.versionLine(short: "", build: nil), "Version 0.0.0",
                       "an empty short version uses the same 0.0.0 fallback")
    }
}
#endif
