// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import SwiftUI
import CopyFrostCore
import CopyFrostUI

/// AppKit owns the menu bar while a regular window is in front. The shortcut
/// panel remains non-activating so a paste goes to the previously active app.
@MainActor
final class CopyFrostMenus: NSObject, NSMenuDelegate, NSMenuItemValidation {
    private weak var owner: AppDelegate?
    private let bar = NSMenu()
    private var custom: [String: NSMenuItem] = [:]
    private var installed = false
    private static let transformMenu = NSUserInterfaceItemIdentifier("transform-text")

    init(owner: AppDelegate) { self.owner = owner; super.init() }

    func install() {
        guard !installed else {
            if NSApp.mainMenu !== bar { NSApp.mainMenu = bar }
            return
        }
        installed = true
        let app = menu("CopyFrost")
        add(app, String(localized: "About CopyFrost"), "about")
        add(app, String(localized: "What’s New"), "updates")
        add(app, String(localized: "Set Up CopyFrost…"), "setup")
        app.addItem(.separator())
        add(app, String(localized: "Settings…"), "settings", key: ",")
        let services = NSMenu(title: String(localized: "Services"))
        let parent = app.addItem(withTitle: String(localized: "Services"), action: nil, keyEquivalent: "")
        parent.submenu = services
        NSApp.servicesMenu = services
        app.addItem(.separator())
        add(app, String(localized: "Hide CopyFrost"), "hide", key: "h")
        app.addItem(.separator())
        add(app, String(localized: "Quit CopyFrost"), "quit", key: "q")

        let file = menu(String(localized: "menu.file", defaultValue: "File", comment: "Menu bar title"))
        add(file, String(localized: "Open History"), "history")
        add(file, String(localized: "Open Quick Strip"), "strip")
        file.addItem(.separator())
        add(file, String(localized: "Show in Finder"), "folder")
        add(file, String(localized: "Item Details…"), "details")
        file.addItem(.separator())
        add(file, String(localized: "Save to File…"), "export", key: "s", modifiers: [.command, .shift])
        add(file, String(localized: "Save Changes"), "save", key: "s")
        file.addItem(.separator())
        #if COPYFROST_NEW_FILTER
        addCreation(file, "New Filter…", "new-filter")
        #endif
        #if COPYFROST_NEW_TRANSFORM
        addCreation(file, "New Transform…", "new-transform")
        #endif
        add(file, String(localized: "Clean Up History…"), "cleanup")
        add(file, String(localized: "Close Window"), "close", key: "w")

        let edit = menu(String(localized: "menu.edit", defaultValue: "Edit", comment: "Menu bar title"))
        add(edit, String(localized: "Undo"), "undo", key: "z")
        add(edit, String(localized: "Redo"), "redo", key: "z", modifiers: [.command, .shift])
        edit.addItem(.separator())
        for (title, action, key) in [
            (String(localized: "Cut"), #selector(NSText.cut(_:)), "x"),
            (String(localized: "Copy"), #selector(NSText.copy(_:)), "c"),
            (String(localized: "Paste"), #selector(NSText.paste(_:)), "v"),
            (String(localized: "Select All"), #selector(NSText.selectAll(_:)), "a")
        ] { edit.addItem(withTitle: title, action: action, keyEquivalent: key) }
        edit.addItem(.separator())
        add(edit, String(localized: "Edit Item…"), "edit")
        let transforms = NSMenu(title: String(localized: "Transform Text"))
        transforms.identifier = Self.transformMenu
        transforms.delegate = self
        let command = edit.addItem(withTitle: String(localized: "Transform Text"), action: nil, keyEquivalent: "")
        command.submenu = transforms
        add(edit, AppSettings.offersAutoPaste ? String(localized: "Copy Without Pasting") : String(localized: "Copy"), "copy")
        edit.addItem(.separator())
        add(edit, String(localized: "Find in History…"), "find")

        let view = menu(String(localized: "menu.view", defaultValue: "View", comment: "Menu bar title"))
        add(view, String(localized: "Preview Pane"), "pane")
        add(view, String(localized: "Space Peek on Click"), "peek")
        add(view, String(localized: "Image Thumbnails"), "thumbnails")
        view.addItem(.separator())
        add(view, String(localized: "Proxies Only"), "proxies")
        add(view, String(localized: "View Options…"), "options")

        let window = menu(String(localized: "Window"))
        add(window, String(localized: "Full History"), "full")
        add(window, String(localized: "Quick Strip"), "quick")
        add(window, String(localized: "Settings"), "window-settings")
        window.addItem(.separator())
        add(window, String(localized: "Restore History Size"), "reset-size")
        NSApp.windowsMenu = window

        let help = menu(String(localized: "Help"))
        for entry in HelpMenu.entries() {
            switch entry {
            case .page(let page): add(help, entry.title, "page-" + page.rawValue)
            #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
            case .form(let form):
                add(help, entry.title, "support-" + form.id)
                #if DEBUG
                custom["support-" + form.id]?.badge = NSMenuItemBadge(string: "Debug")
                #endif
            #endif
            case .source: add(help, entry.title, "source")
            case .about: add(help, entry.title, "help-about")
            case .separator: help.addItem(.separator())
            }
        }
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

    #if COPYFROST_NEW_FILTER || COPYFROST_NEW_TRANSFORM
    private func addCreation(_ menu: NSMenu, _ title: String, _ id: String) {
        add(menu, title, id)
        #if DEBUG
        custom[id]?.badge = NSMenuItemBadge(string: "Debug")
        #endif
    }
    #endif

    func updateBindings() {
        guard let owner else { return }
        let find = owner.settings.shortcuts[.find]
        custom["find"]?.keyEquivalent = find.menuKey
        custom["find"]?.keyEquivalentModifierMask = find.modifiers.eventFlags
    }

    private struct TransformCommand {
        let rowID: UUID
        let revision: UUID
        let choice: TransformID
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu.identifier == Self.transformMenu, let owner else { return }
        menu.removeAllItems()
        guard let vm = owner.panelVM, let row = selected, let revision = row.revision,
              row.hasPlainText, !row.isProtected, !row.isProxy, !row.hasFileURL, row.isAvailable,
              !owner.previewController.isEditing, !owner.recording.isMasked(owner.settings) else {
            menu.addItem(withTitle: String(localized: "Select visible text"), action: nil, keyEquivalent: "")
            return
        }
        for item in vm.rowTextTransforms(for: row) {
            let action = menu.addItem(withTitle: item.displayTitle, action: #selector(transform(_:)), keyEquivalent: "")
            action.representedObject = TransformCommand(rowID: row.id, revision: revision, choice: item.id)
            action.target = self
        }
        if menu.items.isEmpty {
            menu.addItem(withTitle: String(localized: "No enabled transforms"), action: nil, keyEquivalent: "")
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        if menu.identifier == Self.transformMenu { OpenMenus.shared.menuBarShowsNames = true }
    }

    func menuDidClose(_ menu: NSMenu) {
        if menu.identifier == Self.transformMenu { OpenMenus.shared.menuBarShowsNames = false }
    }

    private var selected: HistoryRow? {
        guard let owner, owner.panel?.isVisible == true, let vm = owner.panelVM,
              !vm.isLocked, !owner.session.isLocked, !vm.isPanelHidden, let id = vm.selectedID,
              !vm.isMaskedForRecording || vm.isRevealed(id) else { return nil }
        return vm.rows.first { $0.id == id && !$0.unreadable && $0.isLive(at: Date()) }
    }

    /// A text field keeps its own undo history, which the window's undo manager doesn't know about.
    private var textUndo: UndoManager? {
        guard let window = NSApp.keyWindow else { return nil }
        return window.firstResponder?.undoManager ?? window.undoManager
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let owner else { return false }
        let editing = owner.previewController.isEditing
        let vm = owner.panelVM, row = selected
        let history = owner.panel?.isVisible == true && !owner.session.isLocked && vm?.isLocked == false
        if owner.activeSheet != nil || owner.modalDepth > 0 || NSApp.modalWindow != nil { return false }
        if item.action == #selector(transform(_:)) {
            guard !editing, !owner.recording.isMasked(owner.settings), let vm, vm.hasCurrentResults,
                  let row, let command = item.representedObject as? TransformCommand,
                  row.id == command.rowID, row.revision == command.revision else { return false }
            return vm.rowTextTransforms(for: row).contains { $0.id == command.choice }
        }
        switch item.identifier?.rawValue {
        case "setup": return !editing && !owner.session.isLocked
        case "cleanup":
            return !editing && !owner.presentationBlocked && !owner.session.isLocked && vm?.isLocked != true
        case "new-filter", "new-transform":
            // Settings hides its lists while the app is locked or masked.
            return !editing && !owner.presentationBlocked && !owner.session.isLocked && vm?.isLocked != true
                && !owner.recording.isMasked(owner.settings) && owner.settingsWindow?.attachedSheet == nil
        case "export":
            guard let row else { return false }
            return history && !editing && !owner.recording.isMasked(owner.settings) && !row.unreadable
                && row.revision != nil && !row.requiresRecopy && (row.isAvailable || row.isProxy)
        case "save": return owner.previewController.canSave
        case "undo": return editing ? owner.previewController.canUndo : textUndo?.canUndo == true
        case "redo": return editing ? owner.previewController.canRedo : textUndo?.canRedo == true
        case "close": return owner.panel?.isKeyWindow == true || NSApp.keyWindow != nil
        case "quit", "hide": return !owner.previewController.isSaving
        case "folder":
            item.title = row?.isProxy == true && row?.isAvailable == false
                ? String(localized: "Locate Original…") : String(localized: "Show in Finder")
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
            item.title = inSettings ? String(localized: "Find in Settings…") : String(localized: "Find in History…")
            return inSettings || (!editing && !owner.session.isLocked)
        case "full": item.state = history && vm?.displayMode == .full ? .on : .off
        case "quick": item.state = history && vm?.displayMode == .strip ? .on : .off
        case "window-settings": item.state = owner.settingsWindow?.isKeyWindow == true ? .on : .off
        default: break
        }
        return !editing
    }

    @objc private func transform(_ item: NSMenuItem) {
        guard validateMenuItem(item), let owner, let command = item.representedObject as? TransformCommand,
              owner.transformConfig.transform(withID: command.choice) != nil else { return }
        owner.panelVM?.pasteWithTransform(rowID: command.rowID, transform: command.choice)
    }

    @objc private func performCommand(_ item: NSMenuItem) {
        guard validateMenuItem(item), let owner else { return }
        var settings = owner.settings
        let editor = owner.previewController
        let id = item.identifier?.rawValue
        switch id {
        case "about", "help-about": owner.showAbout()
        case "updates": owner.showWhatsNew()
        case "settings", "window-settings": owner.openSettings()
        case "hide": NSApp.hide(nil)
        case "quit": NSApp.terminate(nil)
        case "history", "full": owner.showRegularHistory()
        case "strip", "quick": owner.showQuickStrip()
        case "folder":
            guard let row = selected else { return }
            if row.isAvailable { owner.panelVM?.showInFinder(rowID: row.id) }
            else { owner.panelVM?.relinkProxy(rowID: row.id) }
        case "details": if let row = selected { owner.panelVM?.openDetails(rowID: row.id) }
        case "edit": if let row = selected { owner.panelVM?.editItem(rowID: row.id) }
        case "setup": owner.openSetup()
        case "cleanup": owner.openHistoryCleanup()
        #if COPYFROST_NEW_FILTER
        case "new-filter": owner.openSettings(to: .newFilter)
        #endif
        #if COPYFROST_NEW_TRANSFORM
        case "new-transform": owner.openSettings(to: .newTransform)
        #endif
        case "export": if let row = selected { owner.panelVM?.requestSaveToFile(row.id) }
        case "save": editor.save()
        case "close":
            if owner.panel?.isKeyWindow == true {
                if editor.requestClose() { owner.panel?.hide() }
            } else { NSApp.keyWindow?.performClose(nil) }
        case "undo":
            if editor.isEditing { editor.undo() } else { textUndo?.undo() }
        case "redo":
            if editor.isEditing { editor.redo() } else { textUndo?.redo() }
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
                NotificationCenter.default.post(name: .copyFrostShowViewOptions, object: owner.panel)
            } else { owner.openSettings(to: .viewOptions) }
        case "reset-size": owner.restoreLayout()
        case "source": NSWorkspace.shared.open(AboutLinks.sourceRepo)
        case let id? where id.hasPrefix("page-"):
            if let page = HelpPage(rawValue: String(id.dropFirst(5))) { owner.showHelp(page) }
        #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
        case let id? where id.hasPrefix("support-"):
            if let form = SupportForm(rawValue: String(id.dropFirst(8))) { owner.showSupport(form) }
        #endif
        default: break
        }
    }
}

extension AppDelegate {
    private var canPreviewHistoryTransforms: Bool {
        !presentationBlocked && !session.isLocked && !recording.isMasked(settings) &&
            !previewController.isEditing && panelVM?.isAuthenticating != true &&
            activeSheet == nil && modalDepth == 0 && panel?.attachedSheet == nil
    }

    func previewHistoryTransforms() {
        guard canPreviewHistoryTransforms else { return }
        showRegularHistory()
        guard let panel, panel.isVisible, panel.attachedSheet == nil, let vm = panelVM else { return }
        vm.canPresentTransformMenu = { [weak self, weak panel] in
            guard let self, let panel, self.panel === panel, panel.isVisible else { return false }
            return self.canPreviewHistoryTransforms
        }
        vm.requestTransformMenu(using: previewController)
    }

    func showRegularHistory() {
        guard previewController.requestClose() else { return }
        panelVM?.cancelOpenDestination()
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
        panelVM?.cancelOpenDestination()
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
            NotificationCenter.default.post(name: .copyFrostFocusSearch, object: panel)
        }
    }
}
#endif
