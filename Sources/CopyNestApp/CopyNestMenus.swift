// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import SwiftUI
import CopyNestCore
import CopyNestUI

/// AppKit owns the menu bar while a regular window is in front. The shortcut
/// panel remains non-activating so a paste goes to the previously active app.
@MainActor
final class CopyNestMenus: NSObject, NSMenuDelegate, NSMenuItemValidation {
    private weak var owner: AppDelegate?
    private let bar = NSMenu()
    private var custom: [String: NSMenuItem] = [:]
    private var installed = false

    init(owner: AppDelegate) { self.owner = owner; super.init() }

    func install() {
        guard !installed else {
            if NSApp.mainMenu !== bar { NSApp.mainMenu = bar }
            return
        }
        installed = true
        let app = menu("CopyFrost")
        add(app, "About CopyFrost", "about")
        add(app, "What’s New", "updates")
        add(app, "Set Up CopyFrost…", "setup")
        app.addItem(.separator())
        add(app, "Settings…", "settings", key: ",")
        let services = NSMenu(title: "Services")
        let parent = app.addItem(withTitle: "Services", action: nil, keyEquivalent: "")
        parent.submenu = services
        NSApp.servicesMenu = services
        app.addItem(.separator())
        add(app, "Hide CopyFrost", "hide", key: "h")
        app.addItem(.separator())
        add(app, "Quit CopyFrost", "quit", key: "q")

        let file = menu("File")
        add(file, "Open History", "history")
        add(file, "Open Quick Strip", "strip")
        file.addItem(.separator())
        add(file, "Show in Finder", "folder")
        add(file, "Item Details…", "details")
        file.addItem(.separator())
        add(file, "Save to File…", "export", key: "s", modifiers: [.command, .shift])
        add(file, "Save Changes", "save", key: "s")
        file.addItem(.separator())
        add(file, "Clean Up History…", "cleanup")
        add(file, "Close Window", "close", key: "w")

        let edit = menu("Edit")
        add(edit, "Undo", "undo", key: "z")
        add(edit, "Redo", "redo", key: "z", modifiers: [.command, .shift])
        edit.addItem(.separator())
        for (title, action, key) in [
            ("Cut", #selector(NSText.cut(_:)), "x"),
            ("Copy", #selector(NSText.copy(_:)), "c"),
            ("Paste", #selector(NSText.paste(_:)), "v"),
            ("Select All", #selector(NSText.selectAll(_:)), "a")
        ] { edit.addItem(withTitle: title, action: action, keyEquivalent: key) }
        edit.addItem(.separator())
        add(edit, "Edit Item…", "edit")
        let transforms = NSMenu(title: "Transform Text")
        transforms.delegate = self
        let command = edit.addItem(withTitle: "Transform Text", action: nil, keyEquivalent: "")
        command.submenu = transforms
        add(edit, "Copy Without Pasting", "copy")
        edit.addItem(.separator())
        add(edit, "Find in History…", "find")

        let view = menu("View")
        add(view, "Preview Pane", "pane")
        add(view, "Space Peek on Click", "peek")
        add(view, "Image Thumbnails", "thumbnails")
        view.addItem(.separator())
        add(view, "Proxies Only", "proxies")
        add(view, "View Options…", "options")

        let window = menu("Window")
        add(window, "Full History", "full")
        add(window, "Quick Strip", "quick")
        add(window, "Settings", "window-settings")
        window.addItem(.separator())
        add(window, "Restore History Size", "reset-size")
        NSApp.windowsMenu = window

        let help = menu("Help")
        add(help, "CopyFrost Help", "help")
        add(help, "Keyboard Shortcuts…", "keyboard")
        add(help, "Privacy and Recording…", "security")
        help.addItem(.separator())
        add(help, "What’s New", "help-updates")
        add(help, "Set Up CopyFrost…", "help-setup")
        add(help, "Acknowledgements", "credits")
        add(help, "About CopyFrost", "help-about")
        NSApp.helpMenu = help
        NSApp.mainMenu = bar
        updateBindings()
    }

    private func menu(_ title: String) -> NSMenu {
        let item = bar.addItem(withTitle: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        item.submenu = menu
        menu.delegate = self
        return menu
    }

    private func add(_ menu: NSMenu, _ title: String, _ id: String, key: String = "",
                     modifiers: NSEvent.ModifierFlags = .command) {
        let item = menu.addItem(withTitle: title, action: #selector(performCommand(_:)), keyEquivalent: key)
        item.keyEquivalentModifierMask = key.isEmpty ? [] : modifiers
        item.target = self
        item.identifier = .init(id)
        custom[id] = item
    }

    func updateBindings() {
        guard let owner else { return }
        let find = owner.settings.shortcuts[.find]
        custom["find"]?.keyEquivalent = find.menuKey
        custom["find"]?.keyEquivalentModifierMask = find.modifiers.eventFlags
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu.title == "Transform Text", let owner else { return }
        menu.removeAllItems()
        guard let row = selected, row.hasPlainText, !row.isProtected, !row.isProxy, row.isAvailable,
              !owner.previewController.isEditing, !owner.recording.isMasked(owner.settings) else {
            menu.addItem(withTitle: "Select visible text", action: nil, keyEquivalent: "")
            return
        }
        for item in owner.transformConfig.availableTransforms() {
            let action = menu.addItem(withTitle: item.displayTitle, action: #selector(transform(_:)), keyEquivalent: "")
            action.representedObject = item.id.rawValue
            action.target = self
        }
        if menu.items.isEmpty { menu.addItem(withTitle: "No enabled transforms", action: nil, keyEquivalent: "") }
    }

    private var selected: HistoryRow? {
        guard let owner, owner.panel?.isVisible == true, let vm = owner.panelVM,
              !vm.isLocked, !owner.session.isLocked, !vm.isPanelHidden, let id = vm.selectedID,
              !vm.isMaskedForRecording || vm.isRevealed(id) else { return nil }
        return vm.rows.first { $0.id == id && !$0.unreadable && $0.isLive(at: Date()) }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let owner else { return false }
        let editing = owner.previewController.isEditing
        let vm = owner.panelVM, row = selected
        let history = owner.panel?.isVisible == true && !owner.session.isLocked && vm?.isLocked == false
        if owner.activeSheet != nil || owner.modalDepth > 0 { return false }
        if item.action == #selector(transform(_:)) {
            return !editing && row?.isAvailable == true && row?.hasPlainText == true && row?.isProtected == false
                && row?.isProxy == false && !owner.recording.isMasked(owner.settings)
        }
        switch item.identifier?.rawValue {
        case "setup", "help-setup": return !editing && !owner.session.isLocked
        case "cleanup":
            return !editing && !owner.presentationBlocked && !owner.session.isLocked && vm?.isLocked != true
        case "export":
            guard let row else { return false }
            return history && !editing && !owner.recording.isMasked(owner.settings) && !row.unreadable
                && row.revision != nil && !row.requiresRecopy && (row.isAvailable || row.isProxy)
        case "save": return owner.previewController.canSave
        case "undo": return editing ? owner.previewController.canUndo : NSApp.keyWindow?.undoManager?.canUndo == true
        case "redo": return editing ? owner.previewController.canRedo : NSApp.keyWindow?.undoManager?.canRedo == true
        case "close": return owner.panel?.isKeyWindow == true || NSApp.keyWindow != nil
        case "quit", "hide": return !owner.previewController.isSaving
        case "folder":
            item.title = row?.isProxy == true && row?.isAvailable == false ? "Locate Original…" : "Show in Finder"
            return !editing && row?.isProtected == false && (row?.isProxy == true || row?.hasFileURL == true)
        case "details": return !editing && row != nil
        case "edit":
            return !editing && row?.isAvailable == true && row?.isProtected == false &&
                (row?.hasPlainText == true || row?.primaryType == .file)
        case "copy": return !editing && row?.isAvailable == true && row?.isProtected == false
        case "pane": item.state = owner.settings.previewPaneEnabled ? .on : .off
        case "peek":
            item.state = owner.settings.peekOnClick ? .on : .off
            return !editing && !owner.settings.pasteOnSelect
        case "thumbnails": item.state = owner.settings.showImageThumbnails ? .on : .off
        case "proxies":
            item.state = vm?.activeFilter == .proxies ? .on : .off
            return history && !editing && vm?.isMaskedForRecording == false &&
                (vm?.activeFilter == .proxies || (vm?.count(for: .proxies) ?? 0) > 0)
        case "find":
            let inSettings = owner.settingsWindow?.isKeyWindow == true
            item.title = inSettings ? "Find in Settings…" : "Find in History…"
            return inSettings || (!editing && !owner.session.isLocked)
        case "full": item.state = history && vm?.displayMode == .full ? .on : .off
        case "quick": item.state = history && vm?.displayMode == .strip ? .on : .off
        case "window-settings": item.state = owner.settingsWindow?.isKeyWindow == true ? .on : .off
        default: break
        }
        return !editing
    }

    @objc private func transform(_ item: NSMenuItem) {
        guard validateMenuItem(item), let owner, let row = selected, let key = item.representedObject as? String else { return }
        let id = TransformID(key)
        guard owner.transformConfig.transform(withID: id) != nil else { return }
        owner.panelVM?.pasteWithTransform(rowID: row.id, transform: id)
    }

    @objc private func performCommand(_ item: NSMenuItem) {
        guard validateMenuItem(item), let owner else { return }
        var settings = owner.settings
        let editor = owner.previewController
        let id = item.identifier?.rawValue
        switch id {
        case "about", "help-about": owner.showAbout()
        case "updates", "help-updates": owner.showWhatsNew()
        case "settings", "window-settings": owner.openSettings()
        case "hide": NSApp.hide(nil)
        case "quit": NSApp.terminate(nil)
        case "history", "full": owner.showRegularHistory()
        case "strip", "quick": owner.showQuickStrip()
        case "folder":
            guard let row = selected else { return }
            if row.isAvailable { owner.panelVM?.showInFinder(rowID: row.id) }
            else { owner.panelVM?.relinkProxy(rowID: row.id) }
        case "details": if let row = selected { owner.panelVM?.showDetails(rowID: row.id) }
        case "edit": if let row = selected { owner.panelVM?.editItem(rowID: row.id) }
        case "setup", "help-setup": owner.openSetup()
        case "cleanup": owner.openHistoryCleanup()
        case "export": if let row = selected { owner.panelVM?.requestSaveToFile(row.id) }
        case "save": editor.save()
        case "close":
            if owner.panel?.isKeyWindow == true {
                if editor.requestClose() { owner.panel?.hide() }
            } else { NSApp.keyWindow?.performClose(nil) }
        case "undo":
            if editor.isEditing { editor.undo() } else { NSApp.keyWindow?.undoManager?.undo() }
        case "redo":
            if editor.isEditing { editor.redo() } else { NSApp.keyWindow?.undoManager?.redo() }
        case "copy": if let row = selected { owner.panelVM?.copyRow(id: row.id) }
        case "find":
            if let window = owner.settingsWindow, window.isKeyWindow {
                SettingsView.focusSearch(in: window)
            } else {
                owner.focusHistorySearch()
            }
        case "pane":
            settings.previewPaneEnabled.toggle()
            if settings.previewPaneEnabled { settings.peekOnClick = false }
            owner.update(settings: settings)
        case "peek":
            settings.peekOnClick.toggle()
            if settings.peekOnClick { settings.previewPaneEnabled = false }
            owner.update(settings: settings)
        case "thumbnails": settings.showImageThumbnails.toggle(); owner.update(settings: settings)
        case "proxies":
            if let vm = owner.panelVM { vm.activeFilter = vm.activeFilter == .proxies ? .all : .proxies }
        case "options":
            if owner.panel?.isVisible == true, owner.panelVM?.isLocked == false {
                NotificationCenter.default.post(name: .copyNestShowViewOptions, object: owner.panel)
            } else { owner.openSettings(to: .view) }
        case "reset-size": owner.restoreLayout()
        case "help": owner.showQuickHelp()
        case "keyboard": owner.openSettings(to: .keyboard)
        case "security": owner.openSettings(to: .security)
        case "credits": owner.showAcknowledgements(focus: nil)
        default: break
        }
    }
}

extension AppDelegate {
    func showRegularHistory() {
        guard previewController.requestClose() else { return }
        pasteCoordinator?.rememberActiveApp()
        presentedHistory = true
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        appMenus?.install()
        if let vm = panelVM, panel?.isVisible == true {
            vm.expandToFull()
            sizeWindowToMode()
            panel?.show()
        } else { openPanel(mode: .full) }
    }

    func showQuickStrip() {
        guard previewController.requestClose() else { return }
        pasteCoordinator?.rememberActiveApp()
        endRegularHistory()
        if let vm = panelVM, panel?.isVisible == true {
            if !vm.isLocked { vm.displayMode = .strip }
            sizeWindowToMode()
            panel?.show()
        } else { openPanel(mode: .strip) }
    }

    func endRegularHistory() {
        guard presentedHistory else { return }
        presentedHistory = false
        restoreAccessoryUnlessOtherPolicyWindowVisible(closing: panel)
    }

    func focusHistorySearch() {
        if panel?.isVisible != true { showRegularHistory() }
        if panelVM?.displayMode == .strip { panelVM?.expandToFull() }
        Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, let panel, panel.isVisible, panelVM?.isLocked == false else { return }
            NotificationCenter.default.post(name: .copyNestFocusSearch, object: panel)
        }
    }

    func showQuickHelp() {
        let alert = NSAlert()
        alert.messageText = "CopyFrost Help"
        alert.informativeText = """
        Open History and type to search. Press \(settings.shortcuts[.peek].label) in list view to peek at one item.

        \(settings.shortcuts[.numbered].label) pastes a numbered clip. Drag the whole row to reorder.

        Proxies keep a reference to the original. Click Proxy in the preview to show the file in Finder.

        Use Security for manual masking and recording options. Other apps control their own windows.
        """
        alert.addButton(withTitle: "Done")
        alert.addButton(withTitle: "Keyboard Shortcuts…")
        CopyFrostAppearance.prepare(alert.window)
        if alert.runModal() == .alertSecondButtonReturn { openSettings(to: .keyboard) }
    }
}
#endif
