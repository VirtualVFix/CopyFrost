// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

#if DEBUG
import Combine
import CopyFrostCore
import CopyFrostUI

@MainActor
final class FixtureDelegate: NSObject, NSApplicationDelegate {
    private var panel: PanelWindow?
    private var model: HistoryPanelViewModel?
    private var visualFixture: VisualFixture?
    private var flowWindow: NSWindow?
    private var layout: AnyCancellable?
    private var initialEdit: AnyCancellable?
    private var quitSource: DispatchSourceSignal?
    private var desktop: NSWindow?
    private var menuRecording: MenuRecordingFixture?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Standard error, so the line stands above the SwiftUI messages of this launch. guest_check.py counts by it.
        let arguments = CommandLine.arguments.dropFirst().joined(separator: " ")
        FileHandle.standardError.write(Data("CN_LAUNCH \(arguments.prefix(200))\n".utf8))
        Task {
            do {
                let options = try FixtureConfiguration()
                try options.configureSession()
                if options.design {
                    // Park the pointer in a corner so no control is drawn as hovered.
                    let screen = CGDisplayBounds(CGMainDisplayID())
                    CGWarpMouseCursorPosition(CGPoint(x: screen.maxX - 1, y: screen.maxY - 1))
                    desktop = FixtureDesktop.window(dark: NSApp.effectiveAppearance.name == .darkAqua)
                }
                if let steps = options.steps {
                    // A sample row is selected first: a later selection closes what a step opened.
                    if options.comparison == nil { Task { await FixtureSteps.run(steps) } }
                } else if options.design && !options.scene.opensEditor {
                    Task { await FixtureSteps.clearFocus(after: .milliseconds(1_500)) }
                }
                if let index = CommandLine.arguments.firstIndex(of: "--paper-flow") {
                    guard Guest.isEnabled, CommandLine.arguments.indices.contains(index + 1) else {
                        throw FixtureConfiguration.Failure.invalidLaunch
                    }
                    let flow = CommandLine.arguments[index + 1]
                    let window: NSWindow
                    switch flow {
                    case "setup", "tour": window = GuideFixture.window(tour: flow == "tour")
                    case "motion-fox": window = MenuMotionFixture.window(.fox)
                    case "motion-paws": window = MenuMotionFixture.window(.paws)
                    case "motion-clipboard": window = MenuMotionFixture.window(.clipboard)
                    case "cleanup": window = try await CleanupFixture.window()
                    case "export": window = try await ExportFixture.window()
                    case "saved", "saved-protected":
                        window = ExportFixture.savedWindow(protected: flow == "saved-protected")
                    case "support": window = SupportFixture.window()
                    default: throw FixtureConfiguration.Failure.invalidLaunch
                    }
                    flowWindow = window
                    NSApp.activate(ignoringOtherApps: true)
                    window.makeKeyAndOrderFront(nil)
                    // Setup asks for the same confirmation as Settings before a lower limit removes records.
                    if flow == "setup" && options.scene == .capture {
                        let history = try FixtureHistory(options: options)
                        try await history.seedGallery()
                        await VisualFixture.reviewSampleLimit(history, on: window)
                    }
                    return
                }
                let history = try FixtureHistory(options: options)
                try await history.seed()
                if options.damaged { try await history.seedDamage() }
                if let files = history.originals { cleanUpOnQuit(files) }
                if options.scene.panel {
                    try await showHistory(history)
                } else {
                    let fixture = VisualFixture(history: history)
                    visualFixture = fixture
                    fixture.previewHistory = { [weak self] settings, config, filterID in
                        guard Guest.isEnabled, !options.locked, !options.masked, options.scene.section != nil else { return }
                        Task { @MainActor in
                            guard let self, self.panel == nil else { return }
                            do {
                                if history.ids.isEmpty {
                                    try await history.seedGallery(includeProxies: filterID == "proxies")
                                    if let files = history.originals { self.cleanUpOnQuit(files) }
                                }
                                try await self.showHistory(history, libraryPreview: (settings, config), filterID: filterID)
                            } catch {
                                NSApp.terminate(nil)
                            }
                        }
                    }
                    try await fixture.show()
                    if let files = history.originals { cleanUpOnQuit(files) }
                }
            } catch {
                // The data is synthetic; without the reason an empty launch log explains nothing.
                print("CN_FIXTURE_MISMATCH launch \(String(reflecting: error))")
                fflush(stdout)
                NSApp.terminate(nil)
            }
        }
    }

    private func cleanUpOnQuit(_ files: FixtureOriginals) {
        // The visual runner uses SIGTERM for both history panels and status menus.
        signal(SIGTERM, SIG_IGN)
        let quit = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        quit.setEventHandler {
            files.close()
            NSApp.terminate(nil)
        }
        quitSource = quit
        quit.resume()
        _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                                    object: nil, queue: .main) { [weak files] _ in
            files?.close()
        }
    }

    private func showHistory(_ history: FixtureHistory,
                             libraryPreview: (AppSettings, TransformConfig)? = nil, filterID: String? = nil) async throws {
        let options = history.options
        let index = SearchIndex()
        if !options.masked && !options.locked {
            let query = history.query
            await index.rebuildIfNeeded { try await query.indexableEntries() }
        }
        let preview = PreviewController()
        let model = HistoryPanelViewModel(
            query: history.query, settings: libraryPreview?.0 ?? options.settings, searchIndex: index,
            onClose: { [weak self] in
                guard self?.panel?.attachedSheet == nil else { return }
                if preview.requestClose() { self?.panel?.hide() }
            },
            // Unexpected delivery is a test failure. The slot scene reports the synthetic
            // callback through the selected row only, without a clipboard or target app.
            onPaste: { [weak self] id, plain, transform in
                guard options.scene == .pasteSlots, !plain, transform == nil,
                      let model = self?.model, model.deliveryApproval?.id == id,
                      let index = history.ids.prefix(9).firstIndex(of: id) else { NSApp.terminate(nil); return }
                model.select(id)
                self?.panel?.setAccessibilityIdentifier("fixture.paste.\(index + 1)")
            },
            onPin: { [weak self] id in
                Task {
                    do {
                        try await history.togglePin(id)
                        await self?.model?.reload()
                    } catch { NSApp.terminate(nil) }
                }
            },
            onDelete: { [weak self] id in
                guard options.stripCount != nil, history.ids.contains(id) else { NSApp.terminate(nil); return }
                Task {
                    do {
                        guard try await history.store.delete(id: id) else { NSApp.terminate(nil); return }
                        await self?.model?.reload()
                    } catch { NSApp.terminate(nil) }
                }
            },
            onCopy: { _ in NSApp.terminate(nil) },
            urlOpener: { [weak self] url in
                guard let panel = self?.panel, let model = self?.model else { return }
                FixtureReviews.reviewLink(url, in: panel, model: model, history: history)
            },
            availableTransforms: (libraryPreview?.1 ?? TransformConfig.empty).availableTransforms()
        )
        self.model = model
        FixtureSteps.showDetails = { [weak model] in
            if let id = model?.selectedID { model?.openDetails(rowID: id) }
        }
        if options.revealCycle {
            model.onRequestSecretCorrection = { [weak self, weak model] id, revision in
                guard let panel = self?.panel, let model else { return }
                Task {
                    await FixtureReviews.correctSecret(id, revision: revision, in: panel,
                                                       model: model, history: history)
                }
            }
        }
        if options.scene == .linkPreview && options.gallery {
            // Confirm the editor reaches the same storage operation as the app.
            // This database and the selected link belong to the synthetic host.
            preview.onExpiration = { [weak self, weak model] id, option in
                guard let model, model.selectedID == id, !model.isLocked, !model.isMaskedForRecording,
                      history.ids.indices.contains(1), id == history.ids[1], option == .weeks(2),
                      let before = model.rows.first(where: { $0.id == id }), before.primaryType == .link
                else { NSApp.terminate(nil); return }
                let others = model.rows.filter { $0.id != id }
                Task { @MainActor in
                    let now = Date()
                    guard let end = option.expiration(from: now),
                          (try? await history.store.setExpiry(end, id: id, now: now, retention: option)) == true
                    else { NSApp.terminate(nil); return }
                    await model.reload()
                    guard model.rows.filter({ $0.id != id }) == others,
                          let actual = model.rows.first(where: { $0.id == id })?.expiresAt,
                          abs(actual.timeIntervalSince(end)) < 1, before.expiresAt != actual
                    else { NSApp.terminate(nil); return }
                    self?.panel?.setAccessibilityIdentifier("fixture.expiration.verified")
                }
            }
        }
        if options.scene == .editableFile {
            // The fixture supports opening and cancelling the editor. It grants no write access.
            preview.saveFile = { _, _, _ in false }
            model.onFileTransform = { [weak self, weak model] row, transform in
                guard let panel = self?.panel, let model else { return }
                let ticket = model.mediaReviewTicket()
                Task {
                    await FixtureReviews.transformFile(row, transform: transform, in: panel,
                                                       model: model, history: history, ticket: ticket)
                }
            }
        }
        model.onRequestExport = { [weak self, weak model] row in
            guard let panel = self?.panel, let model else { return }
            FixtureReviews.observeRequest(row, in: panel, model: model, preview: preview, history: history)
        }
        if options.loadsMedia {
            model.onActivityMedia = { [weak self, weak model] row, action in
                guard let panel = self?.panel, let model else { return }
                FixtureReviews.observeRequest(row, action: action, in: panel, model: model,
                                              preview: preview, history: history)
            }
            model.mediaThumbnail = { row in await history.thumbnail(for: row) }
            preview.loadMedia = { row in await history.media(for: row) }
            preview.loadAttachedText = { [weak model] row in
                guard let model, !model.isLocked, !model.isMaskedForRecording, !model.isPanelHidden,
                      !row.isProtected, let revision = row.revision, row.id == model.selectedID,
                      let text = try? await history.query.attachedText(for: row.id, revision: revision),
                      !model.isLocked, !model.isMaskedForRecording, !model.isPanelHidden,
                      model.selectedID == row.id else { return nil }
                return text
            }
        }
        // Report only a validated callback in the guest. The fixture never launches Finder or a panel.
        model.onShowInFinder = { [weak self, weak model] id, revision in
            guard let row = model?.rows.first(where: { $0.id == id }), row.revision == revision,
                  row.isProxy, row.isAvailable else { NSApp.terminate(nil); return }
            if options.expireOriginal {
                guard model?.selectedID == id, row.referenceName == "Evening sail.jpg", row.primaryType == .image,
                      let originals = history.originals else { NSApp.terminate(nil); return }
                do { try originals.removeTestPhoto() } catch { NSApp.terminate(nil); return }
            }
            self?.panel?.setAccessibilityIdentifier("fixture.folder")
        }
        model.onRelinkProxy = { [weak self, weak model] id, revision in
            guard let row = model?.rows.first(where: { $0.id == id }), row.revision == revision,
                  row.isProxy, row.fileAvailability != .available else { NSApp.terminate(nil); return }
            self?.panel?.setAccessibilityIdentifier("fixture.locate")
        }
        model.onMoveRow = { [weak model] id, destination, visible in
            Task {
                do {
                    guard try await history.store.move(id: id, to: destination, visibleIDs: visible) else {
                        NSApp.terminate(nil)
                        return
                    }
                    await model?.reload()
                } catch { NSApp.terminate(nil) }
            }
        }
        model.onEditItem = { [weak model] id, revision in
            guard let model, !model.isMaskedForRecording, !model.isLocked,
                  let row = model.rows.first(where: { $0.id == id }), !row.isProtected else { return }
            preview.startEdit(id: id, revision: revision)
        }
        preview.saveText = { [weak model] row, text in
            guard let model, !model.isLocked, !model.isMaskedForRecording, !model.isPanelHidden,
                  model.selectedID == row.id, !row.isProtected, let revision = row.revision else { return false }
            do {
                guard try await history.store.replaceText(id: row.id, revision: revision, text: text)
                else { return false }
            } catch { return false }
            model.refreshAfterSave(row.id, replacing: revision)
            await index.remove(ids: [row.id])
            if let entry = try? await history.query.indexableEntry(for: row.id) {
                await index.add(id: entry.id, text: entry.text)
            }
            await model.reload()
            return true
        }
        model.onRecordingSettings = { [weak self] in
            self?.panel?.setAccessibilityIdentifier("fixture.recording-settings")
        }
        model.onTurnOffMasking = { [weak model] in model?.isMaskedForRecording = false }
        model.listedNotices = options.notices
        model.showsAccessibilityHint = options.comparison == .manualCopy
        model.historyFull = options.historyFull
        model.showSetupReminder = options.setupSkipped
        model.onOpenCleanup = { [weak self] in self?.panel?.setAccessibilityIdentifier("fixture.cleanup") }
        model.onOpenSetup = { [weak self] in self?.panel?.setAccessibilityIdentifier("fixture.setup") }
        let showPanelSettings: @MainActor (SettingsRoute) -> Void = { [weak self, weak model] route in
            guard let self, let panel, let model, !model.isLocked, !model.isPanelHidden else { return }
            if model.displayMode == .strip { panel.setAccessibilityIdentifier("fixture.strip.settings") }
            let fixture = VisualFixture(history: history)
            visualFixture = fixture
            fixture.showPanelSettings(route, in: panel, model: model)
        }
        model.onStripSettings = { showPanelSettings(.stripOptions) }
        if options.design {
            model.onManageFilters = { [weak self] in self?.panel?.setAccessibilityIdentifier("fixture.filters") }
            model.onManageTransforms = { [weak self] in self?.panel?.setAccessibilityIdentifier("fixture.transforms") }
        }
        model.onDeferSetup = { [weak model] in model?.showSetupReminder = false }
        model.onNoticeAction = { [weak model] _, notice in
            model?.listedNotices.removeAll { $0.id == notice.id }
        }
        model.markNeverOpened()
        model.isRecordingDetected = options.recording
        model.isMaskedForRecording = options.masked
        model.setLocked(options.locked, sessionLocked: options.locked && !options.gateOnly)
        model.requestOpen()
        if libraryPreview != nil { model.expandToFull() }
        if options.filtered { model.searchText = options.gallery ? "review" : "cedar" }
        if let activity = options.comparison?.activity {
            guard let filter = CategoryFilter(rawValue: activity.filter) else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
            model.activeFilter = filter
        }
        if options.emptySearch { model.searchText = "nothing here" }
        if options.wildcardSearch { model.searchText = "text*" }
        if options.scene == .proxyHistory && options.comparison != .allProxies { model.activeFilter = .proxies }
        if options.gallery && !options.locked && !options.masked {
            switch options.scene {
            case .imagePreview, .imageCompact, .imageRich: model.activeFilter = .image
            case .codePreview:
                if options.comparison == .yaml || options.comparison == .xml || options.comparison == .json {
                    model.activeFilter = .data
                } else { model.activeFilter = .code }
            default: break
            }
        }
        let targetIndex = options.gallery || options.originalStatus != nil || options.scene == .editableFile
            ? history.exampleIndex : 0
        let target = history.ids.indices.contains(targetIndex) ? history.ids[targetIndex] : nil
        if let target, !options.locked, !options.masked,
           options.scene.detailedPanel || options.scene == .resize || options.scene == .expiration ||
            options.comparison != nil || (options.gallery && options.scene == .history && options.after) {
            await model.reload()
            if options.comparison == nil { model.select(target) }
        }
        if options.damaged {
            await model.reload()
            model.select(history.ids[1])
        }
        if options.gallery, options.comparison == nil, options.settings.quickStripMode, options.rows == 4,
           !options.locked, !options.masked, let last = history.ids.last {
            await model.reload()
            model.select(last)
        }
        if options.scene == .peek && options.after && !options.locked && !options.masked {
            await model.reload()
            // The design opens a picture; in its records the fourth row is text.
            guard let row = model.rows.first(where: {
                options.design ? $0.primaryType == .image : $0.quickNumber == 4
            }) else { throw FixtureConfiguration.Failure.inconsistentSeed }
            model.clickRow(id: row.id)
        } else if options.scene == .peek && options.gallery && options.spacePeek && !options.locked && !options.masked {
            await model.reload()
            guard let target = history.ids.first else { throw FixtureConfiguration.Failure.inconsistentSeed }
            model.select(target)
            model.togglePeek()
        }

        let window = PanelWindow(rootView: HistoryPanelView(
            viewModel: model, previewController: preview, openSettings: showPanelSettings
        ))
        window.suppressAutoHide = { [weak window] in preview.isEditing || window?.attachedSheet != nil }
        window.onHide = {
            preview.dismiss()
            model.panelDidHide()
        }
        panel = window
        // Reset only the synthetic host's geometry. The product defaults domain is never opened.
        if options.gallery || !options.scene.detailedPanel { window.resetHistorySize() }
        layout = window.observeLayout(of: model)
        if options.scene.detailedPanel {
            if !options.gallery {
                window.setContentSize(NSSize(width: 860, height: 630), anchoredTopLeft: false)
            }
            if options.scene.opensEditor && !options.masked && !options.locked, let first = target {
                // HistoryPanelView binds its controller on appearance, then publishes the loaded rows.
                initialEdit = model.$rows
                    .first(where: { rows in rows.contains { $0.id == first } })
                    .receive(on: RunLoop.main)
                    .sink { [weak model] _ in
                        guard let model, !model.isPanelHidden, !model.isLocked, !model.isMaskedForRecording,
                              model.rows.contains(where: { $0.id == first }) else { return }
                        model.select(first)
                        model.editItem(rowID: first)
                    }
            }
        } else if options.scene == .peek && !options.gallery {
            window.setContentSize(NSSize(width: 520, height: 670), anchoredTopLeft: false)
        } else if options.scene == .resize && options.after {
            window.setContentSize(NSSize(width: 840, height: 620), anchoredTopLeft: false)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.show()
        if options.recordsOpenMenus { menuRecording = MenuRecordingFixture(model: model) }
        if let filterID {
            guard model.requestLibraryFilter(filterID) else { throw FixtureConfiguration.Failure.inconsistentSeed }
        } else if libraryPreview != nil {
            model.requestTransformMenu(using: preview)
        }
        if let comparison = options.comparison {
            // The mounted panel reloads after the fixture's initial sizing read. Select
            // against its displayed result and require that exact item to remain current.
            guard Guest.isEnabled, let target else { throw FixtureConfiguration.Failure.inconsistentSeed }
            let row = try await comparisonRow(target, in: window, model: model, comparison: comparison)
            // Set scenes link their movie, as the design does.
            let linkedMovie = options.design && comparison.activity != nil && row.primaryType == .video
            guard row.isProxy == (comparison.usesReferences || linkedMovie),
                  options.scene != .editableFile || row.primaryType == .file else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
            let valid: Bool = switch comparison {
            case .allProxies, .filterProxies, .stripProxies: row.primaryType == .image && row.isAvailable
            case .inBin, .stripStatus: row.primaryType == .file && row.fileAvailability == .inBin
            case .deleted: row.primaryType == .image && row.fileAvailability == .deleted
            case .unavailable: row.primaryType == .file && row.fileAvailability == .unavailable
            case .plainFile, .document: row.primaryType == .file
            case .secret: row.isProtected && row.primaryType == .credential
            case .personal: row.primaryType == .personalInfo
            case .mixed: row.primaryType == .image && row.hasPlainText
            case .photo: row.primaryType == .image && !row.hasPlainText
            case .manualCopy: row.primaryType == .text && !model.pastes
            case .json, .yaml, .xml: row.primaryType == .data
            case .swift, .python, .html, .third: row.primaryType == .code
            case .stripPeek: model.peekedID == target && row.primaryType == .image &&
                row.hasPlainText != options.design
            case .later: row.primaryType == .link
            case .fourth: row.primaryType == .data
            case .oneRow: row.primaryType == .text
            case .setBasic, .setCode, .setAI, .setDocs, .setWriting,
                 .setData, .setDesign, .setVideo, .setAudio, .setMedia:
                if let example = comparison.activity {
                    model.settings.activitySelections.filters == example.name &&
                    model.settings.activitySelections.transforms == example.name &&
                    model.activeFilter == CategoryFilter(rawValue: example.filter) && row.primaryType == example.type
                } else { false }
            }
            guard valid else {
                print("CN_FIXTURE_MISMATCH subject")
                fflush(stdout)
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
            // The design shows the later items from the tenth card on. The strip scrolls there itself: coming
            // back from the last card leaves the selected one at the leading edge.
            if options.design && comparison == .later, let last = model.rows.last?.id {
                model.select(last)
                try await Task.sleep(for: .milliseconds(500))
                model.select(target)
                try await Task.sleep(for: .milliseconds(500))
            }
            print("CN_SAMPLE " + comparison.rawValue + " verified")
            fflush(stdout)
            if let steps = options.steps { Task { await FixtureSteps.run(steps) } }
        }
        if options.scene == .linkPreview, options.after, !options.masked, !options.locked,
           let target, model.selectedID == target {
            model.openLinkRow(id: target)
        }
    }

    private func comparisonRow(_ target: UUID, in window: PanelWindow, model: HistoryPanelViewModel,
                               comparison: FixtureConfiguration.Comparison) async throws -> HistoryRow {
        var selected = false
        var stable = 0
        var state = "window"
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            guard window.isVisible, !model.isPanelHidden else {
                stable = 0
                state = "window"
                continue
            }
            guard model.hasCurrentResults, let row = model.rows.first(where: { $0.id == target }) else {
                stable = 0
                state = model.hasCurrentResults ? "row" : "loading"
                continue
            }
            if !selected {
                model.select(target)
                if comparison == .stripPeek && model.peekedID != target { model.togglePeek() }
                selected = true
                continue
            }
            guard model.selectedID == target else {
                state = "selection"
                break
            }
            stable += 1
            if stable >= 5 { return row }
        }
        print("CN_FIXTURE_MISMATCH " + state)
        fflush(stdout)
        throw FixtureConfiguration.Failure.inconsistentSeed
    }
}

guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else { exit(EXIT_FAILURE) }
let app = NSApplication.shared
let delegate = FixtureDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
#else
exit(EXIT_FAILURE)
#endif
