// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The Help entries that lead to a web page.
public enum HelpPage: String, CaseIterable, Sendable {
    case guide, faq, rate, support, privacy, website

    public var menuTitle: String {
        switch self {
        case .guide: String(localized: "Getting Started")
        case .faq: String(localized: "Frequently Asked Questions")
        case .rate: String(localized: "Rate on the App Store…")
        case .support: String(localized: "Support")
        case .privacy: String(localized: "Privacy Policy")
        case .website: String(localized: "Website")
        }
    }

    public var title: String { menuTitle.replacingOccurrences(of: "…", with: "") }

    /// Shown while the page has no address.
    var detail: String {
        switch self {
        case .guide: String(localized: "This will open the Getting Started guide on the CopyFrost website.")
        case .faq: String(localized: "This will open the FAQ on the CopyFrost website.")
        case .rate: String(localized: "This will open the CopyFrost app page in the App Store once the listing is available.")
        case .support, .privacy: "" // Both always have an address.
        case .website: String(localized: "This will open the CopyFrost website when it is available.")
        }
    }

    var symbol: String {
        switch self {
        case .guide: "doc.text"
        case .faq: "questionmark"
        case .rate: "star"
        case .support, .privacy, .website: "link"
        }
    }

    public var url: URL? {
        switch self {
        case .guide: AboutLinks.guide
        case .faq: AboutLinks.faq
        case .rate: AboutLinks.appStore
        case .support: AboutLinks.support
        case .privacy: AboutLinks.privacyPolicy
        case .website: AboutLinks.website
        }
    }
}

/// The Help menu from top to bottom.
public enum HelpMenu {
    public enum Entry: Hashable, Sendable {
        case page(HelpPage), source, about, separator
        #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
        case form(SupportForm)
        #endif

        public var title: String {
            switch self {
            case .page(let page): page.menuTitle
            #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
            case .form(let form): form.menuTitle
            #endif
            case .source: String(localized: "Source Code")
            case .about: String(localized: "About CopyFrost")
            case .separator: ""
            }
        }
    }

    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
    public static func entries(forms: [SupportForm] = SupportForm.offered) -> [Entry] {
        entries(contact: forms.map(Entry.form))
    }
    #else
    public static func entries() -> [Entry] { entries(contact: []) }
    #endif

    private static func entries(contact: [Entry]) -> [Entry] {
        [.page(.guide), .page(.faq), .separator] + contact
            + [.page(.rate), .separator, .page(.support), .page(.privacy), .page(.website), .source, .about]
    }
}
