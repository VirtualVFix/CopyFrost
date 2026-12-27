// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import Foundation
import Security
import SwiftUI
import AppKit
import CopyFrostCore

extension AppSettings {
    /// "Images · 2 selected / Videos · 0 selected, off": every list's size, and which switch is off.
    var watchedFoldersDetail: String {
        WatchedMedia.allCases.map { media -> String in
            let name = media == .images ? String(localized: "Images") : String(localized: "Videos")
            let count = folders(for: media).count
            let selected = watchesFolders(for: media) ? String(localized: "\(count) selected") : String(localized: "\(count) selected, off")
            return "\(name) · \(selected)"
        }.joined(separator: " / ")
    }
}

// MARK: - Row model (pure data the view renders)

/// Who controls the grant for the rows in this group. The split is the load-bearing honesty: the app
/// can only flip an `.appManaged` capability; `.systemManaged` is the OS's to grant and the UI just
/// reflects + deep-links it; `.alwaysOn` / `.notInUse` are read-only transparency.
public enum PermissionGroup: Int, CaseIterable, Identifiable, Sendable {
    case appManaged, systemManaged, alwaysOn, notInUse
    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .appManaged:    return String(localized: "Managed by CopyFrost")
        case .systemManaged: return String(localized: "Managed by macOS")
        case .alwaysOn:      return String(localized: "App protections")
        case .notInUse:      return String(localized: "Not in use yet")
        }
    }
}

public enum PermissionRowID: String, Sendable {
    case launchAtLogin, autoPaste, captureImages, captureVideos, watchFolders, touchIDReveal, ignoredApps   // app-managed
    case accessibility, clipboard                                                            // system-managed
    case sandbox, encryption, recordingMask                                                  // always-on
    case iCloudSync                                                                          // not-in-use
}

/// What the row's status pip says. `.unavailable` is the honest pre-15.4 clipboard state ("Managed by
/// macOS 15.4+"), NEVER rendered as denied. `.info` is an always-on / not-in-use row.
///
/// `.notNeeded` is a system grant that nothing switched on uses.
public enum PermissionStatus: Equatable, Sendable { case on, off, attention, ask, blocked, unavailable, notNeeded, info }

public enum PermissionControl: Equatable, Sendable {
    case toggle                              // app-managed; the view binds $settings.<field> by row id
    case systemSettings                      // Open System Settings deep-link only
    case requestAndSystemSettings            // Accessibility: Request… + Open System Settings
    case folderHealth(FolderAccessSummary)   // summary + Re-grant + Manage…
    case ignoreCount(Int)                    // count + Edit…
    case readOnly                            // always-on / not-in-use
}

public struct PermissionRow: Identifiable, Equatable, Sendable {
    public let id: PermissionRowID
    public let group: PermissionGroup
    public let title: String
    public let detail: String                 // one-line "why", metadata only
    // nil means "no independent status pip": a pure-mirror toggle whose state IS its bound setting, so a
    // pip would be redundant data the pane doesn't separately verify. A non-nil status is a live read
    // (OS truth, folder health, the login-item state) the pip is meant to surface.
    public let status: PermissionStatus?
    public let control: PermissionControl
    public let systemImage: String
    public let systemSettingsURL: String?     // the deep-link for system rows, nil otherwise
    public let logName: String                // metadata-only name for the "Opened System Settings: X" line
    var badge: String? = nil                  // replaces a read-only row's icon or the usual status word

    /// Asking makes sense only for a missing grant that something needs.
    var canRequest: Bool { status == .attention }
}

public struct PermissionGroupSection: Identifiable, Equatable, Sendable {
    public let group: PermissionGroup
    public let rows: [PermissionRow]
    public var id: Int { group.rawValue }
}

public struct WatchedFolderHealth: Equatable, Sendable {
    public let displayName: String
    public let isAccessible: Bool
    public init(displayName: String, isAccessible: Bool) {
        self.displayName = displayName
        self.isAccessible = isAccessible
    }
}

public struct FolderAccessSummary: Equatable, Sendable {
    public let total: Int
    public let needingAccess: Int
    public static let empty = FolderAccessSummary(total: 0, needingAccess: 0)

    /// Nil while every folder of a switched-on list can be read.
    var accessNote: String? {
        guard needingAccess > 0 else { return nil }
        return needingAccess == 1 ? String(localized: "Access needed for 1 folder.") : String(localized: "Access needed for \(needingAccess) folders.")
    }

    public init(from statuses: [WatchedFolderHealth]) {
        total = statuses.count
        needingAccess = statuses.filter { !$0.isAccessible }.count
    }
    public init(total: Int, needingAccess: Int) {
        self.total = total
        self.needingAccess = needingAccess
    }
}

// MARK: - View model (the headless seam, mirrors LogsViewModel)

@MainActor
public final class PermissionsViewModel: ObservableObject {
    // Live, re-read on appear / app re-activation. Never persisted (the OS owns these).
    @Published public private(set) var accessibility = false
    @Published public private(set) var clipboard: PasteboardAccess = .unknown
    @Published public private(set) var loginItemOn = false
    @Published public private(set) var folderSummary: FolderAccessSummary = .empty

    private let accessibilityGranted: () -> Bool
    private let clipboardAccess: () -> PasteboardAccess
    private let loginItemEnabled: () -> Bool
    private let folderStatuses: () -> [WatchedFolderHealth]
    private let settingsSnapshot: () -> AppSettings
    private let requestAccessibilityPrompt: () -> Bool
    private let openURL: (URL) -> Void
    private let log: AppLogging

    private var hasReadOnce = false

    public init(
        accessibilityGranted: @escaping () -> Bool = { AccessibilityPermission.isGranted },
        clipboardAccess: @escaping () -> PasteboardAccess = { PermissionsViewModel.systemClipboardAccess() },
        loginItemEnabled: @escaping () -> Bool = { false },
        folderStatuses: @escaping () -> [WatchedFolderHealth] = { [] },
        settingsSnapshot: @escaping () -> AppSettings = { .default },
        requestAccessibilityPrompt: @escaping () -> Bool = { AccessibilityPermission.request() },
        openURL: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) },
        log: AppLogging = NoopAppLog()
    ) {
        self.accessibilityGranted = accessibilityGranted
        self.clipboardAccess = clipboardAccess
        self.loginItemEnabled = loginItemEnabled
        self.folderStatuses = folderStatuses
        self.settingsSnapshot = settingsSnapshot
        self.requestAccessibilityPrompt = requestAccessibilityPrompt
        self.openURL = openURL
        self.log = log
    }

    public func onAppear() { refresh() }

    public func refresh() {
        let newAccessibility = accessibilityGranted()
        let newClipboard = clipboardAccess()
        // The first read seeds the baseline, so it never logs a "change"; only a value that DIFFERS
        // from the prior read logs, exactly once. A spurious "granted"/"denied" on every open would
        // both spam the log and lie about a transition that didn't happen.
        if hasReadOnce {
            if newAccessibility != accessibility {
                log.info("permissions", newAccessibility
                         ? "Accessibility permission granted" : "Accessibility permission revoked")
            }
            if newClipboard != clipboard {
                log.info("permissions", "Clipboard access \(Self.clipboardLogPhrase(newClipboard))")
            }
        }
        accessibility = newAccessibility
        clipboard = newClipboard
        loginItemOn = loginItemEnabled()
        folderSummary = FolderAccessSummary(from: folderStatuses())
        hasReadOnce = true
    }

    public func requestAccessibility() {
        _ = requestAccessibilityPrompt()
        refresh()
    }

    func reviewScreenRecording() {
        openSystemSettings(Self.screenRecordingURL, name: "Screen Recording")
    }

    public func openSystemSettings(for row: PermissionRow) {
        openSystemSettings(row.systemSettingsURL ?? Self.privacyRootURL, name: row.logName)
    }

    private func openSystemSettings(_ urlString: String, name: String) {
        guard let url = URL(string: urlString) else { return }
        openURL(url)
        log.info("permissions", "Opened System Settings: \(name)")   // metadata only
    }

    /// The grouped row sets the view renders. Pure given the published statuses + the settings
    /// snapshot, so it unit-tests with injected fakes and no view.
    public var sections: [PermissionGroupSection] { sections(for: settingsSnapshot()) }

    /// The page passes the settings it shows, which can be a moment newer than the snapshot.
    func sections(for settings: AppSettings) -> [PermissionGroupSection] {
        Self.buildSections(accessibility: accessibility, clipboard: clipboard, loginItemOn: loginItemOn,
                           folderSummary: folderSummary, settings: settings)
    }

    // The 15.4 gate is confined to this default, so the VM body never touches AppKit version checks.
    public static func systemClipboardAccess() -> PasteboardAccess {
        if #available(macOS 15.4, *) { return PasteboardAccess(NSPasteboard.general.accessBehavior) }
        return .unknown
    }

    // MARK: - Deep-link URLs

    public static let accessibilityURL = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    public static let privacyRootURL   = "x-apple.systempreferences:com.apple.preference.security?Privacy"
    public static let clipboardURL = privacyRootURL
    public static let screenRecordingURL = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"

    // MARK: - Pure builders (unit-tested with no window or live OS)

    /// Assemble the grouped row sets from the current statuses + settings snapshot. Pure: every
    /// row's status and control derive from the arguments, so the whole row surface is testable with
    /// injected fakes. Group order is fixed.
    static func buildSections(
        accessibility: Bool, clipboard: PasteboardAccess, loginItemOn: Bool,
        folderSummary: FolderAccessSummary, settings: AppSettings
    ) -> [PermissionGroupSection] {
        [
            PermissionGroupSection(group: .systemManaged, rows: systemManagedRows(
                accessibility: accessibility, pastes: settings.autoPasteEnabled, clipboard: clipboard)),
            PermissionGroupSection(group: .appManaged, rows: appManagedRows(
                loginItemOn: loginItemOn, folderSummary: folderSummary, settings: settings)),
            PermissionGroupSection(group: .alwaysOn, rows: alwaysOnRows()),
        ]
    }

    /// App-managed: launch-at-login carries a LIVE status (the OS login-item read, which can diverge from
    /// the stored flag); the other toggles are pure mirrors of their bound setting, so they carry no
    /// status (the toggle IS their state) and the view shows no redundant pip for them.
    private static func appManagedRows(
        loginItemOn: Bool, folderSummary: FolderAccessSummary, settings: AppSettings
    ) -> [PermissionRow] {
        var rows = [
            PermissionRow(id: .launchAtLogin, group: .appManaged, title: String(localized: "Launch at login"),
                          detail: String(localized: "Start CopyFrost when you log in."),
                          status: launchAtLoginStatus(loginItemOn: loginItemOn, wantsLaunch: settings.launchAtLogin),
                          control: .toggle,
                          systemImage: "power", systemSettingsURL: nil, logName: "Launch at login"),
            PermissionRow(id: .captureImages, group: .appManaged, title: String(localized: "Save copied images"),
                          detail: String(localized: "Includes screenshots copied to the clipboard."),
                          status: nil, control: .toggle,
                          systemImage: "photo", systemSettingsURL: nil, logName: "Save copied images"),
            PermissionRow(id: .captureVideos, group: .appManaged, title: String(localized: "Save copied videos"),
                          detail: String(localized: "Includes screen recordings copied to the clipboard."),
                          status: nil, control: .toggle,
                          systemImage: "video", systemSettingsURL: nil, logName: "Save copied videos"),
            PermissionRow(id: .watchFolders, group: .appManaged, title: String(localized: "Watched folders"),
                          detail: ([settings.watchedFoldersDetail] + [folderSummary.accessNote].compactMap { $0 })
                              .joined(separator: ". "),
                          status: watchedFoldersStatus(folderSummary, settings: settings),
                          control: .folderHealth(folderSummary),
                          systemImage: "folder", systemSettingsURL: nil, logName: "Watch folders"),
            PermissionRow(id: .touchIDReveal, group: .appManaged, title: String(localized: "Authenticate for protected items"),
                          detail: String(localized: "Same setting as Security."),
                          status: nil, control: .toggle,
                          systemImage: "touchid", systemSettingsURL: nil, logName: "Touch ID reveal"),
            PermissionRow(id: .ignoredApps, group: .appManaged, title: String(localized: "Ignored apps"),
                          detail: String(localized: "Never capture from these apps."),
                          status: .info, control: .ignoreCount(IgnoredApp.count(settings.deniedBundleIDs)),
                          systemImage: "nosign", systemSettingsURL: nil, logName: "Ignored apps"),
        ]
        #if COPYFROST_AUTO_PASTE
        rows.insert(PermissionRow(id: .autoPaste, group: .appManaged, title: String(localized: "Paste into active app"),
                                  detail: String(localized: "Off by default. CopyFrost presses ⌘V for you and needs Accessibility. Choose which rows paste on click in View."),
                                  status: nil, control: .toggle,
                                  systemImage: "doc.on.clipboard", systemSettingsURL: nil, logName: "Paste into active app"), at: 1)
        #endif
        return rows
    }

    /// Off when neither switch is on. A switched-on list that is empty or holds a folder that can't
    /// be read needs attention. `summary` covers the switched-on lists only.
    static func watchedFoldersStatus(_ summary: FolderAccessSummary, settings: AppSettings) -> PermissionStatus {
        let watching = WatchedMedia.allCases.filter(settings.watchesFolders(for:))
        guard !watching.isEmpty else { return .off }
        let empty = watching.contains { settings.folders(for: $0).isEmpty }
        return empty || summary.needingAccess > 0 ? .attention : .on
    }

    #if COPYFROST_AUTO_PASTE
    static func accessibilityDetail(pastes: Bool) -> String {
        pastes ? String(localized: "Lets CopyFrost press ⌘V in the app you used last. Until you allow it, press ⌘V yourself.")
            : String(localized: "Only Paste into active app needs it. macOS asks when you turn that on.")
    }
    #endif

    /// System-managed: the OS owns the grant, so each row shows the live status + a deep-link (and, for
    /// Accessibility, the one-time request). The status is the live read mapped to a pip, never cached.
    private static func systemManagedRows(accessibility: Bool, pastes: Bool,
                                          clipboard: PasteboardAccess) -> [PermissionRow] {
        var rows = [
            PermissionRow(id: .clipboard, group: .systemManaged, title: String(localized: "Clipboard"),
                          detail: clipboardDetail(clipboard), status: clipboardStatus(clipboard),
                          control: .systemSettings, systemImage: "doc.on.clipboard",
                          systemSettingsURL: clipboardURL, logName: "Clipboard access")
        ]
        #if COPYFROST_AUTO_PASTE
        let missing = pastes && !accessibility
        rows.insert(PermissionRow(id: .accessibility, group: .systemManaged, title: String(localized: "Accessibility"),
                                  detail: accessibilityDetail(pastes: pastes),
                                  status: accessibility ? .on : missing ? .attention : .notNeeded,
                                  control: .requestAndSystemSettings,
                                  systemImage: "accessibility", systemSettingsURL: accessibilityURL,
                                  logName: "Accessibility", badge: missing ? String(localized: "Not granted") : nil), at: 0)
        #endif
        return rows
    }

    private static let hasSandboxEntitlement: Bool = {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let name = "com.apple.security.app-sandbox" as CFString
        return SecTaskCopyValueForEntitlement(task, name, nil) as? Bool == true
    }()

    static func sandboxDetail(verified: Bool) -> String {
        verified ? String(localized: "This copy of CopyFrost has the App Sandbox entitlement.")
                 : String(localized: "The App Sandbox entitlement could not be verified for this build.")
    }

    static func sandboxBadge(verified: Bool) -> String? {
        verified ? nil : String(localized: "Unverified")
    }

    private static func alwaysOnRows() -> [PermissionRow] {
        func row(_ id: PermissionRowID, _ title: String, logName: String, _ detail: String, _ image: String,
                 badge: String? = nil) -> PermissionRow {
            PermissionRow(id: id, group: .alwaysOn, title: title, detail: detail, status: .info,
                          control: .readOnly, systemImage: image, systemSettingsURL: nil, logName: logName,
                          badge: badge)
        }
        return [
            row(.sandbox, String(localized: "App Sandbox"), logName: "App Sandbox",
                sandboxDetail(verified: hasSandboxEntitlement), "shield.lefthalf.filled",
                badge: sandboxBadge(verified: hasSandboxEntitlement)),
            row(.encryption, String(localized: "History encryption"), logName: "History encryption",
                String(localized: "Contents are encrypted on this Mac. Some metadata remains readable."), "lock"),
        ]
    }

    /// The launch-at-login pip reads the LIVE OS login-item state, not the stored flag, and surfaces
    /// drift: if the user asked for launch-at-login (`wantsLaunch`) but the OS no longer has the login
    /// item (removed in System Settings while the app ran), the pip shows `.attention` so the mismatch is
    /// visible (toggle on + attention) instead of the row lying as "on" off the flag.
    static func launchAtLoginStatus(loginItemOn: Bool, wantsLaunch: Bool) -> PermissionStatus {
        if wantsLaunch && !loginItemOn { return .attention }   // asked for it, the OS doesn't have it
        return loginItemOn ? .on : .off
    }

    /// Map the clipboard access to a pip. `.unknown` (pre-15.4 / unavailable) is `.unavailable`, NEVER
    /// `.attention`: the user hasn't denied anything, the OS just can't report it.
    static func clipboardStatus(_ access: PasteboardAccess) -> PermissionStatus {
        switch access {
        case .allow:         return .on
        case .ask:           return .ask
        case .deny:          return .blocked   // saving may be on, but nothing can be read
        case .systemDefault: return .ask // no choice recorded yet; renders like the undecided .ask pip
        case .unknown:       return .unavailable
        }
    }

    /// The clipboard row's "why" line. The `.unknown` case reads "Managed by macOS 15.4+", never
    /// "denied" (the honesty invariant: a wrong "denied" misleads the user about their own clipboard).
    static func clipboardDetail(_ access: PasteboardAccess) -> String {
        switch access {
        case .allow:         return String(localized: "Capture checks the system decision before reading a new copy.")
        case .ask:           return String(localized: "macOS is set to ask, so CopyFrost reads nothing. Choose Allow in System Settings to save new copies.")
        case .deny:          return String(localized: "Reading the clipboard is turned off in System Settings.")
        case .systemDefault: return String(localized: "No choice yet. macOS may ask when CopyFrost first reads the clipboard.")
        case .unknown:       return String(localized: "Managed by macOS 15.4+.")
        }
    }

    /// The metadata-only phrase for the detected-change log line (e.g. "Clipboard access set to never
    /// allow"). Content-free by construction: a setting name + its new state, never a clipboard value.
    static func clipboardLogPhrase(_ access: PasteboardAccess) -> String {
        switch access {
        case .allow:         return "set to always allow"
        case .ask:           return "set to ask"
        case .deny:          return "set to never allow"
        case .systemDefault: return "not set (system default)"
        case .unknown:       return "unavailable"
        }
    }
}
#endif
