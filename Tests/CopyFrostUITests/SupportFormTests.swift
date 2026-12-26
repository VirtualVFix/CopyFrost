// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && (COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST)
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// Records every hand-over instead of reaching Mail, the pasteboard, a browser or a save panel.
@MainActor
private final class Handoff {
    enum Event: Equatable {
        case mail(String, SupportReport)
        case copy(String)
        case page(URL)
        case save(String, String)
    }

    var events: [Event] = []
    var mailSucceeds = true
    var copySucceeds = true
    var pageSucceeds = true
    enum SaveResult { case saved, cancelled, failed }
    var saveResult = SaveResult.saved
    var saveCancels = 0
    var log: SupportLog?
    var logLoads = 0
    var suspendedLogs: SuspendedLogs?
    var suspendsSave = false
    var pendingSave: CheckedContinuation<Void, Never>?

    var actions: SupportActions {
        SupportActions(
            openMail: { address, report in
                self.events.append(.mail(address, report))
                return self.mailSucceeds
            },
            copy: { text in
                self.events.append(.copy(text))
                return self.copySucceeds
            },
            openPage: { url in
                self.events.append(.page(url))
                return self.pageSucceeds
            },
            chooseFile: { name in
                if self.suspendsSave {
                    await withCheckedContinuation { self.pendingSave = $0 }
                }
                return self.saveResult == .cancelled ? nil : URL(fileURLWithPath: "/synthetic/" + name)
            },
            cancelChoosingFile: { self.saveCancels += 1 },
            write: { text, url in
                self.events.append(.save(url.lastPathComponent, text))
                return self.saveResult == .saved
            },
            loadLog: {
                self.logLoads += 1
                if let suspended = self.suspendedLogs { return await suspended.load() }
                return self.log
            })
    }
}

/// Holds each log load until the test finishes it.
@MainActor
private final class SuspendedLogs {
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var results: [Int: SupportLog] = [:]

    var count: Int { waiting.count }

    func load() async -> SupportLog? {
        let index = waiting.count
        await withCheckedContinuation { waiting.append($0) }
        return results[index]
    }

    func finish(_ index: Int, with log: SupportLog?) {
        results[index] = log
        waiting[index].resume()
    }
}

/// The headless contract of one support form window: validation, the draft guard, the opt-in
/// log and the hand-over.
@MainActor
final class SupportFormTests: XCTestCase {

    private let environment = SupportEnvironment(version: "0.1.0", build: "1",
                                                 system: "macOS 15.6", chip: "Apple silicon")
    private let address = "support@example.com"
    private let page = URL(string: "https://example.com/suggest")!

    private let incomplete = "Complete the highlighted field before reviewing."
    private let badEmail = "Enter a valid email address or leave it blank."

    private var compiledForms: [SupportForm] {
        var forms: [SupportForm] = []
        #if COPYFROST_FEEDBACK
        forms.append(.feedback)
        #endif
        #if COPYFROST_BUG_REPORT
        forms.append(.bug)
        #endif
        #if COPYFROST_FEATURE_REQUEST
        forms.append(.feature)
        #endif
        return forms
    }

    private func makeModel(_ form: SupportForm,
                           destination: SupportForm.Destination? = nil,
                           handoff: Handoff) -> SupportFormModel {
        SupportFormModel(form: form, destination: destination,
                         environment: environment, actions: handoff.actions)
    }

    #if COPYFROST_FEATURE_REQUEST
    private func makeModel(destination: SupportForm.Destination? = nil,
                           handoff: Handoff) -> SupportFormModel {
        makeModel(.feature, destination: destination, handoff: handoff)
    }

    private func fillFeature(_ model: SupportFormModel) {
        model[.subject] = "Two pinned rows"
        model[.need] = "I keep two sets of snippets."
        model[.idea] = "Add a quillfeather row."
    }

    private func reviewedFeature(destination: SupportForm.Destination? = nil,
                                 handoff: Handoff) -> SupportFormModel {
        let model = makeModel(destination: destination, handoff: handoff)
        fillFeature(model)
        model.review()
        XCTAssertEqual(model.phase, .review)
        return model
    }
    #endif

    private func assertEmpty(_ model: SupportFormModel, file: StaticString = #filePath, line: UInt = #line) {
        let keys: [SupportField.Key] = [.subject, .message, .steps, .expected, .actual, .email, .need, .idea]
        for key in keys {
            XCTAssertEqual(model[key], "", "\(key)", file: file, line: line)
        }
        XCTAssertNil(model.log, file: file, line: line)
        XCTAssertFalse(model.logsRequested, file: file, line: line)
    }

    private func makeLog(events: Int = 2) throws -> SupportLog {
        let entries = (0..<events).map { index in
            LogEntry(timestamp: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                     level: .info, category: "capture", source: .app, message: "Synthetic event")
        }
        return try XCTUnwrap(SupportLog(entries: entries))
    }

    // MARK: - Offered forms and destinations

    func testCompiledFormsInMenuOrder() {
        XCTAssertEqual(SupportForm.allCases, compiledForms)
    }

    func testDebugOffersEveryCompiledFormWithoutAddresses() {
        XCTAssertEqual(SupportForm.offered(email: nil, page: nil, debug: true), compiledForms)
    }

    func testReleaseOffersNothingWithoutAddresses() {
        XCTAssertEqual(SupportForm.offered(email: nil, page: nil, debug: false), [])
    }

    func testReleaseOffersNothingWithTodaysAddresses() {
        XCTAssertEqual(SupportForm.offered(email: AboutLinks.supportEmail,
                                           page: AboutLinks.suggestionsPage, debug: false), [])
    }

    func testReleaseEmailAddressOffersOnlyTheMailForms() {
        var mailForms = compiledForms
        #if COPYFROST_FEATURE_REQUEST
        mailForms.removeAll { $0 == .feature }
        #endif
        XCTAssertEqual(SupportForm.offered(email: address, page: nil, debug: false), mailForms)
    }

    func testReleasePageAddressOffersOnlyTheSuggestion() {
        #if COPYFROST_FEATURE_REQUEST
        let pageForms: [SupportForm] = [.feature]
        #else
        let pageForms: [SupportForm] = []
        #endif
        XCTAssertEqual(SupportForm.offered(email: nil, page: page, debug: false), pageForms)
    }

    func testReleaseWithBothAddressesOffersEveryCompiledForm() {
        XCTAssertEqual(SupportForm.offered(email: address, page: page, debug: false), compiledForms)
    }

    #if COPYFROST_FEATURE_REQUEST
    func testSuggestionGoesToThePage() {
        XCTAssertEqual(SupportForm.feature.destination(email: address, page: page), .page(page))
        XCTAssertNil(SupportForm.feature.destination(email: address, page: nil))
    }
    #endif

    #if COPYFROST_FEEDBACK
    func testFeedbackGoesToMail() {
        XCTAssertEqual(SupportForm.feedback.destination(email: address, page: page), .mail(address))
        XCTAssertNil(SupportForm.feedback.destination(email: nil, page: page))
    }
    #endif

    #if COPYFROST_BUG_REPORT
    func testBugReportGoesToMail() {
        XCTAssertEqual(SupportForm.bug.destination(email: address, page: page), .mail(address))
        XCTAssertNil(SupportForm.bug.destination(email: nil, page: page))
    }
    #endif

    // MARK: - Validation

    #if COPYFROST_FEATURE_REQUEST
    func testNewFormStartsEmptyInEdit() {
        let model = makeModel(handoff: Handoff())

        XCTAssertEqual(model.phase, .edit)
        XCTAssertNil(model.problem)
        XCTAssertNil(model.failure)
        assertEmpty(model)
    }

    func testReviewReportsTheFirstEmptyFieldInFieldOrder() {
        let model = makeModel(handoff: Handoff())

        model.review()

        XCTAssertEqual(model.phase, .edit)
        XCTAssertEqual(model.problem?.field, .subject)
        XCTAssertEqual(model.problem?.message, incomplete)
    }

    func testReviewMovesToTheNextEmptyField() {
        let model = makeModel(handoff: Handoff())
        model[.subject] = "Two pinned rows"
        model[.idea] = "Add a second row."

        model.review()

        XCTAssertEqual(model.phase, .edit)
        XCTAssertEqual(model.problem?.field, .need)
        XCTAssertEqual(model.problem?.message, incomplete)
    }

    func testWhitespaceOnlyRequiredFieldIsEmpty() {
        let model = makeModel(handoff: Handoff())
        fillFeature(model)
        model[.need] = " \n\t "

        model.review()

        XCTAssertEqual(model.phase, .edit)
        XCTAssertEqual(model.problem?.field, .need)
        XCTAssertEqual(model.problem?.message, incomplete)
    }

    func testCompleteFormMovesToReview() {
        let model = makeModel(handoff: Handoff())
        fillFeature(model)

        model.review()

        XCTAssertEqual(model.phase, .review)
        XCTAssertNil(model.problem)
    }

    func testChangingTheBadFieldClearsTheProblem() {
        let model = makeModel(handoff: Handoff())
        model.review()

        model[.subject] = "T"

        XCTAssertNil(model.problem)
    }

    func testChangingAnotherFieldKeepsTheProblem() {
        let model = makeModel(handoff: Handoff())
        model.review()

        model[.need] = "I keep two sets of snippets."

        XCTAssertEqual(model.problem?.field, .subject)
    }

    func testEditReturnsToTheFormWithEverythingKept() {
        let model = reviewedFeature(handoff: Handoff())

        model.edit()

        XCTAssertEqual(model.phase, .edit)
        XCTAssertEqual(model[.subject], "Two pinned rows")
        XCTAssertEqual(model[.need], "I keep two sets of snippets.")
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testModelReportMatchesTheEnteredValues() {
        let model = reviewedFeature(handoff: Handoff())

        XCTAssertEqual(model.report, SupportReport(form: .feature, values: [
            .subject: "Two pinned rows",
            .need: "I keep two sets of snippets.",
            .idea: "Add a quillfeather row."
        ], environment: environment, log: nil))
    }
    #endif

    #if COPYFROST_BUG_REPORT
    private func fillBug(_ model: SupportFormModel) {
        model[.subject] = "Panel stays open"
        model[.steps] = "Open the panel, then press Escape."
        model[.expected] = "The panel closes."
        model[.actual] = "The panel stays."
    }

    func testBlankReplyEmailIsAllowed() {
        for email in ["", "   "] {
            let model = makeModel(.bug, handoff: Handoff())
            fillBug(model)
            model[.email] = email

            model.review()

            XCTAssertEqual(model.phase, .review)
            XCTAssertNil(model.problem)
        }
    }

    func testBadReplyEmailsAreRefused() {
        for email in ["reader", "reader@", "@example.com", "two words@example.com", "reader@@example.com"] {
            let model = makeModel(.bug, handoff: Handoff())
            fillBug(model)
            model[.email] = email

            model.review()

            XCTAssertEqual(model.phase, .edit, email)
            XCTAssertEqual(model.problem?.field, .email, email)
            XCTAssertEqual(model.problem?.message, badEmail, email)
        }
    }

    func testGoodReplyEmailsAreAccepted() {
        for email in ["reader@example.com", "first.last+tag@mail.example.org", " reader@example.com "] {
            let model = makeModel(.bug, handoff: Handoff())
            fillBug(model)
            model[.email] = email

            model.review()

            XCTAssertEqual(model.phase, .review, email)
            XCTAssertNil(model.problem, email)
        }
    }

    func testEmptyRequiredFieldIsReportedBeforeABadEmail() {
        let model = makeModel(.bug, handoff: Handoff())
        fillBug(model)
        model[.actual] = ""
        model[.email] = "reader"

        model.review()

        XCTAssertEqual(model.problem?.field, .actual)
        XCTAssertEqual(model.problem?.message, incomplete)
    }

    func testReplyEmailIsCutAt254Characters() {
        let model = makeModel(.bug, handoff: Handoff())

        model[.email] = String(repeating: "a", count: 254) + "z"

        XCTAssertEqual(model[.email], String(repeating: "a", count: 254))
    }
    #endif

    // MARK: - Limits

    #if COPYFROST_FEATURE_REQUEST
    func testOneLineFieldIsCutAt140Characters() {
        let model = makeModel(handoff: Handoff())

        model[.subject] = String(repeating: "a", count: 140) + "z"

        XCTAssertEqual(model[.subject], String(repeating: "a", count: 140))
    }

    func testTextAreaIsCutAt3000Characters() {
        let model = makeModel(handoff: Handoff())

        model[.need] = String(repeating: "a", count: 3000) + "z"

        XCTAssertEqual(model[.need], String(repeating: "a", count: 3000))
    }

    func testOneLineFieldTurnsLineBreaksIntoSpaces() {
        let model = makeModel(handoff: Handoff())

        model[.subject] = "Two\npinned\nrows"

        XCTAssertEqual(model[.subject], "Two pinned rows")
    }

    func testTextAreaKeepsLineBreaks() {
        let model = makeModel(handoff: Handoff())

        model[.need] = "First line\nSecond line"

        XCTAssertEqual(model[.need], "First line\nSecond line")
    }

    // MARK: - Draft guard

    func testEmptyFormClosesAtOnce() {
        let model = makeModel(handoff: Handoff())

        XCTAssertTrue(model.requestClose())
        XCTAssertNotEqual(model.phase, .discard)
    }

    func testWhitespaceOnlyTextCountsAsEmpty() {
        let model = makeModel(handoff: Handoff())
        model[.subject] = "   "
        model[.need] = "\n\t\n"

        XCTAssertTrue(model.requestClose())
        XCTAssertNotEqual(model.phase, .discard)
    }

    func testClosingADraftAsksBeforeDiscarding() {
        let model = makeModel(handoff: Handoff())
        model[.idea] = "Add a second row."

        XCTAssertFalse(model.requestClose())
        XCTAssertEqual(model.phase, .discard)
        XCTAssertEqual(model[.idea], "Add a second row.")
    }

    func testClosingFromReviewAsksBeforeDiscarding() {
        let model = reviewedFeature(handoff: Handoff())

        XCTAssertFalse(model.requestClose())
        XCTAssertEqual(model.phase, .discard)
    }

    func testKeepEditingReturnsToTheFormWithTextKept() {
        let model = makeModel(handoff: Handoff())
        fillFeature(model)
        _ = model.requestClose()

        model.keepEditing()

        XCTAssertEqual(model.phase, .edit)
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testKeepEditingReturnsToReview() {
        let model = reviewedFeature(handoff: Handoff())
        _ = model.requestClose()

        model.keepEditing()

        XCTAssertEqual(model.phase, .review)
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testSecondCloseRequestKeepsEditingTheForm() {
        let model = makeModel(handoff: Handoff())
        fillFeature(model)
        _ = model.requestClose()

        XCTAssertFalse(model.requestClose())
        XCTAssertEqual(model.phase, .edit)
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testSecondCloseRequestReturnsToReview() {
        let model = reviewedFeature(handoff: Handoff())
        _ = model.requestClose()

        XCTAssertFalse(model.requestClose())
        XCTAssertEqual(model.phase, .review)
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testDiscardClearsTheDraft() {
        let model = makeModel(handoff: Handoff())
        fillFeature(model)
        _ = model.requestClose()

        model.discard()

        assertEmpty(model)
        XCTAssertFalse(model.report.text.contains("quillfeather"))
    }

    func testANewFormStartsEmptyAfterADiscardedOne() {
        let handoff = Handoff()
        let first = makeModel(handoff: handoff)
        fillFeature(first)
        first.discard()

        let second = makeModel(handoff: handoff)

        XCTAssertEqual(second.phase, .edit)
        assertEmpty(second)
    }

    // MARK: - App logs

    func testAFormWithoutLogsIgnoresTheSwitch() async throws {
        let handoff = Handoff()
        handoff.log = try makeLog()
        let model = makeModel(handoff: handoff)

        await model.setLogs(true)

        XCTAssertEqual(handoff.logLoads, 0)
        XCTAssertNil(model.log)
        XCTAssertFalse(model.logsRequested)
        XCTAssertFalse(model.logsFailed)
    }
    #endif

    #if COPYFROST_BUG_REPORT
    func testLogsAreOffAndUnreadUntilSwitchedOn() throws {
        let handoff = Handoff()
        handoff.log = try makeLog()
        let model = makeModel(.bug, handoff: handoff)
        fillBug(model)

        model.review()

        XCTAssertEqual(handoff.logLoads, 0)
        XCTAssertFalse(model.logsRequested)
        XCTAssertNil(model.log)
        XCTAssertFalse(model.report.text.contains("App logs"))
    }

    func testSwitchingLogsOnAttachesThemToTheReport() async throws {
        let handoff = Handoff()
        let log = try makeLog()
        handoff.log = log
        let model = makeModel(.bug, handoff: handoff)

        await model.setLogs(true)

        XCTAssertEqual(handoff.logLoads, 1)
        XCTAssertTrue(model.logsRequested)
        XCTAssertEqual(model.log, log)
        XCTAssertFalse(model.logsFailed)
        XCTAssertTrue(model.report.text.hasSuffix(log.text))
    }

    func testSwitchingLogsOffClearsThem() async throws {
        let handoff = Handoff()
        handoff.log = try makeLog()
        let model = makeModel(.bug, handoff: handoff)
        await model.setLogs(true)

        await model.setLogs(false)

        XCTAssertFalse(model.logsRequested)
        XCTAssertNil(model.log)
        XCTAssertFalse(model.report.text.contains("App logs"))
    }

    func testRemovingLogsClearsThem() async throws {
        let handoff = Handoff()
        handoff.log = try makeLog()
        let model = makeModel(.bug, handoff: handoff)
        await model.setLogs(true)

        model.removeLogs()

        XCTAssertFalse(model.logsRequested)
        XCTAssertNil(model.log)
    }

    func testAFailedLogLoadLeavesTheSwitchOff() async {
        let handoff = Handoff()
        let model = makeModel(.bug, handoff: handoff)
        XCTAssertFalse(model.logsFailed)

        await model.setLogs(true)

        XCTAssertEqual(handoff.logLoads, 1)
        XCTAssertFalse(model.logsRequested)
        XCTAssertNil(model.log)
        XCTAssertTrue(model.logsFailed)
    }

    func testALogThatFinishesAfterSwitchingOffDoesNotAppear() async throws {
        let handoff = Handoff()
        let suspended = SuspendedLogs()
        handoff.suspendedLogs = suspended
        let log = try makeLog()
        let model = makeModel(.bug, handoff: handoff)
        let on = Task { await model.setLogs(true) }
        guard await reachedTestGate({ suspended.count == 1 }) else { return }
        XCTAssertTrue(model.logsRequested)

        let off = Task { await model.setLogs(false) }
        guard await reachedTestGate({ !model.logsRequested }) else { return }
        suspended.finish(0, with: log)
        await on.value
        await off.value

        XCTAssertNil(model.log)
        XCTAssertFalse(model.logsRequested)
    }

    func testALogThatFinishesAfterRemovalDoesNotAppear() async throws {
        let handoff = Handoff()
        let suspended = SuspendedLogs()
        handoff.suspendedLogs = suspended
        let log = try makeLog()
        let model = makeModel(.bug, handoff: handoff)
        let on = Task { await model.setLogs(true) }
        guard await reachedTestGate({ suspended.count == 1 }) else { return }

        model.removeLogs()
        suspended.finish(0, with: log)
        await on.value

        XCTAssertNil(model.log)
        XCTAssertFalse(model.logsRequested)
    }

    func testALogThatFinishesAfterDiscardDoesNotAppear() async throws {
        let handoff = Handoff()
        let suspended = SuspendedLogs()
        handoff.suspendedLogs = suspended
        let log = try makeLog()
        let model = makeModel(.bug, handoff: handoff)
        let on = Task { await model.setLogs(true) }
        guard await reachedTestGate({ suspended.count == 1 }) else { return }

        model.discard()
        suspended.finish(0, with: log)
        await on.value

        XCTAssertNil(model.log)
        XCTAssertFalse(model.logsRequested)
    }

    func testAnOlderLoadDoesNotReplaceANewerOne() async throws {
        let handoff = Handoff()
        let suspended = SuspendedLogs()
        handoff.suspendedLogs = suspended
        let older = try makeLog(events: 1)
        let newer = try makeLog(events: 3)
        let model = makeModel(.bug, handoff: handoff)
        let first = Task { await model.setLogs(true) }
        guard await reachedTestGate({ suspended.count == 1 }) else { return }
        model.removeLogs()
        let second = Task { await model.setLogs(true) }
        guard await reachedTestGate({ suspended.count == 2 }) else { return }

        suspended.finish(1, with: newer)
        await second.value
        suspended.finish(0, with: older)
        await first.value

        XCTAssertEqual(model.log, newer)
        XCTAssertTrue(model.logsRequested)
    }

    func testLogsAloneTriggerTheDraftGuard() async throws {
        let handoff = Handoff()
        let log = try makeLog()
        handoff.log = log
        let model = makeModel(.bug, handoff: handoff)
        await model.setLogs(true)

        XCTAssertFalse(model.requestClose())
        XCTAssertEqual(model.phase, .discard)
        model.keepEditing()
        XCTAssertEqual(model.log, log)
    }

    func testDiscardClearsTheLogs() async throws {
        let handoff = Handoff()
        handoff.log = try makeLog()
        let model = makeModel(.bug, handoff: handoff)
        fillBug(model)
        await model.setLogs(true)

        model.discard()

        assertEmpty(model)
    }

    func testANewBugReportStartsWithLogsOff() async throws {
        let handoff = Handoff()
        handoff.log = try makeLog()
        let first = makeModel(.bug, handoff: handoff)
        await first.setLogs(true)

        let second = makeModel(.bug, handoff: handoff)

        assertEmpty(second)
        XCTAssertEqual(handoff.logLoads, 1)
    }

    func testCopyingABugReportIncludesTheLogAndClearsIt() async throws {
        let handoff = Handoff()
        let log = try makeLog()
        handoff.log = log
        let model = makeModel(.bug, handoff: handoff)
        fillBug(model)
        await model.setLogs(true)
        model.review()
        let text = model.report.text
        XCTAssertTrue(text.hasSuffix(log.text))

        model.copy()

        XCTAssertEqual(handoff.events, [.copy(text)])
        XCTAssertEqual(model.phase, .done(.copied))
        assertEmpty(model)
    }

    func testCancelledSaveKeepsTheLog() async throws {
        let handoff = Handoff()
        handoff.saveResult = .cancelled
        let log = try makeLog()
        handoff.log = log
        let model = makeModel(.bug, handoff: handoff)
        fillBug(model)
        await model.setLogs(true)
        model.review()

        await model.save()

        XCTAssertEqual(model.phase, .review)
        XCTAssertEqual(model.log, log)
        XCTAssertTrue(model.logsRequested)
    }

    private func reviewedBug(log: SupportLog?, handoff: Handoff) async -> SupportFormModel {
        handoff.log = log
        let model = makeModel(.bug, handoff: handoff)
        fillBug(model)
        if log != nil { await model.setLogs(true) }
        model.review()
        XCTAssertEqual(model.phase, .review)
        XCTAssertEqual(model.log, log)
        return model
    }

    func testSavingABugReportWritesTheReviewedLog() async throws {
        let handoff = Handoff()
        let log = try makeLog()
        let model = await reviewedBug(log: log, handoff: handoff)
        let text = model.report.text
        XCTAssertTrue(text.hasSuffix(log.text))

        await model.save()

        XCTAssertEqual(handoff.events, [.save(SupportForm.bug.fileName, text)])
        XCTAssertEqual(model.phase, .done(.saved))
    }

    func testALogRemovedWhileTheSavePanelIsOpenIsNeverWritten() async throws {
        let handoff = Handoff()
        handoff.suspendsSave = true
        let log = try makeLog()
        let model = await reviewedBug(log: log, handoff: handoff)
        let saving = Task { await model.save() }
        guard await reachedTestGate({ handoff.pendingSave != nil }) else { return }

        // The app locked or masked its content while the panel was open.
        model.removeLogs()
        XCTAssertEqual(handoff.saveCancels, 1, "The open save panel goes away with the log")
        // The person may have pressed Save in the same moment.
        handoff.pendingSave?.resume()
        await saving.value

        XCTAssertEqual(handoff.events, [], "Nothing is written once the reviewed log is gone")
        XCTAssertEqual(model.phase, .review)
        XCTAssertNil(model.log)
        XCTAssertFalse(model.logsRequested)
        XCTAssertNil(model.failure)
        XCTAssertEqual(model[.subject], "Panel stays open")
    }

    func testAReportWithoutALogStillSavesAfterLogsAreRemoved() async {
        let handoff = Handoff()
        handoff.suspendsSave = true
        let model = await reviewedBug(log: nil, handoff: handoff)
        let text = model.report.text
        let saving = Task { await model.save() }
        guard await reachedTestGate({ handoff.pendingSave != nil }) else { return }

        model.removeLogs()
        XCTAssertEqual(handoff.saveCancels, 0, "A panel for text without a log stays open")
        handoff.pendingSave?.resume()
        await saving.value

        XCTAssertEqual(handoff.events, [.save(SupportForm.bug.fileName, text)])
        XCTAssertEqual(model.phase, .done(.saved))
    }
    #endif

    // MARK: - Nothing leaves before review

    #if COPYFROST_FEATURE_REQUEST
    private func callEveryHandOver(_ model: SupportFormModel) async {
        model.openInMail()
        model.copy()
        model.copyAndOpenPage()
        await model.save()
    }

    func testNothingIsHandedOverFromTheForm() async {
        for destination in [SupportForm.Destination.mail(address), .page(page)] {
            let handoff = Handoff()
            let model = makeModel(destination: destination, handoff: handoff)
            fillFeature(model)

            await callEveryHandOver(model)

            XCTAssertEqual(handoff.events, [])
            XCTAssertEqual(model.phase, .edit)
            XCTAssertEqual(model[.idea], "Add a quillfeather row.")
        }
    }

    func testNothingIsHandedOverWhileAskingToDiscard() async {
        for destination in [SupportForm.Destination.mail(address), .page(page)] {
            let handoff = Handoff()
            let model = reviewedFeature(destination: destination, handoff: handoff)
            _ = model.requestClose()

            await callEveryHandOver(model)

            XCTAssertEqual(handoff.events, [])
            XCTAssertEqual(model.phase, .discard)
        }
    }

    // MARK: - Copy and save

    func testCopyHandsOverTheReportText() {
        let handoff = Handoff()
        let model = reviewedFeature(handoff: handoff)
        let text = model.report.text

        model.copy()

        XCTAssertEqual(handoff.events, [.copy(text)])
        XCTAssertEqual(model.phase, .done(.copied))
        XCTAssertNil(model.failure)
    }

    func testFailedCopyStaysInReviewWithTheDraft() {
        let handoff = Handoff()
        handoff.copySucceeds = false
        let model = reviewedFeature(handoff: handoff)

        model.copy()

        XCTAssertEqual(model.phase, .review)
        XCTAssertNotNil(model.failure)
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testSaveHandsOverTheFileNameAndText() async {
        let handoff = Handoff()
        let model = reviewedFeature(handoff: handoff)
        let text = model.report.text

        await model.save()

        XCTAssertEqual(handoff.events, [.save("CopyFrost suggestion.txt", text)])
        XCTAssertEqual(model.phase, .done(.saved))
        XCTAssertNil(model.failure)
    }

    func testCancelledSaveStaysInReviewWithoutAFailure() async {
        let handoff = Handoff()
        handoff.saveResult = .cancelled
        let model = reviewedFeature(handoff: handoff)

        await model.save()

        XCTAssertEqual(model.phase, .review)
        XCTAssertNil(model.failure)
        XCTAssertEqual(model[.subject], "Two pinned rows")
        XCTAssertEqual(model[.need], "I keep two sets of snippets.")
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testFailedSaveStaysInReviewWithTheDraft() async {
        let handoff = Handoff()
        handoff.saveResult = .failed
        let model = reviewedFeature(handoff: handoff)

        await model.save()

        XCTAssertEqual(model.phase, .review)
        XCTAssertNotNil(model.failure)
        XCTAssertEqual(model[.subject], "Two pinned rows")
        XCTAssertEqual(model[.need], "I keep two sets of snippets.")
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testTheDraftIsKeptUntilSaveFinishes() async {
        let handoff = Handoff()
        handoff.suspendsSave = true
        let model = reviewedFeature(handoff: handoff)
        let saving = Task { await model.save() }
        guard await reachedTestGate({ handoff.pendingSave != nil }) else { return }

        XCTAssertEqual(model.phase, .review)
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")

        handoff.pendingSave?.resume()
        await saving.value

        XCTAssertEqual(model.phase, .done(.saved))
        assertEmpty(model)
    }

    func testFailureMessagesDoNotClaimDelivery() async {
        let handoff = Handoff()
        handoff.copySucceeds = false
        handoff.saveResult = .failed
        let copied = reviewedFeature(handoff: handoff)
        let saved = reviewedFeature(handoff: handoff)

        copied.copy()
        await saved.save()

        for message in [copied.failure ?? "", saved.failure ?? ""] {
            XCTAssertFalse(message.isEmpty)
            XCTAssertNil(message.range(of: "\\b(sent|submitted)\\b",
                                       options: [.regularExpression, .caseInsensitive]), message)
        }
    }

    // MARK: - Copy and open the page

    func testCopyAndOpenPageCopiesFirstThenOpensTheConfiguredPage() {
        let handoff = Handoff()
        let model = reviewedFeature(destination: .page(page), handoff: handoff)
        let text = model.report.text

        model.copyAndOpenPage()

        XCTAssertEqual(handoff.events, [.copy(text), .page(page)])
        XCTAssertEqual(model.phase, .done(.copied))
    }

    func testTheOpenedAddressCarriesNoneOfTheText() {
        let handoff = Handoff()
        let model = reviewedFeature(destination: .page(page), handoff: handoff)
        XCTAssertTrue(model.report.text.contains("quillfeather"))

        model.copyAndOpenPage()

        let opened = handoff.events.compactMap { event -> String? in
            if case .page(let url) = event { return url.absoluteString }
            return nil
        }
        XCTAssertEqual(opened, ["https://example.com/suggest"])
    }

    func testPageIsNotOpenedWhenTheCopyFails() {
        let handoff = Handoff()
        handoff.copySucceeds = false
        let model = reviewedFeature(destination: .page(page), handoff: handoff)
        let text = model.report.text

        model.copyAndOpenPage()

        XCTAssertEqual(handoff.events, [.copy(text)])
        XCTAssertEqual(model.phase, .review)
        XCTAssertNotNil(model.failure)
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testFailedPageOpenStaysInReviewWithTheDraft() {
        let handoff = Handoff()
        handoff.pageSucceeds = false
        let model = reviewedFeature(destination: .page(page), handoff: handoff)

        model.copyAndOpenPage()

        XCTAssertEqual(model.phase, .review)
        XCTAssertNotNil(model.failure)
        XCTAssertEqual(model[.idea], "Add a quillfeather row.")
    }

    func testCopyAndOpenPageNeedsAPageDestination() {
        for destination in [nil, SupportForm.Destination.mail(address)] {
            let handoff = Handoff()
            let model = reviewedFeature(destination: destination, handoff: handoff)

            model.copyAndOpenPage()

            XCTAssertEqual(handoff.events, [])
            XCTAssertEqual(model.phase, .review)
        }
    }

    func testOpenInMailNeedsAMailDestination() {
        for destination in [nil, SupportForm.Destination.page(page)] {
            let handoff = Handoff()
            let model = reviewedFeature(destination: destination, handoff: handoff)

            model.openInMail()

            XCTAssertEqual(handoff.events, [])
            XCTAssertEqual(model.phase, .review)
        }
    }

    #endif

    // MARK: - Mail

    #if COPYFROST_FEEDBACK
    private func reviewedFeedback(handoff: Handoff) -> SupportFormModel {
        let model = makeModel(.feedback, destination: .mail(address), handoff: handoff)
        model[.subject] = "Calm layout"
        model[.message] = "The strip is easy to scan."
        model.review()
        XCTAssertEqual(model.phase, .review)
        return model
    }

    func testOpenInMailHandsOverTheAddressAndReport() {
        let handoff = Handoff()
        let model = reviewedFeedback(handoff: handoff)
        let report = SupportReport(form: .feedback, values: [
            .subject: "Calm layout",
            .message: "The strip is easy to scan."
        ], environment: environment, log: nil)

        model.openInMail()

        XCTAssertEqual(handoff.events, [.mail(address, report)])
        XCTAssertEqual(model.phase, .done(.openedInMail))
        assertEmpty(model)
    }

    func testFailedMailDraftStaysInReviewWithTheDraft() {
        let handoff = Handoff()
        handoff.mailSucceeds = false
        let model = reviewedFeedback(handoff: handoff)

        model.openInMail()

        XCTAssertEqual(model.phase, .review)
        XCTAssertNotNil(model.failure)
        XCTAssertEqual(model[.message], "The strip is easy to scan.")
    }
    #endif

    // MARK: - After Done

    #if COPYFROST_FEATURE_REQUEST
    func testDoneKeepsNoDraft() {
        let model = reviewedFeature(handoff: Handoff())

        model.copy()

        assertEmpty(model)
        XCTAssertFalse(model.report.text.contains("quillfeather"))
    }

    func testDoneWindowClosesWithoutAsking() {
        let model = reviewedFeature(handoff: Handoff())
        model.copy()

        XCTAssertTrue(model.requestClose())
        XCTAssertEqual(model.phase, .done(.copied))
    }

    func testDoneHandsNothingOverAgain() async {
        let handoff = Handoff()
        let model = reviewedFeature(destination: .page(page), handoff: handoff)
        model.copy()
        let events = handoff.events

        await callEveryHandOver(model)

        XCTAssertEqual(handoff.events, events)
    }
    #endif
}
#endif
