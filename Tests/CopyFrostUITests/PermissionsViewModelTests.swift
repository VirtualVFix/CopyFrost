// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// ui-13 (Settings ▸ Permissions). The headless contract: `PermissionsViewModel` re-reads the live
/// permission probes (all injected as fakes here, no live OS), builds four grouped row sets, owns the
/// deep-link URLs + the one-time Accessibility request, and emits two metadata-only `AppLog` lines
/// (a deep-link open, a detected grant/revoke). The render, the system prompt, and a live grant are
/// the user's live pass; this pins every pure decision. Metadata only: no test surfaces clipboard
/// content, because none ever reaches a row.
@MainActor
final class PermissionsViewModelTests: XCTestCase {

    /// Thread-safe recording spy for the `@Sendable` `AppLogging` seam, so the logging tests can
    /// assert the SHAPE of a permissions line and prove no clipboard content leaked.
    final class PermissionsLogSpy: AppLogging, @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [LogEntry] = []
        func log(_ level: LogLevel, category: String, _ message: String) {
            lock.lock(); defer { lock.unlock() }
            storage.append(LogEntry(timestamp: Date(), level: level, category: category, source: .app, message: message))
        }
        var entries: [LogEntry] {
            lock.lock(); defer { lock.unlock() }
            return storage
        }
        var messages: [String] { entries.map(\.message) }
    }

    private func makeVM(
        accessibility: @escaping () -> Bool = { false },
        clipboard: @escaping () -> PasteboardAccess = { .unknown },
        loginItem: @escaping () -> Bool = { false },
        folders: @escaping () -> [WatchedFolderHealth] = { [] },
        settings: @escaping () -> AppSettings = { .default },
        requestPrompt: @escaping () -> Bool = { false },
        openURL: @escaping (URL) -> Void = { _ in },
        log: AppLogging = NoopAppLog()
    ) -> PermissionsViewModel {
        PermissionsViewModel(
            accessibilityGranted: accessibility,
            clipboardAccess: clipboard,
            loginItemEnabled: loginItem,
            folderStatuses: folders,
            settingsSnapshot: settings,
            requestAccessibilityPrompt: requestPrompt,
            openURL: openURL,
            log: log
        )
    }

    private func section(_ vm: PermissionsViewModel, _ group: PermissionGroup) -> PermissionGroupSection? {
        vm.sections.first { $0.group == group }
    }

    func testCopiedImagesAndVideosAreTwoFixedRowsWhateverIsOn() {
        for (images, videos) in [(true, false), (false, true), (true, true), (false, false)] {
            var profile = AppSettings.default
            profile.captureClipboardImages = images
            profile.captureVideo = videos
            let vm = makeVM(settings: { profile })
            vm.onAppear()
            XCTAssertEqual(row(vm, .captureImages)?.title, "Save copied images")
            XCTAssertEqual(row(vm, .captureImages)?.detail, "Includes screenshots copied to the clipboard.")
            XCTAssertEqual(row(vm, .captureVideos)?.title, "Save copied videos")
            XCTAssertEqual(row(vm, .captureVideos)?.detail, "Includes screen recordings copied to the clipboard.")
        }
    }

    #if COPYFROST_AUTO_PASTE
    func testDeliverySwitchIsNamedForTheActiveApp() {
        let vm = makeVM()
        vm.onAppear()
        XCTAssertEqual(row(vm, .autoPaste)?.title, "Paste into active app")
    }
    #endif

    private var pasteOn: AppSettings {
        var settings = AppSettings.default
        settings.autoPasteEnabled = true
        return settings
    }

    private func row(_ vm: PermissionsViewModel, _ id: PermissionRowID) -> PermissionRow? {
        vm.sections.flatMap(\.rows).first { $0.id == id }
    }

    // MARK: - Permission groups

    func testAppManagedGroupRows() {
        let vm = makeVM()
        vm.onAppear()
        let paste: [PermissionRowID] = AppSettings.offersAutoPaste ? [.autoPaste] : []
        XCTAssertEqual(
            section(vm, .appManaged)?.rows.map(\.id),
            [.launchAtLogin] + paste + [.captureImages, .captureVideos, .watchFolders, .touchIDReveal, .ignoredApps]
        )
    }

    func testLoginSwitchLabelsOnlyAnApprovalMacOSStillNeeds() {
        XCTAssertNil(PermissionsTab.launchWarning(.on))
        XCTAssertNil(PermissionsTab.launchWarning(.off))
        XCTAssertEqual(PermissionsTab.launchWarning(.attention), "Needs attention")
    }

    func testWatchedFoldersLabelOnlyAFolderThatNeedsAttention() {
        XCTAssertNil(PermissionsTab.folderBadge(.on))
        XCTAssertNil(PermissionsTab.folderBadge(.off))
        XCTAssertEqual(PermissionsTab.folderBadge(.attention), .attention)
    }

    func testSandboxReadsUnverifiedOnlyWhenTheEntitlementCannotBeVerified() {
        XCTAssertNil(PermissionsViewModel.sandboxBadge(verified: true))
        XCTAssertEqual(PermissionsViewModel.sandboxBadge(verified: false), "Unverified")
        let vm = makeVM()
        vm.onAppear()
        let sandbox = row(vm, .sandbox)
        XCTAssertEqual(sandbox?.badge == nil, sandbox?.detail == PermissionsViewModel.sandboxDetail(verified: true))
    }

    func testEncryptionRowNamesWhatStaysReadable() {
        let vm = makeVM()
        vm.onAppear()
        XCTAssertEqual(row(vm, .encryption)?.title, "History encryption")
        XCTAssertEqual(row(vm, .encryption)?.systemImage, "lock")
        XCTAssertEqual(row(vm, .encryption)?.detail,
                       "Contents are encrypted on this Mac. Some metadata remains readable.")
    }

    func testSystemManagedGroupRows() {
        let vm = makeVM()
        vm.onAppear()
        XCTAssertEqual(section(vm, .systemManaged)?.rows.map(\.id),
                       AppSettings.offersAutoPaste ? [.accessibility, .clipboard] : [.clipboard])
    }

    func testAlwaysOnExcludesRecordingMaskAndCaptureGuarantees() {
        var settings = AppSettings.default
        settings.maskWhileRecording = false
        let vm = makeVM(settings: { settings })
        vm.onAppear()
        let rows = section(vm, .alwaysOn)?.rows ?? []
        XCTAssertEqual(rows.map(\.id), [.sandbox, .encryption])
        XCTAssertTrue(rows.allSatisfy { $0.status == .info }, "always-on rows are informational")
        XCTAssertTrue(rows.allSatisfy { $0.control == .readOnly }, "always-on rows have no control")
    }

    func testPermissionsOmitUnavailableSyncEvenWithLegacyOptIn() {
        var settings = AppSettings.default
        settings.syncEnabled = true
        let vm = makeVM(settings: { settings })
        vm.onAppear()
        XCTAssertNotNil(row(vm, .clipboard))
        XCTAssertNil(row(vm, .iCloudSync))
    }

    // MARK: - 5-6. System-managed status maps (security: OS truth, never optimism)

    #if COPYFROST_AUTO_PASTE
    func testAccessibilityStatusFromProbe() {
        for paste in [false, true] {
            var settings = AppSettings.default
            settings.autoPasteEnabled = paste
            let granted = makeVM(accessibility: { true }, settings: { settings })
            granted.onAppear()
            XCTAssertEqual(row(granted, .accessibility)?.status, .on, "a grant reads as on, paste \(paste)")
            XCTAssertEqual(row(granted, .accessibility)?.control, .requestAndSystemSettings)
            XCTAssertEqual(row(granted, .accessibility)?.canRequest, false)
        }
    }

    func testAMissingGrantNeedsAttentionOnlyWhilePasteIsOn() {
        let on = makeVM(settings: { self.pasteOn })
        on.onAppear()
        XCTAssertEqual(row(on, .accessibility)?.status, .attention)
        XCTAssertEqual(row(on, .accessibility)?.badge, "Not granted")
        XCTAssertEqual(row(on, .accessibility)?.canRequest, true)

        let off = makeVM()
        off.onAppear()
        XCTAssertEqual(row(off, .accessibility)?.status, .notNeeded)
        XCTAssertNil(row(off, .accessibility)?.badge)
        XCTAssertEqual(row(off, .accessibility)?.canRequest, false)
    }

    func testTheAccessibilityDetailFollowsTheSwitch() {
        let on = "Lets CopyFrost press ⌘V in the app you used last. Until you allow it, press ⌘V yourself."
        let off = "Only Paste into active app needs it. macOS asks when you turn that on."
        XCTAssertEqual(PermissionsViewModel.accessibilityDetail(pastes: true), on)
        XCTAssertEqual(PermissionsViewModel.accessibilityDetail(pastes: false), off)
        let vm = makeVM()
        vm.onAppear()
        for (settings, detail) in [(AppSettings.default, off), (pasteOn, on)] {
            let rows = vm.sections(for: settings).flatMap(\.rows)
            XCTAssertEqual(rows.first { $0.id == .accessibility }?.detail, detail)
        }
    }

    func testSectionsForGivenSettingsDoNotWaitForTheSnapshot() {
        let vm = makeVM()
        vm.onAppear()
        let status = { (settings: AppSettings) -> PermissionStatus? in
            vm.sections(for: settings).flatMap(\.rows).first { $0.id == .accessibility }?.status
        }
        XCTAssertEqual(status(pasteOn), .attention)
        XCTAssertEqual(status(.default), .notNeeded)
        XCTAssertEqual(row(vm, .accessibility)?.status, .notNeeded, "sections still reads the snapshot")
    }

    func testThePasteRowSaysItIsOffByDefault() {
        let vm = makeVM()
        vm.onAppear()
        XCTAssertEqual(row(vm, .autoPaste)?.detail, "Off by default. CopyFrost presses ⌘V for you and needs "
                       + "Accessibility. Choose which rows paste on click in View.")
    }
    #endif

    func testUndecidedAndBlockedClipboardSayThatNothingIsRead() {
        for (access, detail) in [
            (PasteboardAccess.allow, "Capture checks the system decision before reading a new copy."),
            (.ask, "macOS is set to ask, so CopyFrost reads nothing. Choose Allow in System Settings to save new copies."),
            (.deny, "Reading the clipboard is turned off in System Settings.")
        ] {
            let vm = makeVM(clipboard: { access })
            vm.onAppear()
            XCTAssertEqual(row(vm, .clipboard)?.detail, detail)
        }
    }

    func testClipboardStatusMapsEachPasteboardAccess() {
        for (access, expected) in [(PasteboardAccess.allow, PermissionStatus.on),
                                   (.ask, .ask),
                                   (.deny, .blocked),
                                   (.systemDefault, .ask),
                                   (.unknown, .unavailable)] {
            let vm = makeVM(clipboard: { access })
            vm.onAppear()
            XCTAssertEqual(row(vm, .clipboard)?.status, expected, "\(access) should map to \(expected)")
        }
        // The pre-15.4 / unavailable case is rendered honestly as "Managed by macOS 15.4+", NEVER as
        // a denial: a wrong "denied" misleads the user about their own clipboard.
        let unavailable = makeVM(clipboard: { .unknown })
        unavailable.onAppear()
        let detail = row(unavailable, .clipboard)?.detail ?? ""
        XCTAssertTrue(detail.contains("Managed by macOS 15.4+"), "unknown reads as managed-by-OS")
        XCTAssertFalse(detail.localizedCaseInsensitiveContains("denied"), "never label the unknown state denied")
    }

    // fix-12: .default (no per-app choice recorded yet) renders as .ask on the pip (same
    // undecided look as a genuine .ask), but with its own distinct detail/log text so the row
    // never claims macOS is actively prompting when it hasn't decided to yet.
    func testSystemDefaultDetailAndLogPhrase() {
        let vm = makeVM(clipboard: { .systemDefault })
        vm.onAppear()
        XCTAssertEqual(row(vm, .clipboard)?.detail,
                       "No choice yet. macOS may ask when CopyFrost first reads the clipboard.")
        XCTAssertEqual(PermissionsViewModel.clipboardLogPhrase(.systemDefault), "not set (system default)")
    }

    // MARK: - 7. Launch-at-login reads OS state, not the stored flag (security: honesty)

    func testLoginItemStatusReflectsOSStateNotFlag() {
        var off = AppSettings.default
        off.launchAtLogin = false
        let vm = makeVM(loginItem: { true }, settings: { off })
        vm.onAppear()
        XCTAssertEqual(row(vm, .launchAtLogin)?.status, .on,
                       "the row reads the live login-item OS state, not settings.launchAtLogin")
    }

    /// The drift the pane exists to expose: the user asked for launch-at-login (the flag/toggle is on)
    /// but the OS no longer has the login item (e.g. removed in System Settings while the app ran). The
    /// row must NOT silently read "on" off the flag; it surfaces attention so the mismatch is visible.
    /// Drives loginItemOn and settings.launchAtLogin apart in the opposite direction from the test above.
    func testLaunchAtLoginDriftShowsAttention() {
        var on = AppSettings.default
        on.launchAtLogin = true
        let vm = makeVM(loginItem: { false }, settings: { on })
        vm.onAppear()
        XCTAssertEqual(row(vm, .launchAtLogin)?.status, .attention,
                       "flag on but OS login item missing is drift, surfaced as attention not a false 'on'")
    }

    /// The other app-managed toggles mirror their settings field 1:1, so the toggle IS their state and a
    /// status pip would be redundant data the UI doesn't independently verify. Only launch-at-login keeps
    /// a live status (its OS login-item read can diverge from the flag). Pins that the pure-mirror rows
    /// carry no computed-but-meaningless status.
    func testPureMirrorToggleRowsHaveNoLiveStatus() {
        let vm = makeVM(loginItem: { true })
        vm.onAppear()
        for id in [PermissionRowID.autoPaste, .captureImages, .captureVideos, .touchIDReveal] {
            XCTAssertNil(row(vm, id)?.status, "\(id) mirrors its settings field; no independent status pip")
        }
        XCTAssertNotNil(row(vm, .launchAtLogin)?.status, "launch-at-login keeps its live OS status")
    }

    // MARK: - 8. Watched-folder health summary

    func testEnabledFolderWatchNeedsConfiguredAccessibleFolders() {
        var settings = AppSettings.default
        settings.screenshotAutoCaptureEnabled = true
        let folder = WatchedFolder(displayName: "Synthetic", bookmarkData: Data([1]))
        let absent = makeVM(settings: { settings })
        absent.onAppear()
        XCTAssertEqual(row(absent, .watchFolders)?.status, .attention)
        settings.watchedFolders = [folder]
        for granted in [false, true] {
            let vm = makeVM(folders: { [WatchedFolderHealth(displayName: "Synthetic", isAccessible: granted)] },
                            settings: { settings })
            vm.onAppear()
            XCTAssertEqual(row(vm, .watchFolders)?.status, granted ? .on : .attention)
        }
        // A second switched-on list without a folder still needs one.
        settings.watchFolderVideos = true
        let half = makeVM(folders: { [WatchedFolderHealth(displayName: "Synthetic", isAccessible: true)] },
                          settings: { settings })
        half.onAppear()
        XCTAssertEqual(row(half, .watchFolders)?.status, .attention)
    }

    func testWatchedFolderRowCountsBothListsAndSaysWhichSwitchIsOff() {
        let folder = WatchedFolder(displayName: "Synthetic", bookmarkData: Data([1]))
        var settings = AppSettings.default
        XCTAssertEqual(settings.watchedFoldersDetail, "Images · 0 selected, off / Videos · 0 selected, off")
        settings.addWatchedFolder(folder, for: .images)
        settings.addWatchedFolder(WatchedFolder(displayName: "Other", bookmarkData: Data([2])), for: .images)
        settings.addWatchedFolder(folder, for: .videos)
        XCTAssertEqual(settings.watchedFoldersDetail, "Images · 2 selected / Videos · 1 selected")
        settings.watchFolderVideos = false
        for (needing, note) in [(0, ""), (1, ". Access needed for 1 folder."), (2, ". Access needed for 2 folders.")] {
            let vm = makeVM(folders: {
                (0..<2).map { WatchedFolderHealth(displayName: "Synthetic", isAccessible: $0 >= needing) }
            }, settings: { settings })
            vm.onAppear()
            XCTAssertEqual(row(vm, .watchFolders)?.detail, "Images · 2 selected / Videos · 1 selected, off" + note)
        }
    }

    func testNoSwitchOnReadsOffWithoutAnAccessWarning() {
        let vm = makeVM()
        vm.onAppear()
        XCTAssertEqual(row(vm, .watchFolders)?.status, .off)
        XCTAssertNil(FolderAccessSummary(total: 2, needingAccess: 0).accessNote)
    }

    func testSandboxInformationDoesNotAssumeTheInstalledProcessIsSandboxed() {
        let vm = makeVM()
        vm.onAppear()
        XCTAssertEqual(row(vm, .sandbox)?.title, "App Sandbox")
        XCTAssertNotEqual(PermissionGroup.alwaysOn.title, "Always on")
        XCTAssertTrue(PermissionsViewModel.sandboxDetail(verified: true).contains("has the App Sandbox entitlement"))
        XCTAssertTrue(PermissionsViewModel.sandboxDetail(verified: false).contains("could not be verified"))
    }

    func testWatchedFolderHealthSummary() {
        let vm = makeVM(folders: {
            [WatchedFolderHealth(displayName: "Desktop", isAccessible: true),
             WatchedFolderHealth(displayName: "Downloads", isAccessible: false)]
        })
        vm.onAppear()
        XCTAssertEqual(row(vm, .watchFolders)?.control,
                       .folderHealth(FolderAccessSummary(total: 2, needingAccess: 1)))
    }

    // MARK: - 9-10. Deep-link targets

    #if COPYFROST_AUTO_PASTE
    func testAccessibilityDeepLinkTarget() {
        let vm = makeVM()
        vm.onAppear()
        XCTAssertEqual(row(vm, .accessibility)?.systemSettingsURL,
                       "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }
    #endif

    func testClipboardDeepLinkTarget() {
        let vm = makeVM()
        vm.onAppear()
        let urlString = row(vm, .clipboard)?.systemSettingsURL
        XCTAssertEqual(urlString, PermissionsViewModel.privacyRootURL)
        XCTAssertNotNil(urlString)
        XCTAssertNotNil(URL(string: urlString ?? ""), "the shipped clipboard deep-link must parse")
    }

    // MARK: - 11. Refresh recomputes statuses

    #if COPYFROST_AUTO_PASTE
    func testRefreshRecomputesStatuses() {
        var granted = false
        let vm = makeVM(accessibility: { granted }, settings: { self.pasteOn })
        vm.onAppear()
        XCTAssertEqual(row(vm, .accessibility)?.status, .attention)
        granted = true
        vm.refresh()
        XCTAssertEqual(row(vm, .accessibility)?.status, .on)
    }
    #endif

    // MARK: - 12. The first read is the baseline, never a detected change (security)

    func testFirstRefreshLogsNoDetectedChange() {
        let spy = PermissionsLogSpy()
        let vm = makeVM(accessibility: { true }, clipboard: { .deny }, log: spy)
        vm.onAppear()
        XCTAssertTrue(spy.messages.isEmpty, "the first read seeds the baseline and logs no change")
    }

    // MARK: - 13-15. A detected change logs exactly once, metadata only (security)

    func testDetectedGrantLogsOnceMetadataOnly() {
        var granted = false
        let spy = PermissionsLogSpy()
        let vm = makeVM(accessibility: { granted }, log: spy)
        vm.onAppear()       // baseline: not granted
        granted = true
        vm.refresh()        // detect the grant
        XCTAssertEqual(spy.entries.count, 1)
        let entry = spy.entries.first
        XCTAssertEqual(entry?.level, .info)
        XCTAssertEqual(entry?.category, "permissions")
        XCTAssertEqual(entry?.message, "Accessibility permission granted")
        XCTAssertFalse(entry?.message.contains("/") ?? true, "no path, no content in the line")
    }

    func testDetectedRevokeLogs() {
        var granted = true
        let spy = PermissionsLogSpy()
        let vm = makeVM(accessibility: { granted }, log: spy)
        vm.onAppear()
        granted = false
        vm.refresh()
        XCTAssertEqual(spy.messages, ["Accessibility permission revoked"])
    }

    func testClipboardAccessChangeLogs() {
        var access = PasteboardAccess.ask
        let spy = PermissionsLogSpy()
        let vm = makeVM(clipboard: { access }, log: spy)
        vm.onAppear()
        access = .deny
        vm.refresh()
        XCTAssertEqual(spy.messages, ["Clipboard access set to never allow"])
    }

    // MARK: - 16. Opening a deep-link opens the URL and logs once, metadata only (security)

    #if COPYFROST_AUTO_PASTE
    func testOpenSystemSettingsOpensURLAndLogs() {
        var opened: [URL] = []
        let spy = PermissionsLogSpy()
        let vm = makeVM(openURL: { opened.append($0) }, log: spy)
        vm.onAppear()
        guard let accessibilityRow = row(vm, .accessibility) else { return XCTFail("no accessibility row") }
        vm.openSystemSettings(for: accessibilityRow)
        XCTAssertEqual(opened.map(\.absoluteString),
                       ["x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"])
        XCTAssertEqual(spy.messages, ["Opened System Settings: Accessibility"])
    }
    #endif

    // MARK: - 17. Request triggers the prompt, then re-reads status

    #if COPYFROST_AUTO_PASTE
    func testRequestAccessibilityCallsPromptThenRefreshes() {
        var promptCalls = 0
        var granted = false
        let vm = makeVM(accessibility: { granted }, settings: { self.pasteOn }, requestPrompt: {
            promptCalls += 1; granted = true; return true
        })
        vm.onAppear()
        XCTAssertEqual(row(vm, .accessibility)?.status, .attention)
        vm.requestAccessibility()
        XCTAssertEqual(promptCalls, 1)
        XCTAssertEqual(row(vm, .accessibility)?.status, .on, "status re-reads after the prompt")
    }
    #endif

    // MARK: - 18. Ignored-apps count from settings (metadata only, never the bundle ids)

    func testIgnoredAppsCountFromSettings() {
        var settings = AppSettings.default
        settings.deniedBundleIDs = ["a.b.c", "d.e.f", "g.h.i"]
        let vm = makeVM(settings: { settings })
        vm.onAppear()
        XCTAssertEqual(row(vm, .ignoredApps)?.control, .ignoreCount(3))
    }

    func testIgnoredAppsAreCountedByNameNotByIdentifier() {
        let vm = makeVM(settings: { .default })
        vm.onAppear()
        XCTAssertEqual(row(vm, .ignoredApps)?.control, .ignoreCount(7))
    }

    // MARK: - 19. No row carries clipboard content; no new persisted setting (security guard)

    func testNoRowCarriesClipboardContentAndNoNewSettingsField() {
        // Sentinels in the only two settings-derived inputs that COULD leak a string: a denied bundle
        // id and a watched-folder display name. The pane must surface counts/health, never the names.
        var settings = AppSettings.default
        settings.deniedBundleIDs = ["com.secret.app.SHOULD_NOT_APPEAR"]
        let vm = makeVM(
            folders: { [WatchedFolderHealth(displayName: "SHOULD_NOT_APPEAR_FOLDER", isAccessible: false)] },
            settings: { settings }
        )
        vm.onAppear()
        for r in vm.sections.flatMap(\.rows) {
            let fields = [r.title, r.detail, r.logName, r.systemSettingsURL ?? ""].joined(separator: " ")
            XCTAssertFalse(fields.contains("SHOULD_NOT_APPEAR"),
                           "row \(r.id) leaked a settings-derived string into a label")
        }
        // The ignore row exposes the COUNT only.
        XCTAssertEqual(row(vm, .ignoredApps)?.control, .ignoreCount(1))

        // The pane adds no new persisted field: AppSettings still decodes from an empty blob
        // (back-compat), so nothing the pane reads became a required key.
        XCTAssertNoThrow(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)))
    }
}
#endif
