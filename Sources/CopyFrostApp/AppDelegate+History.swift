// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import SwiftUI
import CopyFrostCore
import CopyFrostUI

extension AppDelegate {
    func endContentPresentation(preservingEditor: Bool = false) {
        cancelHistoryExport()
        fileSaved.close()
        selectionValidity.invalidate()
        activePresentation?.cancel()
        activePresentation = nil
        contentDialog.cancel()
        if !preservingEditor { previewController.dismiss() }
        transformReview?.finish(.cancel)
        transformReview = nil
        if let sheet = activeSheet {
            activeSheet = nil
            if let parent = sheet.sheetParent { parent.endSheet(sheet, returnCode: .cancel) }
            sheet.orderOut(nil)
            sheet.contentViewController = nil
        }
    }

    func accessTicket(menu: Bool = false) -> @Sendable () -> Bool {
        let current = selectionValidity.ticket()
        let visible = menuValidity.ticket()
        let permit = session.commitPermission()
        return { current() && permit() && (!menu || visible()) && !Task.isCancelled }
    }

    func wirePanel(_ vm: HistoryPanelViewModel) {
        vm.historyFull = historyFull
        vm.showSetupReminder = setupReminder != nil
        vm.awaitingSetup = session.awaitingSetup
        vm.onRequestExport = { [weak self] row in self?.presentHistoryExport(row) }
        vm.onFileTransform = { [weak self] row, transform in self?.reviewFileTransform(row, transform: transform) }
        vm.onActivityMedia = { [weak self] row, action in self?.reviewActivityMedia(row, action: action) }
        vm.onOpenSetup = { [weak self] in self?.openSetup() }
        vm.onDeferSetup = { [weak self] in self?.deferSetup() }
        vm.onManageFilters = { [weak self] in self?.openSettings(to: .filters) }
        vm.onStripSettings = { [weak self] in self?.openSettings(to: .stripOptions) }
        vm.onManageTransforms = { [weak self] in self?.openSettings(to: .editPins) }
        vm.onOpenCleanup = { [weak self] in self?.openHistoryCleanup() }
        vm.onProtectRow = { [weak self] id, revision in self?.moveToSecure(rowID: id, revision: revision) }
        vm.onMoveRow = { [weak self] from, to, ids in
            self?.moveItem(from: from, to: to, ids: ids, menu: false)
        }
        vm.onShowInFinder = { [weak self] id, revision in
            self?.openOriginal(id, revision: revision)
        }
        vm.onRelinkProxy = { [weak self] id, revision in
            self?.openOriginal(id, revision: revision, locate: true)
        }
        vm.onRequestSecretCorrection = { [weak self] id, revision in
            self?.correctSecret(id, revision: revision)
        }
        vm.onEditItem = { [weak self] id, revision in
            self?.previewController.startEdit(id: id, revision: revision)
        }
        vm.mediaThumbnail = { [weak self] row in await self?.thumbnail(row, menu: false) }
        previewController.loadMedia = { [weak self] row in await self?.selectedMedia(row) }
        previewController.loadAttachedText = { [weak self] row in await self?.attachedText(row) }
        previewController.saveText = { [weak self] row, text in
            guard let self else { return false }
            return await self.saveText(row, text: text)
        }
        previewController.saveFile = { [weak self] row, doc, text in
            guard let self else { return false }
            return await self.saveFile(row, document: doc, text: text)
        }
        previewController.onExpiration = { [weak self] id, option in
            guard let self, option.isValid else { return }
            self.mutate { store, _, valid in
                let now = Date()
                return try await store.setExpiry(option.expiration(from: now), id: id, now: now,
                                                 retention: option, ifCurrent: valid)
            }
        }
        previewController.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            guard let self, self.panelRefreshPending, !self.previewController.isEditing else { return }
            self.panelRefreshPending = false
            Task { @MainActor [weak self] in await self?.refreshPanelIfNeeded() }
        }.store(in: &callbackCancellables)
        menuRevealObserver = vm.$menuRevealedRow
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                if self?.menuBar?.isPopoverShown == true { self?.refreshMenuBarCount() }
            }
        selectionObserver = vm.$selectedID.removeDuplicates().dropFirst().sink { [weak self] _ in
            self?.selectionValidity.invalidate()
            self?.cancelHistoryExport()
            self?.contentDialog.cancel()
            if self?.activeSheet != nil { self?.endContentPresentation() }
        }
        #if DEBUG && COPYFROST_TELEMETRY
        let usage = DebugUsage.shared
        usage.$enabled.combineLatest(usage.$locked).sink { [weak self, weak vm] enabled, locked in
            guard let self, let vm else { return }
            self.usageSubscriptions.removeAll()
            guard enabled, !locked else { return }
            vm.$searchText.map { !$0.isEmpty }.removeDuplicates().dropFirst().sink { active in
                if active && usage.collecting { usage.count(.search) }
            }.store(in: &self.usageSubscriptions)
            vm.$activeFilter.removeDuplicates().dropFirst().sink { filter in
                if usage.collecting { usage.count(.filter, category: filter.primaryType) }
            }.store(in: &self.usageSubscriptions)
            vm.$peekedID.removeDuplicates().dropFirst().sink { [weak vm] id in
                guard usage.collecting, let id, let row = vm?.rows.first(where: { $0.id == id }) else { return }
                usage.count(.peek, category: row.primaryType, protected: row.isProtected)
            }.store(in: &self.usageSubscriptions)
        }.store(in: &callbackCancellables)
        #endif
    }

    func wireStatusMenu() {
        menuBar?.onPopoverDidClose = { [weak self] in
            guard let self else { return }
            menuRefreshDidClose()
            if panel?.isVisible != true { recordingDetectorDidClose() }
        }
        menuBar?.onPopoverWillShow = { [weak self] in
            guard let self else { return }
            cancelHistoryExport()
            menuValidity.invalidate()
            panelVM?.menuDidShow()
            panelVM?.showsAccessibilityHint = !AccessibilityPermission.isGranted
            attemptStartRecordingDetector()
            refreshMenuBarCount(popoverOpening: true)
            pasteCoordinator?.rememberActiveApp()
            #if DEBUG && COPYFROST_TELEMETRY
            if !popoverIsLocked { DebugUsage.shared.count(.menu) }
            #endif
        }
        menuBar?.onClipAction = { [weak self] action in self?.menuAction(action) }
        menuBar?.onToggleMaskRecords = { [weak self] in self?.toggleMenuMask() }
        menuBar?.onPlainPaste = { [weak self] id in self?.pasteClip(id: id, plain: true) }
        menuBar?.onRepeatTransform = { [weak self] id in
            guard let self, let last = panelVM?.lastTransformID,
                  transformConfig.availableTransforms().contains(where: { $0.id == last }) else { return }
            pasteClip(id: id, transform: last)
        }
        menuBar?.onFindHistory = { [weak self] in self?.focusHistorySearch() }
        menuBar?.thumbnailProvider = { [weak self] id in
            guard let self, isVisibleInMenu(id), let row = try? await historyQuery?.deliveryRow(for: id),
                  row.revision == menuFeed[id] else { return nil }
            let image = await thumbnail(row, menu: true)
            // That read can be the first to find the image damaged.
            if image == nil, let live = try? await historyQuery?.deliveryRow(for: id), live.unreadable {
                refreshMenuBarCount()
            }
            return image
        }
    }

    private func isVisibleInMenu(_ id: UUID) -> Bool {
        !popoverIsLocked && menuFeed[id] != nil && menuBar?.visibleClipIDs.contains(id) == true
    }

    private func menuAction(_ action: MenuBarController.ClipAction) {
        guard !popoverIsLocked, let menuBar, menuBar.isPopoverShown else { return }
        let id = action.clipID
        guard isVisibleInMenu(id), let revision = menuFeed[id],
              menuBar.selectClip(id, revision: revision) else { return }
        if menuSelection != id {
            menuValidity.invalidate()
            menuActionTask?.cancel()
            panelVM?.clearMenuReveal()
        }
        menuSelection = id
        let hidden = recording.isMasked(settings) && panelVM?.menuRevealedRow?.id != id
        switch action {
        case .select: refreshMenuBarCount()
        case .toggleReveal:
            guard buildPanelIfNeeded() != nil, isVisibleInMenu(id) else { return }
            panelVM?.toggleMenuReveal(rowID: id, expectedRevision: revision)
            refreshMenuBarCount()
        case .togglePin: pin(rowID: id)
        case .delete: deleteFromMenu(id, revision: revision)
        case .move(_, let to):
            guard !hidden, isVisibleInMenu(to) else { return }
            moveItem(from: id, to: to, ids: menuBar.visibleClipIDs, menu: true)
        case .moveToSecure: if !hidden { moveToSecretsFromMenu(id, revision: revision) }
        case .showInFinder: if !hidden { openOriginal(id, revision: revision, menu: true) }
        case .relinkProxy: if !hidden { openOriginal(id, revision: revision, locate: true, menu: true) }
        case .moveOutOfSecrets: if !hidden { correctSecret(id, revision: revision, menu: true) }
        case .transform(_, let expected, let choice):
            guard expected == revision, !hidden, !recording.isMasked(settings),
                  transformConfig.availableTransforms().contains(where: { $0.id == choice }) else { return }
            pasteClip(id: id, transform: choice)
        case .saveToFile:
            guard !recording.isMasked(settings) else { return }
            exportFromMenu(id, revision: revision)
        case .editItem:
            guard !hidden, !recording.isMasked(settings) else { return }
            openPanel(mode: .full)
            Task { [weak self] in
                guard let self, let vm = panelVM, !vm.isLocked else { return }
                vm.activeFilter = .all
                vm.searchText = ""
                await vm.reload()
                guard panel?.isVisible == true, vm.rows.contains(where: {
                    $0.id == id && $0.revision == revision && !$0.isProtected
                }) else { return }
                vm.editItem(rowID: id)
            }
        }
    }

    private func deleteFromMenu(_ id: UUID, revision: UUID) {
        let valid = accessTicket(menu: true)
        menuActionTask?.cancel()
        menuActionTask = Task { [weak self] in
            guard let self, await menuBar?.confirm(.delete, id: id, revision: revision) == true, valid(),
                  let row = try? await historyQuery?.deliveryRow(for: id),
                  valid(), !Task.isCancelled, row.revision == revision, isVisibleInMenu(id) else { return }
            if row.isProtected && settings.requireTouchIDForCredentials {
                guard await SystemAuthGate().authenticate(reason: String(localized: "delete this protected item")) else { return }
            }
            guard valid(), !Task.isCancelled, !popoverIsLocked,
                  let live = try? await historyQuery?.deliveryRow(for: id), live.revision == revision else { return }
            guard valid(), menuSelection == id else { return }
            delete(rowID: id, revision: revision, isCurrent: valid)
        }
    }

    private func moveToSecretsFromMenu(_ id: UUID, revision: UUID) {
        let valid = accessTicket(menu: true)
        menuActionTask?.cancel()
        menuActionTask = Task { [weak self] in
            guard let self, await menuBar?.confirm(.moveToSecrets, id: id, revision: revision) == true,
                  valid(), menuSelection == id, isVisibleInMenu(id) else { return }
            moveToSecure(rowID: id, revision: revision)
        }
    }

    func moveItem(from: UUID, to: UUID, ids: [UUID], menu: Bool) {
        guard !session.isLocked, ids.contains(from), ids.contains(to), from != to else { return }
        mutate { store, query, valid in
            guard let row = try await query.deliveryRow(for: from), valid() else { return false }
            let moved = try await store.move(id: from, to: to, visibleIDs: ids, menu: menu, ifCurrent: valid)
            #if DEBUG && COPYFROST_TELEMETRY
            if moved { DebugUsage.shared.count(.move, category: row.primaryType, protected: row.isProtected) }
            #endif
            return moved
        }
    }
}
#endif
