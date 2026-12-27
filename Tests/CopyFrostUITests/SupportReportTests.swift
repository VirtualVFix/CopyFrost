// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// The Help pages and links, in builds with and without a contact form.
@MainActor
final class HelpPageTests: XCTestCase {

    // MARK: - Help pages and links

    func testHelpPagesInMenuOrder() {
        XCTAssertEqual(HelpPage.allCases, [.guide, .faq, .rate, .support, .privacy, .website])
    }

    func testHelpPageMenuTitles() {
        XCTAssertEqual(HelpPage.allCases.map(\.menuTitle), [
            "Getting Started", "Frequently Asked Questions", "Rate on the App Store…", "Support", "Privacy Policy", "Website"
        ])
    }

    func testHelpPageWindowTitlesDropTheEllipsis() {
        XCTAssertEqual(HelpPage.allCases.map(\.title), [
            "Getting Started", "Frequently Asked Questions", "Rate on the App Store", "Support", "Privacy Policy", "Website"
        ])
    }

    func testHelpPageDetails() {
        XCTAssertEqual(HelpPage.allCases.filter { $0.url == nil }.map(\.detail), [
            "This will open the Getting Started guide on the CopyFrost website.",
            "This will open the FAQ on the CopyFrost website.",
            "This will open the CopyFrost app page in the App Store once the listing is available.",
            "This will open the CopyFrost website when it is available."
        ])
    }

    func testSupportAndPrivacyOpenThePublicPagesOverHTTPS() {
        let base = "https://github.com/VirtualVFix/CopyFrost/blob/main/"
        XCTAssertEqual(HelpPage.support.url?.absoluteString, base + "SUPPORT.md")
        XCTAssertEqual(HelpPage.privacy.url?.absoluteString, base + "PRIVACY.md")
        for page in [HelpPage.support, .privacy] { XCTAssertEqual(page.url?.scheme, "https", page.menuTitle) }
    }

    func testTheOtherHelpPagesHaveNoAddressYet() {
        for page in [HelpPage.guide, .faq, .rate, .website] {
            XCTAssertNil(page.url, page.menuTitle)
        }
    }

    func testNoWebsiteOrSupportAddressIsConfiguredYet() {
        XCTAssertNil(AboutLinks.website)
        XCTAssertNil(AboutLinks.supportEmail)
        XCTAssertNil(AboutLinks.suggestionsPage)
    }

    func testSourceCodeLinkIsTheRepository() {
        XCTAssertEqual(AboutLinks.sourceRepo.absoluteString, "https://github.com/VirtualVFix/CopyFrost")
    }

    // MARK: - Words that never ship

    func testNoFormOrHelpTextUsesStudioWordsOrClaimsDelivery() {
        var texts = HelpPage.allCases.flatMap { [$0.menuTitle, $0.title, $0.detail] }

        for text in texts {
            for word in ["Use sample data", "Simulate", "Preview only", "Preview complete"] {
                XCTAssertNil(text.range(of: word, options: .caseInsensitive), "\(word) in: \(text)")
            }
            XCTAssertNil(text.range(of: "\\b(sent|submitted)\\b",
                                    options: [.regularExpression, .caseInsensitive]), text)
        }
    }
}
#endif
