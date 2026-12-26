// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import AppKit
import CopyFrostCore

extension RowMenuEntry.KeyHint {
    func shortcut(in preferences: ShortcutPreferences) -> LocalShortcut {
        switch self {
        case .returnKey: preferences[.paste]
        case .optionReturn: preferences[.plain]
        case .optionCommandReturn: preferences[.repeatTransform]
        case .pin: preferences[.pin]
        case .reveal: preferences[.reveal]
        case .delete: preferences[.remove]
        // Fixed in the File menu and reserved from rebinding.
        case .save: LocalShortcut(key: "s", modifiers: [.command, .shift])
        }
    }
}

private extension ShortcutModifiers {
    var viewModifiers: EventModifiers {
        var result: EventModifiers = []
        if contains(.command) { result.insert(.command) }
        if contains(.option) { result.insert(.option) }
        if contains(.shift) { result.insert(.shift) }
        if contains(.control) { result.insert(.control) }
        return result
    }
}

extension HistoryPanelViewModel {
    /// The commands of every row menu: the context menu, the strip's More button and the keyboard menu.
    /// While masking is on, a revealed row still gets the masked commands.
    func rowMenuSections(for row: HistoryRow) -> [[RowMenuEntry]] {
        let revealed = isRevealed(row.id)
        if isMaskedForRecording { return RecordingRowMenu.sections(for: row, locked: isLocked, revealed: revealed) }
        return RowMenuModel.sections(for: row, isLocked: isLocked, transforms: rowTextTransforms(for: row),
                                     revealed: revealed, autoPasteEnabled: settings.autoPasteEnabled,
                                     repeatTransform: lastTransformID,
                                     strip: displayMode == .strip)
    }
}

/// SwiftUI rendering of RowMenuModel for the .contextMenu surface. Pure mapping:
/// every Button routes through performMenuAction; no visibility or security logic
/// lives here (the model and the VM own those).
struct RowContextMenuContent: View {
    let row: HistoryRow
    @ObservedObject var viewModel: HistoryPanelViewModel
    var onCustomExpiration: (() -> Void)? = nil

    var body: some View {
        let sections = viewModel.rowMenuSections(for: row)
        ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
            if index > 0 { Divider() }
            ForEach(section) { entry in
                entryView(entry)
            }
        }
    }

    // Submenu nesting is one level deep (only Set TTL), and its children are leaf
    // entries, so the children render as plain buttons rather than recursing back into
    // entryView (which would make the opaque return type self-referential).
    @ViewBuilder private func entryView(_ entry: RowMenuEntry) -> some View {
        if entry.submenu.isEmpty {
            button(for: entry)
        } else {
            Menu(entry.title) {
                ForEach(entry.submenu) { sub in
                    if sub.separatorBefore { Divider() }
                    if sub.isNote { Button(sub.title) {}.disabled(true) } else { button(for: sub) }
                }
            }
        }
    }

    @ViewBuilder private func button(for entry: RowMenuEntry) -> some View {
        let target = viewModel.actionTarget(for: row)
        let base = Button(role: entry.isDestructive ? .destructive : nil) {
            guard viewModel.permits(target) else { return }
            if entry.isCustomExpiration {
                onCustomExpiration?()
            } else if let action = entry.action {
                viewModel.performMenuAction(action, rowID: row.id)
            }
        } label: {
            Label(entry.title, systemImage: entry.systemImage)
        }
        if entry.isCustomExpiration {
            base.disabled(onCustomExpiration == nil || viewModel.isMaskedForRecording)
        } else if entry.action == .editItem && viewModel.isMaskedForRecording {
            EmptyView()
        } else if let hint = entry.keyHint {
            let shortcut = hint.shortcut(in: viewModel.settings.shortcuts)
            if let key = shortcut.menuKey.first {
                base.keyboardShortcut(KeyEquivalent(key), modifiers: shortcut.modifiers.viewModifiers)
            } else {
                base
            }
        } else {
            base
        }
    }
}

/// ⌘. renders the SAME model as an NSMenu: SwiftUI cannot open a .contextMenu
/// programmatically, so the keyboard path is honest AppKit. Built fresh per press
/// (entries depend on live row state) and popped at the selected row's tracked
/// frame, falling back to a point under the header when the selected row has no
/// frame (scrolled out of the lazy list). Placement is cosmetic; routing is what
/// the tests lock.
@MainActor
enum RowMenuPresenter {
    static func popUp(
        sections: [[RowMenuEntry]],
        at rowFrame: CGRect?,
        in window: NSWindow,
        preferences: ShortcutPreferences = .init(),
        onCustomExpiration: (() -> Void)? = nil,
        onAction: @escaping @MainActor (RowMenuAction) -> Void
    ) {
        guard !sections.isEmpty, let contentView = window.contentView else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        for (index, section) in sections.enumerated() {
            if index > 0 { menu.addItem(.separator()) }
            for entry in section { menu.addItem(item(for: entry, preferences: preferences, onCustomExpiration: onCustomExpiration, onAction: onAction)) }
        }
        // SwiftUI's .global space is top-left-origin in the window's content; the
        // panel's container NSView is bottom-left-origin, so flip through its height.
        let frame = rowFrame ?? CGRect(x: 14, y: 96, width: 0, height: 18)
        let point = NSPoint(x: frame.minX + 36,
                            y: contentView.bounds.height - frame.maxY)
        menu.popUp(positioning: nil, at: point, in: contentView)
    }

    private static func item(
        for entry: RowMenuEntry,
        preferences: ShortcutPreferences,
        onCustomExpiration: (() -> Void)?,
        onAction: @escaping @MainActor (RowMenuAction) -> Void
    ) -> NSMenuItem {
        guard entry.submenu.isEmpty else {
            let parent = NSMenuItem(title: entry.title, action: nil, keyEquivalent: "")
            parent.image = NSImage(systemSymbolName: entry.systemImage, accessibilityDescription: nil)
            let sub = NSMenu()
            sub.autoenablesItems = false
            for child in entry.submenu {
                if child.separatorBefore { sub.addItem(.separator()) }
                sub.addItem(item(for: child, preferences: preferences, onCustomExpiration: onCustomExpiration, onAction: onAction))
            }
            parent.submenu = sub
            return parent
        }
        let item = ClosureMenuItem(title: entry.title) {
            if entry.isCustomExpiration { onCustomExpiration?() }
            else if let action = entry.action { onAction(action) }
        }
        if entry.isCustomExpiration { item.isEnabled = onCustomExpiration != nil }
        if entry.isNote { item.isEnabled = false }
        item.image = NSImage(systemSymbolName: entry.systemImage, accessibilityDescription: nil)
        applyKeyHint(entry.keyHint, preferences: preferences, to: item)
        return item
    }

    private static func applyKeyHint(_ hint: RowMenuEntry.KeyHint?, preferences: ShortcutPreferences, to item: NSMenuItem) {
        guard let hint else { return }
        let shortcut = hint.shortcut(in: preferences)
        item.keyEquivalent = shortcut.menuKey
        item.keyEquivalentModifierMask = shortcut.modifiers.eventFlags
    }
}
#endif
