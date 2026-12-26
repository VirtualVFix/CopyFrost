// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI

struct SettingsSearch {
    struct Item: Identifiable, Equatable, Sendable {
        let id: String
        let section: SettingsSection
        fileprivate(set) var title: String
        fileprivate(set) var group: String
        let part: SettingsPart?
        fileprivate let titles: [String]
        fileprivate let fields: [String]
        fileprivate let words: [String]
        fileprivate let titleWords: [String]
        fileprivate let synonyms: [String]
        fileprivate let wordsWithSynonyms: [String]
        fileprivate let shortcuts: [LocalCommand]
        fileprivate let libraryNames: [String]

        init(_ section: SettingsSection, _ key: String, _ title: String, _ group: String,
             _ aliases: String = "", formerGroup: String? = nil, alternateTitle: String? = nil,
             synonyms: [String] = [], shortcuts: [LocalCommand] = [], libraryNames: [String] = []) {
            self.section = section
            id = section.rawValue + "." + key
            self.title = title
            self.group = group
            self.shortcuts = shortcuts
            self.libraryNames = libraryNames
            part = SettingsPart.part(forSearchID: id)
            // Alternate titles retain title priority and whole-field wildcard matching.
            titles = [title, alternateTitle].compactMap { $0 }
            fields = [section.title, group, formerGroup].compactMap { $0 } + aliases.split(separator: " ").map(String.init)
            titleWords = titles.flatMap(SettingsSearch.tokens)
            words = titleWords + fields.flatMap(SettingsSearch.tokens)
            self.synonyms = synonyms
            wordsWithSynonyms = synonyms.isEmpty ? [] :
                words + synonyms.flatMap(SettingsSearch.tokens) + SettingsSearch.tokens(part?.title ?? "")
        }

        var path: String { section.title + " · " + group }
        var accessibilityLabel: String { title + ", " + path }

        var showsTransformOptions: Bool {
            section == .transforms && part?.slug != "pinned"
        }

        func targets(_ heading: String) -> Bool {
            group == heading
        }
    }

    // Keep this list independent of live settings, filenames, recipes and activity.
    static let catalog: [Item] = {
        let builtIns = PaperNestCatalog.make(available: BuiltinTransform.allCases.map(Transform.builtin))
        var items: [Item] = [
            .init(.general, "login", "Launch CopyFrost at login", "General", "startup start automatically"),
            .init(.general, "app", "App settings", "General", "preferences application"),
            .init(.general, "setup", "Set Up CopyFrost", "Get started", "setup wizard onboarding guide first run",
                  formerGroup: "Setup & updates", synonyms: ["Choose activity"]),
            .init(.activities, "sets", "Activity sets", "Activity sets", "presets profiles filters transforms lists",
                  synonyms: ["usage", "filters and transforms"],
                  libraryNames: ([builtIns.basic] + builtIns.activities).map(\.choice.name)),
            .init(.filters, "multiple", "Allow multiple matches", "History filters", "best matching categories",
                  synonyms: ["only one", "most relevant", "single"]),
            .init(.filters, "custom", "Custom filters", "History filters", "conditions rules wildcard",
                  synonyms: filterTerms, libraryNames: builtIns.filters.map(\.name)),
            .init(.general, "save", "Save to File", "Save to File", "default folder destination directory downloads export format",
                  synonyms: ["Default folder", "Default for text", "proxy"]),
            .init(.general, "animations", "Animate the menu icon on copy", "General", "animations preview menu bar categories"),
            .init(.general, "symbol", "Menu bar icon set", "Menu bar icon set", "fox paws clipboard icon preset",
                  alternateTitle: "Menu bar symbol", synonyms: ["preview", "animations"]),
            .init(.general, "promote", "Move pasted items below pins", "After pasting", "promote renew lifetime"),
            .init(.general, "recent", "Recent items", "Menu bar", "previews pins limit"),
            .init(.general, "whatsNew", "What’s New", "Get started", "whats changelog release update slides feature tour",
                  alternateTitle: "What's New"),
            .init(.general, "updates", "Show What’s New after updates", "Get started", "updates notifications release notes",
                  alternateTitle: "Show update notes after an upgrade",
                  synonyms: ["Updates and notifications", "Show What's New after updates"]),
            .init(.general, "muted", "Muted advisories", "Updates and notifications", "show again unmute warnings"),
            .init(.general, "reset", "Reset All Settings…", "Reset", "restore all preferences defaults"),

            .init(.view, "actions", "Paste or copy on click in History and Menu", "On row click", "paste button select row",
                  formerGroup: "Row actions", alternateTitle: "Paste on click in History and Menu",
                  synonyms: ["Quick strip"]),
            .init(.view, "buttons", "Row buttons", "Row buttons", "history menu transform edit secrets reveal paste pin delete locate original more masked"),
            .init(.view, "font", "Font and size", "Font and size", "text family typeface larger smaller type point pt content rounded serif monospaced system"),
            .init(.view, "appearance", "App appearance", "App appearance", "system light dark mode theme"),
            .init(.view, "icon", "Icon appearance", "Ice Fold", "ice fold icon dark light match", formerGroup: "App appearance",
                  synonyms: ["theme", "Compare Light and Dark"]),
            .init(.view, "wrap", "Wrap filters", "History filters", "wrapping chips rows filter bar", formerGroup: "History appearance",
                  synonyms: ["multiple lines", "categories"]),
            .init(.view, "density", "Row density and type indicator", "History appearance", "compact comfortable rich icon chip color bar"),
            .init(.view, "thumbnails", "Image thumbnails", "History appearance", "video pdf previews"),
            .init(.view, "markdown", "Markdown", "History appearance", "formatted preview original text"),
            .init(.view, "inline", "Inline actions", "On row click", "pin buttons", formerGroup: "History appearance"),
            .init(.view, "preview", "Preview pane", "Full History", "side panel", formerGroup: "Open History in",
                  synonyms: ["History appearance", "Side preview"]),
            .init(.view, "peek", "Space peek", "Full History", "expand row", formerGroup: "Open History in",
                  synonyms: ["History appearance"]),
            .init(.view, "strip", "Open as quick strip", "Quick strip", formerGroup: "Open History in",
                  synonyms: ["History appearance"]),
            .init(.view, "stripPaste", "Paste on click", "Quick strip", "card", alternateTitle: "Copy on click"),
            .init(.view, "stripPeek", "Automatic Peek", "Quick strip", "preview card arrow keys"),
            .init(.view, "rows", "Row limit and item icons", "Quick strip", "rows scroll", synonyms: ["show"]),
            .init(.view, "restore", "Restore size", "Window layout", "resize history preview",
                  synonyms: ["History and preview"]),
            .init(.view, "open", "Open history", "Preview", "try appearance", synonyms: ["the current"]),
            .init(.view, "layout", "Open History in", "Open History in", synonyms: ["Show icons"]),

            .init(.capture, "history", "History size", "History size", "limit maximum unpinned records items storage database full"),
            .init(.capture, "proxy", "Proxy copy", "Proxy copy", "large files size limit threshold media references video audio images",
                  synonyms: ["Use proxies for all media", "Media of any size"]),
            .init(.capture, "cleanup", "Proxy cleanup", "Proxy cleanup", "remove references bin trash deletion",
                  synonyms: ["when moved to", "after deletion"]),
            .init(.capture, "limits", "Maximum image and text size", "Capture limits", "mb oversized",
                  synonyms: ["Text size limit", "Maximum text file size"]),
            .init(.capture, "files", "Capture file references", "Capture limits"),
            .init(.capture, "mediaGate", "Capture media", "Menu bar", "audio screenshots movies switch", formerGroup: "Images and video",
                  synonyms: ["screen recording"]),
            .init(.capture, "media", "Save copied images", "Images", "capture clipboard screenshots photos"),
            .init(.capture, "folders", "Watch folders for images", "Images", "auto-capture watch watched directories screenshots monitor"),
            .init(.capture, "ocr", "Search text in new images", "Images", "ocr recognition recognize"),
            .init(.capture, "videos", "Save copied videos", "Videos", "capture clipboard movies recordings"),
            .init(.capture, "videoFolders", "Watch folders for videos", "Videos", "auto-capture watch watched directories movies recordings monitor"),
            .init(.capture, "audio", "Save copied audio", "Audio", "capture music sound"),
            .init(.capture, "ignored", "Ignored apps", "Never capture from these apps", "exclude deny list add app"),

            .init(.cleanup, "clean", "Clean Up History", "Filter records",
                  "storage review delete records wildcard time period age from through date range include pinned items",
                  formerGroup: "History storage", alternateTitle: "History cleanup",
                  synonyms: ["History size", "database", "full", "time", "by app"]),
            .init(.cleanup, "types", "Record types", "Record types", "text links images code secrets"),
            .init(.cleanup, "text", "Search records", "Search records", "app name text file wildcard"),
            .init(.cleanup, "clear", "Remove unpinned records", "Unpinned records", "clear all unpinned history delete"),

            .init(.security, "recording", "Screen recording", "Screen recording", "exclude masking detection mask records"),
            .init(.security, "authentication", "Require authentication", "Lock and authentication", "touch id history protected items",
                  synonyms: ["to open for"]),
            .init(.security, "lock", "Auto-lock after", "Lock and authentication", "idle timer screen locks",
                  synonyms: ["CopyFrost when the"]),
            .init(.security, "reveal", "Reveal secrets", "Reveal secrets", "authenticate every reveal once until locked"),
            .init(.security, "mask", "Mask style", "Protected items", "secrets hide all show tail head ends"),
            .init(.security, "protect", "Protected exports", "File export", "save file reveal confirm"),
            .init(.security, "expiration", "Expiration by type", "Expiration by type", "ttl expiry expire lifetime retention never months secrets credentials categories text links images code data personal files colors videos music"),

            .init(.transforms, "pinned", "Pinned transforms", "Transforms", "favorites shortcuts activity presets",
                  synonyms: ["Restore my choices", "order", "pin"],
                  libraryNames: builtIns.transforms.map(\.name)),
            .init(.transforms, "selection", "Custom transforms", "Transforms", "restore my choices order pin"),
            .init(.transforms, "custom", "My transforms", "My transforms", customTerms),
            .init(.transforms, "terminal", "Terminal copies", "Terminal copies", "restore layout on copy line width simulate review replace"),
            .init(.transforms, "color", "Color format", "Color format", "default output hex rgb cmyk",
                  synonyms: ["save custom"]),
            .init(.transforms, "examples", "Built-in examples", "Built-in examples", "sample json indentation collapse whitespace"),
            .init(.transforms, "rules", "Rules by source app", "Rules by source app", "bundle identifier"),
            .init(.transforms, "menu", "In the Transform menu", "In the Transform menu", "enable disable builtins base64 json trim url restore defaults"),

            .init(.keyboard, "global", "Global shortcuts", "Global shortcuts", "hotkeys open history lock now"),
            .init(.keyboard, "numbered", "Numbered paste", "Numbered paste", "paste items 1–9 as text shortcuts rebind modifiers digits",
                  synonyms: [String(localized: "Numbered copy")], shortcuts: [.numbered, .numberedPlain]),
            .init(.keyboard, "save", "Save to File…", "File", "shortcuts binding ⇧⌘S", synonyms: ["editor changes"]),
            .init(.keyboard, "panel", "Panel shortcuts", "In the panel", "paste plain repeat transform search history pin actions reveal peek delete restore defaults",
                  synonyms: ["Repeat last transform", "Pin or unpin", "Row actions", "Reveal item", "Peek in list view",
                             "Delete selected item", "Undo an edit", "Move a focused item", "Close the current layer"],
                  shortcuts: [.paste, .plain])
        ]
        #if COPYFROST_AUTO_PASTE
        items.append(.init(.general, "delivery", "Paste into active app or copy to the clipboard", "When I pick an item",
                           "delivery manual active app previous application"))
        items.append(.init(.permissions, "accessibility", "Accessibility", "Managed by macOS", "access request review"))
        #else
        items.removeAll { $0.id == "general.promote" }
        #endif
        items += [
            .init(.permissions, "clipboard", "Clipboard access", "Managed by macOS", "pasteboard privacy"),
            .init(.permissions, "recording", "Screen Recording access", "Managed by macOS", "request review")
        ]
        #if COPYFROST_AUTO_PASTE
        items.append(.init(.permissions, "paste", "Paste into active app", "Managed by CopyFrost", "auto-paste automatic delivery copy"))
        #endif
        items += [
            .init(.permissions, "folders", "Save to File folder access", "Save to File", "destination choose folder grant"),
            .init(.permissions, "managed", "Managed by CopyFrost", "Managed by CopyFrost", "capture images watch folders ignored apps launch login authenticate protected items",
                  synonyms: ["Watched folders", "for"]),
            .init(.permissions, "protections", "App protections", "App protections", "sandbox encryption history encrypted",
                  synonyms: ["on this Mac"])
        ]
        #if COPYFROST_NEW_FILTER
        items.append(.init(.filters, "new", "New filter" + debugMark, "History filters",
                           "conditions rules wildcard custom filters", synonyms: filterTerms))
        #endif
        #if COPYFROST_NEW_TRANSFORM
        items.append(.init(.transforms, "new", "New transform" + debugMark, "My transforms", "recipe steps test"))
        #endif
        #if DEBUG && COPYFROST_TELEMETRY
        items.append(.init(.telemetry, "usage", "Usage on this Mac", "Usage on this Mac", "debug totals collect review report",
                           synonyms: ["Collect usage statistics", "Help improve CopyFrost"]))
        #endif
        #if COPYFROST_LOGS
        items.append(.init(.logs, "filters", "Search and filter logs", "Logs", "activity events notices source level timeline"))
        items.append(.init(.logs, "export", "Export logs", "Logs", "activity json"))
        items.append(.init(.logs, "clear", "Clear the activity log", "Logs", "activity delete"))
        #endif
        return items
    }()

    #if DEBUG
    private static let debugMark = " · Debug"
    #else
    private static let debugMark = ""
    #endif

    private static var filterTerms: [String] {
        var terms = ["Custom filters", "Restore my choices", "order", "pin", "test"]
        #if DEBUG && COPYFROST_CODE_TOOLS
        terms.append("code")
        #endif
        return terms
    }

    private static var customTerms: String {
        #if DEBUG && COPYFROST_CODE_TOOLS
        "recipe steps rules code edit test debug"
        #else
        "recipe steps rules edit test"
        #endif
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US"))
    }

    private static func tokens(_ text: String) -> [String] {
        folded(text).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    static func matches(_ text: String, excluding unavailable: Set<String> = [], autoPasteEnabled: Bool = true,
                        names: [SettingsSection: [String]] = [:]) -> [Item] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let pattern = HistoryTextMatch.isPattern(query)
        let matcher = pattern ? HistoryTextMatch(query) : nil
        guard !pattern || matcher != nil else { return [] }
        let normalized = folded(query)
        // Only ordinary words can match across fields. Preserve punctuation and anchors.
        let useWords = !pattern && normalized.allSatisfy { $0.isLetter || $0.isNumber || $0.isWhitespace }
        let terms = useWords ? tokens(query) : []
        func matchesAll(_ words: [String]) -> Bool {
            terms.allSatisfy { term in words.contains { $0.contains(term) } }
        }
        func matchesField(_ field: String) -> Bool {
            if let matcher { return matcher.matches(field) }
            return folded(field).contains(normalized)
        }
        var direct: [Item] = [], exactPane: [Item] = [], related: [Item] = [], paneMatches: [Item] = []
        var synonymMatches: [Item] = []
        let paste = DeliveryWording(autoPasteEnabled: true)
        let copy = DeliveryWording(autoPasteEnabled: false)
        for var item in catalog where !unavailable.contains(item.id) {
            if item.id == "keyboard.numbered" && !autoPasteEnabled {
                item.group = String(localized: "Numbered copy")
                item.title = item.group
            }
            if item.id == "view.stripPaste" && !autoPasteEnabled { item.title = String(localized: "Copy on click") }
            // Names the user typed lead to their list. They never appear in a result.
            let ownNames = item.id == "filters.custom" || item.id == "transforms.custom" ? names[item.section] ?? [] : []
            let shortcut = item.shortcuts.first {
                matchesField(paste.shortcutTitle($0)) || matchesField(copy.shortcutTitle($0))
            }
            if useWords ? matchesAll(item.titleWords) : item.titles.contains(where: matchesField) {
                direct.append(item)
            } else if let title = item.part?.title, folded(title) == normalized {
                exactPane.append(item)
            } else if let shortcut, !pattern, !useWords || terms.count > 1 {
                // “Paste as text” names a panel command even though all three words also occur in numbered shortcuts.
                item.title = (autoPasteEnabled ? paste : copy).shortcutTitle(shortcut)
                direct.append(item)
            } else if useWords ? matchesAll(item.words) : item.fields.contains(where: matchesField) {
                related.append(item)
            } else if let title = item.part?.title,
                      useWords ? matchesAll(item.words + tokens(title)) : matchesField(title) {
                paneMatches.append(item)
            } else if !item.synonyms.isEmpty,
                      useWords ? matchesAll(item.wordsWithSynonyms) : item.synonyms.contains(where: matchesField) {
                synonymMatches.append(item)
            } else if (item.libraryNames + ownNames).contains(where: matchesField) {
                if item.section == .filters { item.title = item.group }
                synonymMatches.append(item)
            } else if let shortcut {
                if pattern { item.title = (autoPasteEnabled ? paste : copy).shortcutTitle(shortcut) }
                synonymMatches.append(item)
            }
        }
        func rank(_ item: Item) -> Int {
            let titles = ([item.title] + item.titles).map(folded)
            if titles.contains(normalized) { return 0 }
            return titles.contains { $0.hasPrefix(normalized) } ? 1 : 2
        }
        let ranked = (0...2).flatMap { place in direct.filter { rank($0) == place } }
        // New search phrases must not displace existing keyboard selections.
        return ranked + exactPane + related + paneMatches + synonymMatches
    }

    // Keep CF43 sidebar keywords separate so they cannot affect setting rank.
    private static let sectionKeywords: [SettingsSection: String] = [
        .general: "setup guide assistant onboarding first launch news release file icon appearance save export folder destination downloads",
        .view: "history preview layout peek strip side paste theme appearance dark light system thumbnail markdown row action density type indicator inline font size window icons button",
        .activities: "basic workflow presets media documents ai writing design code",
        .filters: "rules library test custom pin categories",
        .transforms: "code steps library custom pin rules",
        .capture: "capture clipboard proxies file references",
        .cleanup: "delete records storage database pins filters wildcard",
        .security: "privacy retention expiry secrets recording mask",
        .keyboard: "shortcut save file",
        .permissions: "accessibility folders file"
    ]

    private static func keywords(_ section: SettingsSection) -> String {
        #if COPYFROST_LOGS
        if section == .logs { return "events" }
        #endif
        return sectionKeywords[section] ?? ""
    }

    private static func sidebarSections(_ text: String, results: [Item],
                                        excluding unavailable: Set<String>) -> [SettingsSection] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return SettingsSection.allCases }
        let pattern = HistoryTextMatch.isPattern(query)
        let matcher = pattern ? HistoryTextMatch(query) : nil
        guard !pattern || matcher != nil else { return [] }
        let normalized = folded(query)
        let represented = Set(results.map(\.section))
        let available = Set(catalog.lazy.filter { !unavailable.contains($0.id) }.map(\.section))
        return SettingsSection.allCases.filter { section in
            if represented.contains(section) { return true }
            guard available.contains(section) else { return false }
            let keywords = Self.keywords(section)
            if let matcher {
                return matcher.matches(section.title)
                    || keywords.split(separator: " ").contains { matcher.matches(String($0)) }
            }
            return folded(section.title + " " + keywords).contains(normalized)
        }
    }

    private(set) var query = ""
    private(set) var results: [Item] = []
    private(set) var sections = SettingsSection.allCases
    private var index = 0
    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var selected: Item? { results.indices.contains(index) ? results[index] : nil }
    var selectedSection: SettingsSection? {
        guard isSearching, results.isEmpty, sections.indices.contains(index) else { return nil }
        return sections[index]
    }

    mutating func update(_ text: String, excluding unavailable: Set<String> = [], autoPasteEnabled: Bool = true,
                         names: [SettingsSection: [String]] = [:]) {
        let previous = text == query ? selected?.id : nil
        let previousSection = text == query ? selectedSection : nil
        query = text
        results = Self.matches(text, excluding: unavailable, autoPasteEnabled: autoPasteEnabled, names: names)
        sections = Self.sidebarSections(text, results: results, excluding: unavailable)
        if results.isEmpty {
            index = previousSection.flatMap { sections.firstIndex(of: $0) } ?? 0
        } else {
            index = previous.flatMap { id in results.firstIndex { $0.id == id } } ?? 0
        }
    }

    /// The sidebar can have focus while the detail pane still shows the previous section.
    /// Filtered movement must not commit a new destination or jump to a hidden neighbor.
    mutating func moveInSidebar(from section: SettingsSection, offset: Int) -> SettingsSection? {
        guard isSearching, offset == -1 || offset == 1,
              let current = sections.firstIndex(of: section),
              sections.indices.contains(current + offset) else { return nil }
        let next = current + offset
        if results.isEmpty { index = next }
        return sections[next]
    }

    mutating func move(_ offset: Int) {
        let count = results.isEmpty && isSearching ? sections.count : results.count
        guard count > 0 else { return }
        index = ((index + offset) % count + count) % count
    }
}

@MainActor
extension SettingsView {
    /// The app's Find command can target the active Settings window without a global key monitor.
    @discardableResult
    public static func focusSearch(in window: NSWindow) -> Bool {
        guard window.isKeyWindow, window.attachedSheet == nil,
              let root = window.contentView, let field = SettingsQueryField.find(in: root) else { return false }
        field.selectText(nil)
        return field.currentEditor() != nil
    }

    /// A deep link may target the already selected section, leaving AppStorage unchanged.
    public static func dismissSearch(in window: NSWindow) {
        guard let root = window.contentView, let field = SettingsQueryField.find(in: root),
              !field.stringValue.isEmpty || field.currentEditor() != nil else { return }
        field.actions?.cancel()
    }
}

struct SettingsSearchBar: View {
    let query: String
    let update: (String) -> Void
    let move: (Int) -> Void
    let submit: () -> Void
    let cancel: () -> Void
    var windowClosed: () -> Void = {}
    var focusSection: () -> Bool = { false }
    @FocusState private var clearFocused: Bool

    private func focus() {
        if let window = NSApp.keyWindow { SettingsView.focusSearch(in: window) }
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: focus) { Image(systemName: "magnifyingglass") }
                .buttonStyle(.plain)
                .focusable(false)
                .keyboardShortcut("f", modifiers: .command)
                .accessibilityLabel("Find in Settings")
            SettingsQueryField(query: query, update: update, move: move, submit: submit, cancel: cancel,
                               windowClosed: windowClosed, focusSection: focusSection)
                .frame(minWidth: 0, maxWidth: .infinity)
            if !query.isEmpty {
                Button {
                    update("")
                    focus()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(clearFocused ? Color.accentColor : Color.secondary)
                        .frame(width: 16, height: 20).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($clearFocused)
                .focusEffectDisabled()
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("settings.search.clear")
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(.secondary)
        .modifier(SettingsSearchChrome())
    }
}

private struct SettingsQueryField: NSViewRepresentable {
    let query: String
    let update: (String) -> Void
    let move: (Int) -> Void
    let submit: () -> Void
    let cancel: () -> Void
    let windowClosed: () -> Void
    let focusSection: () -> Bool

    final class Field: NSTextField, NSTextFieldDelegate {
        var actions: SettingsQueryField?

        override var acceptsFirstResponder: Bool { window?.isKeyWindow == true }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            if event.modifierFlags.intersection([.command, .option, .shift, .control]) == .command,
               event.charactersIgnoringModifiers?.lowercased() == "f", let window {
                return SettingsView.focusSearch(in: window)
            }
            return super.performKeyEquivalent(with: event)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
            if let window {
                NotificationCenter.default.addObserver(self, selector: #selector(windowClosing(_:)),
                                                       name: NSWindow.willCloseNotification, object: window)
            }
        }

        @objc private func windowClosing(_ notification: Notification) {
            if !stringValue.isEmpty || currentEditor() != nil { actions?.cancel() }
            actions?.windowClosed()
        }

        func controlTextDidChange(_ notification: Notification) {
            actions?.update(stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText(), let actions else { return false }
            switch selector {
            case #selector(NSResponder.moveUp(_:)): actions.move(-1)
            case #selector(NSResponder.moveDown(_:)): actions.move(1)
            case #selector(NSResponder.insertNewline(_:)): actions.submit()
            case #selector(NSResponder.insertTab(_:)): return actions.focusSection()
            case #selector(NSResponder.cancelOperation(_:)): actions.cancel()
            default: return false
            }
            return true
        }
    }

    static func find(in view: NSView) -> Field? {
        if let field = view as? Field { return field }
        for child in view.subviews {
            if let field = find(in: child) { return field }
        }
        return nil
    }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.delegate = field
        field.isBordered = false
        field.drawsBackground = false
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12.5)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityLabel("Search settings")
        field.setAccessibilityIdentifier("settings.search")
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        field.actions = self
        field.placeholderAttributedString = NSAttributedString(
            string: String(localized: "Search settings"),
            attributes: [.foregroundColor: NSColor(MutedInk().resolve(in: context.environment)),
                         .font: NSFont.systemFont(ofSize: 12.5)])
        if field.stringValue != query {
            field.stringValue = query
            if query.isEmpty { field.currentEditor()?.string = "" }
        }
    }
}

struct SettingsSearchResults: View {
    static let emptyText = String(localized: "No sections match.")

    let search: SettingsSearch
    let choose: (SettingsSearch.Item) -> Void
    @Environment(\.paperNestPalette) private var palette
    @FocusState private var focused: String?
    @State private var hovered: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if search.results.isEmpty && search.sections.isEmpty {
                Text(verbatim: Self.emptyText)
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .padding(7)
                    .accessibilityIdentifier("settings.search.empty")
            } else {
                ForEach(search.results) { item in
                    result(item, selected: search.selected?.id == item.id)
                        .id(item.id)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Matching settings")
    }

    private func result(_ item: SettingsSearch.Item, selected: Bool) -> some View {
        let highlighted = selected || hovered == item.id || focused == item.id
        return Button { choose(item) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.system(size: 11.5, weight: .semibold))
                    .underline(focused == item.id)
                Text(item.path).font(.system(size: 10)).foregroundStyle(palette.dim)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(highlighted ? palette.link : Color.primary)
            .background(highlighted ? palette.selection : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focused, equals: item.id)
        .focusEffectDisabled()
        .onHover { hovered = $0 ? item.id : nil }
        .accessibilityLabel(item.accessibilityLabel)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settings.result." + item.id)
    }
}
#endif
