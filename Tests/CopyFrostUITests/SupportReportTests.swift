// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

#if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
/// What the support forms show and what leaves them: form texts, the report and the attached log.
@MainActor
final class SupportReportTests: XCTestCase {

    private let environment = SupportEnvironment(version: "0.1.0", build: "1",
                                                 system: "macOS 15.6", chip: "Apple silicon")
    private let environmentLine = "CopyFrost 0.1.0 (build 1) · macOS 15.6 · Apple silicon"

    private let folderName = "Quartz Ledger Folder"
    private let appName = "Marigold Notes"
    private let noticeName = "notice-for-quartz-7731"
    private let categoryName = "category-marigold"

    private var logEntries: [LogEntry] {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        return [
            LogEntry(timestamp: base, level: .info, category: "capture", source: .app,
                     message: "Copied 4 bytes from \(appName)"),
            LogEntry(timestamp: base.addingTimeInterval(1), level: .warning, category: "notice",
                     source: .notice, kind: .watchedFolderAccessLost, action: .grantFolderAccess,
                     noticeID: noticeName, message: "Access lost: \(folderName)"),
            LogEntry(timestamp: base.addingTimeInterval(2), level: .error, category: categoryName,
                     source: .app, message: "\(appName) could not open \(folderName)")
        ]
    }

    // MARK: - Feature form

    #if COPYFROST_FEATURE_REQUEST
    func testFeatureFormTitles() {
        let form = SupportForm.feature

        XCTAssertEqual(form.menuTitle, "Suggest a Feature…")
        XCTAssertEqual(form.title, "Suggest a Feature")
    }

    func testFeatureFormHeadingNoteAndFootnote() {
        let form = SupportForm.feature

        XCTAssertEqual(form.heading, "Website suggestions")
        XCTAssertEqual(form.note, "Tell us what you want to do and how the change would help.")
        XCTAssertEqual(form.reviewHeading, "Review your message")
        XCTAssertEqual(form.footnote, "No clipboard contents, files or logs are attached.")
    }

    func testFeatureFieldsInOrderWithTexts() {
        let fields = SupportForm.feature.fields

        XCTAssertEqual(fields.map(\.id), [.subject, .need, .idea])
        XCTAssertEqual(fields.map(\.title),
                       ["Feature name", "What problem would this solve?", "How should it work?"])
        XCTAssertEqual(fields.map(\.placeholder), [
            "Give your idea a short title",
            "Describe what you are trying to do.",
            "Describe the change you would like to see."
        ])
    }

    func testFeatureFieldLinesLimitsAndRequiredFlags() {
        let fields = SupportForm.feature.fields

        XCTAssertEqual(fields.map(\.lines), [1, 3, 4])
        XCTAssertEqual(fields.map(\.limit), [140, 3000, 3000])
        XCTAssertEqual(fields.map(\.required), [true, true, true])
    }

    func testFeatureFormTakesNoLogsAndNamesItsFile() {
        XCTAssertFalse(SupportForm.feature.takesLogs)
        XCTAssertEqual(SupportForm.feature.fileName, "CopyFrost suggestion.txt")
    }

    func testSuggestionReportSubjectAndText() {
        let report = SupportReport(form: .feature, values: [
            .idea: "Offer a second pinned row.",
            .subject: "  Two pinned rows \n",
            .need: "\nI keep more than one set of snippets.  "
        ], environment: environment, log: nil)

        XCTAssertEqual(report.subject, "CopyFrost suggestion: Two pinned rows")
        XCTAssertEqual(report.text, """
        Feature name
        Two pinned rows

        What problem would this solve?
        I keep more than one set of snippets.

        How should it work?
        Offer a second pinned row.
        """)
    }

    func testReportKeepsLineBreaksInsideAValue() {
        let report = SupportReport(form: .feature, values: [.idea: "First line\nSecond line"],
                                   environment: environment, log: nil)

        XCTAssertEqual(report.text, "How should it work?\nFirst line\nSecond line")
    }

    func testReportLeavesOutEmptyAndBlankFields() {
        let report = SupportReport(form: .feature, values: [
            .subject: "Two pinned rows",
            .need: "  \n\t ",
            .idea: ""
        ], environment: environment, log: nil)

        XCTAssertEqual(report.text, "Feature name\nTwo pinned rows")
    }

    func testReportIgnoresValuesOfFieldsTheFormDoesNotHave() {
        let report = SupportReport(form: .feature, values: [
            .subject: "Two pinned rows",
            .steps: "juniper",
            .email: "reader@example.com"
        ], environment: environment, log: nil)

        XCTAssertEqual(report.text, "Feature name\nTwo pinned rows")
    }

    func testSuggestionHasNoAppAndSystemBlock() {
        let report = SupportReport(form: .feature, values: [.subject: "Two pinned rows"],
                                   environment: environment, log: nil)

        XCTAssertFalse(report.text.contains("App and system"))
        XCTAssertFalse(report.text.contains(environmentLine))
    }

    func testSuggestionIgnoresALogThatIsPassedIn() throws {
        let log = try XCTUnwrap(SupportLog(entries: logEntries))
        let values: [SupportField.Key: String] = [.subject: "Two pinned rows"]

        let with = SupportReport(form: .feature, values: values, environment: environment, log: log)
        let without = SupportReport(form: .feature, values: values, environment: environment, log: nil)

        XCTAssertEqual(with, without)
        XCTAssertFalse(with.text.contains("App logs"))
        XCTAssertFalse(with.text.contains(log.text))
    }
    #endif

    // MARK: - Feedback form

    #if COPYFROST_FEEDBACK
    func testFeedbackFormTitles() {
        let form = SupportForm.feedback

        XCTAssertEqual(form.menuTitle, "Send Feedback…")
        XCTAssertEqual(form.title, "Send Feedback")
    }

    func testFeedbackFormHeadingNoteAndFootnote() {
        let form = SupportForm.feedback

        XCTAssertEqual(form.heading, "Private email")
        XCTAssertEqual(form.note,
                       "Share what works well or what could be better. Your message is intended for the CopyFrost team.")
        XCTAssertEqual(form.reviewHeading, "Review your message")
        XCTAssertEqual(form.footnote, "No clipboard contents, files or logs are attached.")
    }

    func testFeedbackFieldsInOrderWithTexts() {
        let fields = SupportForm.feedback.fields

        XCTAssertEqual(fields.map(\.id), [.subject, .message])
        XCTAssertEqual(fields.map(\.title), ["Subject", "Feedback"])
        XCTAssertEqual(fields.map(\.placeholder),
                       ["What is your feedback about?", "Describe your experience with CopyFrost."])
    }

    func testFeedbackFieldLinesLimitsAndRequiredFlags() {
        let fields = SupportForm.feedback.fields

        XCTAssertEqual(fields.map(\.lines), [1, 6])
        XCTAssertEqual(fields.map(\.limit), [140, 3000])
        XCTAssertEqual(fields.map(\.required), [true, true])
    }

    func testFeedbackFormTakesNoLogsAndNamesItsFile() {
        XCTAssertFalse(SupportForm.feedback.takesLogs)
        XCTAssertEqual(SupportForm.feedback.fileName, "CopyFrost feedback.txt")
    }

    func testFeedbackReportSubjectAndTextWithoutSystemOrLogs() throws {
        let log = try XCTUnwrap(SupportLog(entries: logEntries))

        let report = SupportReport(form: .feedback, values: [
            .subject: " Calm layout ",
            .message: "The strip is easy to scan.\n"
        ], environment: environment, log: log)

        XCTAssertEqual(report.subject, "CopyFrost feedback: Calm layout")
        XCTAssertEqual(report.text, "Subject\nCalm layout\n\nFeedback\nThe strip is easy to scan.")
    }
    #endif

    // MARK: - Bug form

    #if COPYFROST_BUG_REPORT
    private var bugValues: [SupportField.Key: String] {
        [
            .subject: "Panel stays open",
            .steps: "Open the panel.\nPress Escape.",
            .expected: "The panel closes.",
            .actual: "The panel stays.",
            .email: "reader@example.com"
        ]
    }

    private let bugFieldText = """
    Summary
    Panel stays open

    Steps to reproduce
    Open the panel.
    Press Escape.

    Expected result
    The panel closes.

    Actual result
    The panel stays.

    Reply email (optional)
    reader@example.com
    """

    func testBugFormTitles() {
        let form = SupportForm.bug

        XCTAssertEqual(form.menuTitle, "Report a Bug…")
        XCTAssertEqual(form.title, "Report a Bug")
    }

    func testBugFormHeadingNoteAndFootnote() {
        let form = SupportForm.bug

        XCTAssertEqual(form.heading, "Private email")
        XCTAssertEqual(form.note, "Describe the problem so the support team can reproduce it.")
        XCTAssertEqual(form.reviewHeading, "Review your report")
        XCTAssertEqual(form.footnote, "Logs exclude clipboard contents, file paths and account details.")
    }

    func testBugFieldsInOrderWithTexts() {
        let fields = SupportForm.bug.fields

        XCTAssertEqual(fields.map(\.id), [.subject, .steps, .expected, .actual, .email])
        XCTAssertEqual(fields.map(\.title), [
            "Summary", "Steps to reproduce", "Expected result", "Actual result", "Reply email (optional)"
        ])
        XCTAssertEqual(fields.map(\.placeholder), [
            "What went wrong?",
            "List the actions that led to the problem.",
            "What did you expect to happen?",
            "What happened instead?",
            "name@example.com"
        ])
    }

    func testBugFieldLinesLimitsAndRequiredFlags() {
        let fields = SupportForm.bug.fields

        XCTAssertEqual(fields.map(\.lines), [1, 3, 2, 2, 1])
        XCTAssertEqual(fields.map(\.limit), [140, 3000, 3000, 3000, 254])
        XCTAssertEqual(fields.map(\.required), [true, true, true, true, false])
    }

    func testBugFormTakesLogsAndNamesItsFile() {
        XCTAssertTrue(SupportForm.bug.takesLogs)
        XCTAssertEqual(SupportForm.bug.fileName, "CopyFrost bug report.txt")
    }

    func testBugReportWithoutLogEndsWithAppAndSystem() {
        let report = SupportReport(form: .bug, values: bugValues, environment: environment, log: nil)

        XCTAssertEqual(report.subject, "CopyFrost bug report: Panel stays open")
        XCTAssertEqual(report.text, bugFieldText + "\n\nApp and system\n" + environmentLine)
    }

    func testBugReportWithLogEndsWithTheExactLogText() throws {
        let log = try XCTUnwrap(SupportLog(entries: logEntries))

        let report = SupportReport(form: .bug, values: bugValues, environment: environment, log: log)

        XCTAssertEqual(report.text,
                       bugFieldText + "\n\nApp and system\n" + environmentLine
                       + "\n\nApp logs (3 events)\n" + log.text)
    }

    func testBugReportLeavesOutABlankReplyEmail() {
        var values = bugValues
        values[.email] = "   "

        let report = SupportReport(form: .bug, values: values, environment: environment, log: nil)

        XCTAssertFalse(report.text.contains("Reply email"))
    }

    func testBugReportCarriesNoNamesFromTheLog() throws {
        let entries = logEntries
        let log = try XCTUnwrap(SupportLog(entries: entries))

        let report = SupportReport(form: .bug, values: bugValues, environment: environment, log: log)

        for excluded in [folderName, appName, noticeName, categoryName] + entries.map(\.id.uuidString) {
            XCTAssertFalse(report.text.contains(excluded), excluded)
        }
    }
    #endif

    // MARK: - App and system

    func testEnvironmentLine() {
        XCTAssertEqual(environment.line, environmentLine)
    }

    func testEnvironmentLineFallsBackToZeroVersion() {
        for version in [nil, ""] as [String?] {
            let line = SupportEnvironment(version: version, build: "7",
                                          system: "macOS 15.6", chip: "Apple silicon").line

            XCTAssertEqual(line, "CopyFrost 0.0.0 (build 7) · macOS 15.6 · Apple silicon")
        }
    }

    func testEnvironmentLineDropsAMissingBuild() {
        for build in [nil, ""] as [String?] {
            let line = SupportEnvironment(version: "0.1.0", build: build,
                                          system: "macOS 15.6", chip: "Apple silicon").line

            XCTAssertEqual(line, "CopyFrost 0.1.0 · macOS 15.6 · Apple silicon")
        }
    }

    /// The whole line must match, so a device, host or user name cannot ride along.
    func testCurrentEnvironmentHoldsOnlyVersionSystemAndChipFamily() {
        #if arch(arm64)
        let chip = "Apple silicon"
        #else
        let chip = "Intel"
        #endif
        let pattern = "^CopyFrost [0-9]+(\\.[0-9]+)*( \\(build [0-9A-Za-z.]+\\))?"
            + " · macOS [0-9]+(\\.[0-9]+)* · \(chip)$"
        let line = SupportEnvironment.current.line

        XCTAssertNotNil(line.range(of: pattern, options: .regularExpression), line)
    }

    // MARK: - Attached log

    func testLogTextIsTheActivityExport() throws {
        let entries = logEntries
        let export = try ActivityExport.data(from: entries, level: nil, source: nil, search: "")

        let log = try XCTUnwrap(SupportLog(entries: entries))

        XCTAssertEqual(log.text, String(decoding: export, as: UTF8.self))
    }

    func testLogKeepsEventsButNoFolderAppNoticeCategoryOrEntryID() throws {
        let entries = logEntries

        let log = try XCTUnwrap(SupportLog(entries: entries))

        XCTAssertTrue(log.text.contains("capture"))
        XCTAssertTrue(log.text.contains("watchedFolderAccessLost"))
        for excluded in [folderName, appName, noticeName, categoryName] + entries.map(\.id.uuidString) {
            XCTAssertFalse(log.text.contains(excluded), excluded)
        }
    }

    func testLogSummaryCountsEvents() throws {
        let log = try XCTUnwrap(SupportLog(entries: logEntries))

        XCTAssertEqual(log.count, 3)
        XCTAssertEqual(log.summary, "App logs attached · 3 events")
    }

    func testLogSummaryUsesTheSingularForOneEvent() throws {
        let log = try XCTUnwrap(SupportLog(entries: Array(logEntries.prefix(1))))

        XCTAssertEqual(log.count, 1)
        XCTAssertEqual(log.summary, "App logs attached · 1 event")
    }

    func testAnEmptyLogSaysSoInsteadOfLookingUnavailable() throws {
        XCTAssertEqual(try XCTUnwrap(SupportLog(entries: [])).summary, "App logs attached · 0 events")
    }
}
#endif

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
        #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
        for form in SupportForm.allCases {
            texts += [form.menuTitle, form.title, form.heading, form.note,
                      form.reviewHeading, form.footnote, form.fileName]
            texts += form.fields.flatMap { [$0.title, $0.placeholder] }
        }
        #endif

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
