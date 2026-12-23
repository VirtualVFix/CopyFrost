// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyNestCore
import SwiftUI

struct SettingsSearch {
    struct Item: Identifiable, Equatable, Sendable {
        let id: String
        let section: SettingsSection
        let title: String
        let group: String
        fileprivate let fields: [String]
        fileprivate let words: [String]
        fileprivate let titleWords: [String]

        init(_ section: SettingsSection, _ key: String, _ title: String, _ group: String, _ aliases: String = "") {
            self.section = section
            id = section.rawValue + "." + key
            self.title = title
            self.group = group
            fields = [section.title, group] + aliases.split(separator: " ").map(String.init)
            titleWords = SettingsSearch.tokens(title)
            words = titleWords + SettingsSearch.tokens(section.title + " " + group + " " + aliases)
        }

        var showsTransformOptions: Bool {
            section == .transforms && id != "transforms.pinned"
        }

        func targets(_ heading: String) -> Bool {
            group == heading
        }
    }

    // Keep this list independent of live settings, filenames, recipes and activity.
    static let catalog: [Item] = {
        var items: [Item] = [
            .init(.general, "login", "Launch CopyFrost at login", "General", "startup start automatically"),
            .init(.general, "app", "App settings", "General", "preferences application"),
            .init(.general, "setup", "Set Up CopyFrost", "Setup & updates", "setup wizard onboarding guide first run"),
            .init(.activities, "sets", "Activity sets", "Activity sets", "presets profiles filters transforms lists"),
            .init(.filters, "multiple", "Allow multiple matches", "History filters", "best matching categories"),
            .init(.filters, "new", "New filter", "History filters", "conditions rules wildcard custom filters"),
            .init(.general, "save", "Save to File", "Save to File", "default folder destination directory downloads export format"),
            .init(.general, "animations", "Animate the menu icon on copy", "General", "animations preview menu bar categories"),
            .init(.general, "symbol", "Menu bar symbol", "Menu bar symbol", "fox paws clipboard icon preset"),
            .init(.general, "promote", "Move pasted items below pins", "After pasting", "promote renew lifetime"),
            .init(.general, "recent", "Recent items", "Menu bar", "previews pins limit"),
            .init(.general, "updates", "Show update notes after an upgrade", "Updates and notifications", "release notes"),
            .init(.general, "muted", "Muted advisories", "Updates and notifications", "show again unmute warnings"),
            .init(.general, "reset", "Reset All Settings…", "Reset", "restore all preferences defaults"),

            .init(.view, "actions", "Paste on click in History and Menu", "Row actions", "paste button select row"),
            .init(.view, "buttons", "Row buttons", "Row buttons", "history menu transform edit secrets reveal paste pin delete locate original more masked"),
            .init(.view, "font", "Font and size", "Font and size", "text family typeface larger smaller type point pt content rounded serif monospaced system"),
            .init(.view, "appearance", "App appearance", "App appearance", "system light dark mode theme"),
            .init(.view, "icon", "Icon appearance", "App appearance", "ice fold icon dark light match"),
            .init(.view, "wrap", "Wrap filters", "History appearance", "wrapping chips rows filter bar"),
            .init(.view, "density", "Row density and type indicator", "History appearance", "compact comfortable rich icon chip color bar"),
            .init(.view, "thumbnails", "Image thumbnails", "History appearance", "video pdf previews"),
            .init(.view, "markdown", "Markdown", "History appearance", "formatted preview original text"),
            .init(.view, "inline", "Inline actions", "History appearance", "pin buttons"),
            .init(.view, "preview", "Preview pane", "Open History in", "side panel"),
            .init(.view, "peek", "Space peek", "Open History in", "expand row"),
            .init(.view, "strip", "Open as quick strip", "Open History in"),
            .init(.view, "rows", "Row limit and item icons", "Quick strip", "rows scroll"),
            .init(.view, "restore", "Restore size", "Window layout", "resize history preview"),
            .init(.view, "open", "Open history", "Preview", "try appearance"),

            .init(.capture, "history", "History size", "History size", "limit maximum unpinned records items storage database full"),
            .init(.capture, "storage", "History cleanup", "History storage", "storage clean up review delete records wildcard"),
            .init(.capture, "proxy", "Proxy copy", "Proxy copy", "large files size limit threshold media references video audio images"),
            .init(.capture, "cleanup", "Proxy cleanup", "Proxy cleanup", "remove references bin trash deletion"),
            .init(.capture, "limits", "Maximum image and text size", "Capture limits", "mb oversized"),
            .init(.capture, "files", "Capture file references", "Capture limits"),
            .init(.capture, "mediaGate", "Capture media", "Images and video", "audio screenshots movies switch"),
            .init(.capture, "media", "Save copied images and videos", "Images and video", "capture clipboard movies screenshots photos"),
            .init(.capture, "folders", "Save new images and videos from folders", "Images and video", "auto-capture watch watched directories screenshots monitor"),
            .init(.capture, "ocr", "Search text in new images", "Images and video", "ocr recognition recognize"),
            .init(.capture, "audio", "Save copied audio", "Audio", "capture music sound"),
            .init(.capture, "ignored", "Ignored apps", "Never capture from these apps", "exclude deny list add app"),

            .init(.security, "recording", "Screen recording", "Screen recording", "exclude masking detection mask records"),
            .init(.security, "authentication", "Require authentication", "Lock and authentication", "touch id history protected items"),
            .init(.security, "lock", "Auto-lock after", "Lock and authentication", "idle timer screen locks"),
            .init(.security, "reveal", "Reveal secrets", "Reveal secrets", "authenticate every reveal once until locked"),
            .init(.security, "mask", "Mask style", "Protected items", "secrets hide all show tail head ends"),
            .init(.security, "clear", "Clear unpinned history…", "History", "remove records delete"),
            .init(.security, "expiration", "Expiration by type", "Expiration by type", "ttl expiry expire lifetime retention never months secrets credentials categories text links images code data personal files colors videos music"),

            .init(.transforms, "pinned", "Pinned transforms", "Transforms", "favorites shortcuts activity presets"),
            .init(.transforms, "custom", "My transforms", "My transforms", customTerms),
            .init(.transforms, "terminal", "Terminal copies", "Terminal copies", "restore layout on copy line width simulate review replace"),
            .init(.transforms, "color", "Color format", "Color format", "default output hex rgb cmyk"),
            .init(.transforms, "examples", "Built-in examples", "Built-in examples", "sample json indentation collapse whitespace"),
            .init(.transforms, "rules", "Rules by source app", "Rules by source app", "bundle identifier"),
            .init(.transforms, "menu", "In the Transform menu", "In the Transform menu", "enable disable builtins base64 json trim url restore defaults"),

            .init(.keyboard, "global", "Global shortcuts", "Global shortcuts", "hotkeys open history lock now"),
            .init(.keyboard, "numbered", "Numbered paste", "Numbered paste", "paste items 1–9 as text shortcuts rebind modifiers digits"),
            .init(.keyboard, "panel", "Panel shortcuts", "In the panel", "paste plain repeat transform search history pin actions reveal peek delete restore defaults"),

            .init(.general, "delivery", "Paste on click or copy to the clipboard", "When I pick an item", "delivery manual active app previous application"),
            .init(.permissions, "accessibility", "Accessibility", "Managed by macOS", "access request review"),
            .init(.permissions, "clipboard", "Clipboard access", "Managed by macOS", "pasteboard privacy"),
            .init(.permissions, "recording", "Screen Recording access", "Managed by macOS", "request review"),
            .init(.permissions, "paste", "Paste on click", "Managed by CopyFrost", "auto-paste automatic delivery"),
            .init(.permissions, "managed", "Managed by CopyFrost", "Managed by CopyFrost", "capture images watch folders ignored apps launch login authenticate protected items"),
            .init(.permissions, "protections", "App protections", "App protections", "sandbox encryption history encrypted")
        ]
        #if DEBUG
        items.append(.init(.telemetry, "usage", "Usage on this Mac", "Usage on this Mac", "debug totals collect review report"))
        #endif
        items.append(.init(.logs, "filters", "Search and filter logs", "Logs", "activity events notices source level timeline"))
        items.append(.init(.logs, "export", "Export logs", "Logs", "activity json"))
        items.append(.init(.logs, "clear", "Clear all log entries", "Logs", "activity delete"))
        return items
    }()

    private static var customTerms: String {
        #if DEBUG
        "new recipe steps rules code edit test debug"
        #else
        "new recipe steps rules"
        #endif
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US"))
    }

    private static func tokens(_ text: String) -> [String] {
        folded(text).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    static func matches(_ text: String, excluding unavailable: Set<String> = []) -> [Item] {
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
        var direct: [Item] = [], related: [Item] = []
        for item in catalog where !unavailable.contains(item.id) {
            if useWords ? matchesAll(item.titleWords) : matchesField(item.title) {
                direct.append(item)
            } else if useWords ? matchesAll(item.words) : item.fields.contains(where: matchesField) {
                related.append(item)
            }
        }
        return direct + related
    }

    private(set) var query = ""
    private(set) var results: [Item] = []
    private var index = 0
    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var selected: Item? { results.indices.contains(index) ? results[index] : nil }

    mutating func update(_ text: String, excluding unavailable: Set<String> = []) {
        query = text
        results = Self.matches(text, excluding: unavailable)
        index = 0
    }

    mutating func move(_ offset: Int) {
        index = max(0, min(index + offset, results.count - 1))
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

    private func focus() {
        if let window = NSApp.keyWindow { SettingsView.focusSearch(in: window) }
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: focus) { Image(systemName: "magnifyingglass") }
                .buttonStyle(.plain)
                .keyboardShortcut("f", modifiers: .command)
                .accessibilityLabel("Find in Settings")
            SettingsQueryField(query: query, update: update, move: move, submit: submit, cancel: cancel)
                .frame(minWidth: 0, maxWidth: .infinity)
            if !query.isEmpty {
                Button {
                    update("")
                    focus()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .frame(width: 16, height: 20).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("settings.search.clear")
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 7)
        .frame(height: 27)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.65), in: RoundedRectangle(cornerRadius: 7))
        .overlay {
            RoundedRectangle(cornerRadius: 7).strokeBorder(Color(nsColor: .separatorColor))
                .allowsHitTesting(false)
        }
    }
}

private struct SettingsQueryField: NSViewRepresentable {
    let query: String
    let update: (String) -> Void
    let move: (Int) -> Void
    let submit: () -> Void
    let cancel: () -> Void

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
        field.font = .systemFont(ofSize: 12)
        field.placeholderString = "Search settings"
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityLabel("Search settings")
        field.setAccessibilityIdentifier("settings.search")
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        field.actions = self
        if field.stringValue != query {
            field.stringValue = query
            if query.isEmpty { field.currentEditor()?.string = "" }
        }
    }
}

struct SettingsSearchResults: View {
    let search: SettingsSearch
    let choose: (SettingsSearch.Item) -> Void

    var body: some View {
        if search.results.isEmpty {
            ContentUnavailableView("No settings found", systemImage: "magnifyingglass",
                                   description: Text("Try a different setting or section name."))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings.search.empty")
        } else {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Search results").font(.headline).accessibilityAddTraits(.isHeader)
                            .padding(.bottom, 6)
                        ForEach(search.results) { item in
                            result(item, selected: search.selected?.id == item.id)
                                .id(item.id)
                        }
                    }
                    .padding(17)
                }
                .onChange(of: search.selected?.id) { _, id in
                    if let id { reader.scrollTo(id) }
                }
            }
        }
    }

    private func result(_ item: SettingsSearch.Item, selected: Bool) -> some View {
        Button { choose(item) } label: {
            HStack(spacing: 10) {
                Image(systemName: item.section.sidebarImage)
                    .frame(width: 22).foregroundStyle(item.section.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).font(.system(size: 13, weight: .medium))
                    Text(item.group == item.title || item.group == item.section.title
                         ? item.section.title : item.section.title + " › " + item.group)
                        .font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(9)
            .background(selected ? Color.accentColor.opacity(0.17) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title + ", " + item.section.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settings.result." + item.id)
    }
}
#endif
