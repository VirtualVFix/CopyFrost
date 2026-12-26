// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
import Foundation

struct SupportField: Identifiable, Equatable, Sendable {
    enum Key: String, Sendable {
        case subject, message, steps, expected, actual, email, need, idea
    }

    let id: Key
    let title: String
    let placeholder: String
    let lines: Int
    let limit: Int
    let required: Bool

    init(_ id: Key, _ title: String, _ placeholder: String, lines: Int = 1, limit: Int? = nil, required: Bool = true) {
        self.id = id
        self.title = title
        self.placeholder = placeholder
        self.lines = lines
        self.limit = limit ?? (lines == 1 ? 140 : 3_000)
        self.required = required
    }
}

/// The contact forms. Each one exists only in builds with its flag, and without any the whole type is gone.
public enum SupportForm: String, CaseIterable, Identifiable, Sendable {
    #if COPYFROST_FEEDBACK
    case feedback
    #endif
    #if COPYFROST_BUG_REPORT
    case bug
    #endif
    #if COPYFROST_FEATURE_REQUEST
    case feature
    #endif

    public static let allCases: [SupportForm] = {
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
    }()

    enum Destination: Equatable, Sendable {
        case mail(String)
        case page(URL)
    }

    public var id: String { rawValue }
    public var menuTitle: String { content.title + "…" }
    public var title: String { content.title }
    var heading: String { content.heading }
    var note: String { content.note }
    var reviewHeading: String { content.reviewHeading }
    var footnote: String { content.footnote }
    var fields: [SupportField] { content.fields }
    var takesLogs: Bool { content.takesLogs }
    var fileName: String { "CopyFrost \(content.reportName).txt" }
    var reportName: String { content.reportName }
    var symbol: String { content.symbol }
    var tint: UInt32 { content.tint }

    func destination(email: String? = AboutLinks.supportEmail, page: URL? = AboutLinks.suggestionsPage) -> Destination? {
        content.usesMail ? email.map(Destination.mail) : page.map(Destination.page)
    }

    /// Debug offers every form in the build. Release waits until the form has somewhere to go.
    static func offered(email: String?, page: URL?, debug: Bool) -> [SupportForm] {
        allCases.filter { debug || $0.destination(email: email, page: page) != nil }
    }

    public static var offered: [SupportForm] {
        #if DEBUG
        let debug = true
        #else
        let debug = false
        #endif
        return offered(email: AboutLinks.supportEmail, page: AboutLinks.suggestionsPage, debug: debug)
    }

    private var content: Content {
        switch self {
        #if COPYFROST_FEEDBACK
        case .feedback: .feedback
        #endif
        #if COPYFROST_BUG_REPORT
        case .bug: .bug
        #endif
        #if COPYFROST_FEATURE_REQUEST
        case .feature: .feature
        #endif
        }
    }

    private struct Content: Sendable {
        let title: String
        let reportName: String
        let heading: String
        let note: String
        let reviewHeading: String
        let footnote: String
        let symbol: String
        let tint: UInt32
        let usesMail: Bool
        let takesLogs: Bool
        let fields: [SupportField]

        static let nothingAttached = "No clipboard contents, files or logs are attached."

        #if COPYFROST_FEEDBACK
        static let feedback = Self(
            title: "Send Feedback", reportName: "feedback", heading: "Private email",
            note: "Share what works well or what could be better. Your message is intended for the CopyFrost team.",
            reviewHeading: "Review your message", footnote: nothingAttached,
            symbol: "pencil", tint: 0x3978CE, usesMail: true, takesLogs: false,
            fields: [
                .init(.subject, "Subject", "What is your feedback about?"),
                .init(.message, "Feedback", "Describe your experience with CopyFrost.", lines: 6)
            ])
        #endif

        #if COPYFROST_BUG_REPORT
        static let bug = Self(
            title: "Report a Bug", reportName: "bug report", heading: "Private email",
            note: "Describe the problem so the support team can reproduce it.",
            reviewHeading: "Review your report",
            footnote: "Logs exclude clipboard contents, file paths and account details.",
            symbol: "exclamationmark.triangle", tint: 0xCD7936, usesMail: true, takesLogs: true,
            fields: [
                .init(.subject, "Summary", "What went wrong?"),
                .init(.steps, "Steps to reproduce", "List the actions that led to the problem.", lines: 3),
                .init(.expected, "Expected result", "What did you expect to happen?", lines: 2),
                .init(.actual, "Actual result", "What happened instead?", lines: 2),
                .init(.email, "Reply email (optional)", "name@example.com", limit: 254, required: false)
            ])
        #endif

        #if COPYFROST_FEATURE_REQUEST
        static let feature = Self(
            title: "Suggest a Feature", reportName: "suggestion", heading: "Website suggestions",
            note: "Tell us what you want to do and how the change would help.",
            reviewHeading: "Review your message", footnote: nothingAttached,
            symbol: "sparkle", tint: 0x8360C9, usesMail: false, takesLogs: false,
            fields: [
                .init(.subject, "Feature name", "Give your idea a short title"),
                .init(.need, "What problem would this solve?", "Describe what you are trying to do.", lines: 3),
                .init(.idea, "How should it work?", "Describe the change you would like to see.", lines: 4)
            ])
        #endif
    }
}
#endif
