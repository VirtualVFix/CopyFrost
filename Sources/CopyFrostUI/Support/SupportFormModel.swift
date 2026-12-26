// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
import Combine
import Foundation

/// Everything a form can do with the reviewed text. Nothing here makes a request.
struct SupportActions {
    var openMail: @MainActor (String, SupportReport) -> Bool
    var copy: @MainActor (String) -> Bool
    var openPage: @MainActor (URL) -> Bool
    /// Asks where to save the named file. Nil when the person cancels.
    var chooseFile: @MainActor (String) async -> URL?
    var cancelChoosingFile: @MainActor () -> Void
    var write: @MainActor (String, URL) -> Bool
    var loadLog: @MainActor () async -> SupportLog?
}

@MainActor
final class SupportFormModel: ObservableObject {
    enum Outcome: Equatable { case openedInMail, copied, saved }
    enum Phase: Equatable { case edit, review, discard, done(Outcome) }
    struct Problem: Equatable {
        let field: SupportField.Key
        let message: String
    }

    let form: SupportForm
    let destination: SupportForm.Destination?
    let environment: SupportEnvironment
    private let actions: SupportActions
    private var beforeGuard = Phase.edit
    private var logRequest = UUID()
    private var choosingFile = false

    @Published private(set) var phase = Phase.edit
    @Published private var values: [SupportField.Key: String] = [:]
    @Published private(set) var problem: Problem?
    @Published private(set) var failure: String?
    @Published private(set) var log: SupportLog?
    @Published private(set) var logsRequested = false
    @Published private(set) var logsFailed = false

    init(form: SupportForm, destination: SupportForm.Destination?, environment: SupportEnvironment,
         actions: SupportActions) {
        self.form = form
        self.destination = destination
        self.environment = environment
        self.actions = actions
    }

    subscript(key: SupportField.Key) -> String {
        get { values[key] ?? "" }
        set {
            guard let field = form.fields.first(where: { $0.id == key }) else { return }
            let text = field.lines == 1 ? newValue.components(separatedBy: .newlines).joined(separator: " ") : newValue
            values[key] = String(text.prefix(field.limit))
            if problem?.field == key { problem = nil }
        }
    }

    var report: SupportReport {
        SupportReport(form: form, values: values, environment: environment, log: log)
    }

    var filledFields: [SupportField] { form.fields.filter { !trimmed($0.id).isEmpty } }

    func trimmed(_ key: SupportField.Key) -> String {
        self[key].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasDraft: Bool { !filledFields.isEmpty || logsRequested }

    // MARK: - Logs

    func setLogs(_ on: Bool) async {
        guard form.takesLogs, phase == .edit else { return }
        removeLogs()
        guard on else { return }
        let request = logRequest
        logsRequested = true
        let loaded = await actions.loadLog()
        // Switched off, closed or locked while the log was read.
        guard request == logRequest else { return }
        log = loaded
        logsRequested = loaded != nil
        logsFailed = loaded == nil
    }

    func removeLogs() {
        // A save panel opened for text with the log must not stay up without it.
        if log != nil, choosingFile { actions.cancelChoosingFile() }
        logRequest = UUID()
        log = nil
        logsRequested = false
        logsFailed = false
    }

    // MARK: - Phases

    func review() {
        guard phase == .edit else { return }
        problem = form.fields.lazy.compactMap(check).first
        // A log that is still loading would be missing from the text under review.
        guard problem == nil, !logsRequested || log != nil else { return }
        failure = nil
        phase = .review
    }

    private func check(_ field: SupportField) -> Problem? {
        let value = trimmed(field.id)
        if field.required && value.isEmpty {
            return Problem(field: field.id, message: "Complete the highlighted field before reviewing.")
        }
        if field.id == .email && !value.isEmpty
            && value.range(of: #"^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$"#, options: .regularExpression) == nil {
            return Problem(field: field.id, message: "Enter a valid email address or leave it blank.")
        }
        return nil
    }

    func edit() {
        guard phase == .review else { return }
        failure = nil
        phase = .edit
    }

    /// Whether the window may close now. A draft asks first, and closing that question keeps it.
    func requestClose() -> Bool {
        switch phase {
        case .done: return true
        case .discard:
            keepEditing()
            return false
        case .edit, .review:
            guard hasDraft else { return true }
            beforeGuard = phase
            phase = .discard
            return false
        }
    }

    func keepEditing() {
        guard phase == .discard else { return }
        phase = beforeGuard
    }

    func discard() {
        clear()
        phase = .edit
    }

    private func clear() {
        values = [:]
        problem = nil
        failure = nil
        removeLogs()
    }

    // MARK: - Hand over

    func openInMail() {
        guard phase == .review, case .mail(let address)? = destination else { return }
        finish(actions.openMail(address, report), as: .openedInMail,
               otherwise: "No mail app could open the draft. Copy the text or save it instead.")
    }

    func copy() {
        guard phase == .review else { return }
        finish(actions.copy(report.text), as: .copied, otherwise: Self.copyFailure)
    }

    /// The page opens without any of the text. The person pastes it there.
    func copyAndOpenPage() {
        guard phase == .review, case .page(let page)? = destination else { return }
        guard actions.copy(report.text) else { return finish(false, as: .copied, otherwise: Self.copyFailure) }
        finish(actions.openPage(page), as: .copied,
               otherwise: "The text is copied, but the website could not be opened.")
    }

    func save() async {
        guard phase == .review, !choosingFile else { return }
        failure = nil
        let reviewed = log
        choosingFile = true
        let url = await actions.chooseFile(form.fileName)
        choosingFile = false
        // The text is read only now. A log removed while the panel was open is never written.
        guard let url, phase == .review, log == reviewed else { return }
        finish(actions.write(report.text, url), as: .saved,
               otherwise: "The file could not be saved. Choose another folder.")
    }

    private static let copyFailure = "The text could not be copied. Save it instead."

    private func finish(_ succeeded: Bool, as outcome: Outcome, otherwise message: String) {
        guard succeeded else {
            failure = message
            return
        }
        clear()
        phase = .done(outcome)
    }
}
#endif
