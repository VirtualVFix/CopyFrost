// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CryptoKit
import os
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

/// Renders every Settings pane and compares what it shows with what search offers.
@MainActor
final class SettingsInventoryTests: XCTestCase {
    private struct DenyingGate: AuthGating {
        func authenticate(reason: String) async -> Bool { false }
    }

    #if COPYFROST_LOGS
    private struct EmptyLog: LogReading {
        func recent(limit: Int, source: LogSource?, minLevel: LogLevel?) async -> [LogEntry] { [] }
        func clear() async {}
        func export() async -> Data { Data("[]".utf8) }
    }
    #endif

    private struct Pane {
        let id: String
        let variant: String
        let items: [SettingsSearch.Item]
        let declared: [SettingsDeclaration]
        let settings: AppSettings
        var name: String { "\(id) (\(variant))" }
    }

    /// Visible names search does not have to offer: old headings that still wrap a group so
    /// deep links land, previews, and groups that only link to another pane.
    private static let unlistedGroups = [
        "general/delivery": AppSettings.offersAutoPaste ? [] : ["When I pick an item"],
        "general/setup": ["Setup & updates", "Activity sets"],
        "view/layout": ["History appearance"],
        "view/rows": ["Row actions"],
        "view/content": ["Row preview"],
        "capture/limits": ["History storage"],
        "keyboard/keys": ["Numbered paste"]
    ]

    /// Rows that link to a setting on another pane, or only report a state or a sample.
    private static let notSettings: Set<String> = [
        "Save a copy of the selected record", "Clicking a row", "Clean Up History", "Not enough storage",
        "Follows macOS. Currently Light.", "Follows macOS. Currently Dark.", "Example", "Sample output",
        "No automatic rules", "No folders selected"
    ]

    private static var variants: [(String, AppSettings)] {
        var plain = AppSettings.default
        plain.deniedBundleIDs = []
        var everything = plain
        everything.screenshotAutoCaptureEnabled = true
        everything.watchFolderVideos = true
        everything.proxyPolicy.largeFilesEnabled = true
        everything.recordingMode = .manualMask
        everything.autoPasteEnabled = true
        everything.quickStripMode = true
        return [("defaults", plain), ("all options on", everything)]
    }

    private func catalog(_ settings: AppSettings) -> [SettingsSearch.Item] {
        SettingsSearch.catalog.map { item in
            guard item.id == "keyboard.numbered", !settings.pastes(allowed: true) else { return item }
            return SettingsSearch.Item(.keyboard, "numbered", "Numbered copy", "Numbered copy")
        }
    }

    private func declarations(in section: SettingsSection, part: String?, settings: AppSettings,
                              expecting groups: Set<String>) async throws -> [SettingsDeclaration] {
        let store = try ClipStore(databasePath: ":memory:",
                                  crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        let lifetime = ContentLifetime()
        let cleanup = HistoryCleanupController(host: .init(
            store: { store }, permission: { lifetime.ticket() }, settings: { settings }, gate: DenyingGate()
        ))
        defer { cleanup.disappear() }
        let permissions = PermissionsViewModel(accessibilityGranted: { false }, clipboardAccess: { .unknown })
        var view = SettingsView(
            settings: .constant(settings), makePermissionsViewModel: { permissions },
            onReset: {}, onRestoreSize: {}, onOpenHistory: {}, onPreviewTransforms: {},
            onPreviewFilter: { _ in }, onOpenQuickStrip: {}, recordingAccessGranted: { false },
            onRequestRecordingAccess: {}, pasteAccessGranted: { true }, onSetup: {}, onUpdates: {}, cleanup: cleanup
        )
        #if COPYFROST_LOGS
        view = view.logs { LogsViewModel(store: EmptyLog()) }
        #endif
        let detail = view.detail(for: section)
        let found = OSAllocatedUnfairLock(initialState: [SettingsDeclaration]())
        let host = NSHostingView(rootView: detail
            .environment(\.settingsPart, part)
            .onPreferenceChange(SettingsDeclarations.self) { value in
                found.withLock { $0 = value }
            })
        host.frame = NSRect(x: 0, y: 0, width: 690, height: 3000)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        for _ in 0..<100 {
            host.layoutSubtreeIfNeeded()
            if groups.isSubset(of: found.withLock { Set($0.flatMap(\.groups)) }) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        return found.withLock { $0 }
    }

    private func panes() async throws -> [Pane] {
        _ = NSApplication.shared
        var panes: [Pane] = []
        for (variant, settings) in Self.variants {
            for section in SettingsSection.allCases {
                let slugs = SettingsPart.slugs(for: section)
                for slug in slugs.isEmpty ? [nil] : slugs.map(Optional.some) {
                    let items = catalog(settings).filter { $0.section == section && $0.part?.slug == slug }
                    let declared = try await declarations(in: section, part: slug, settings: settings,
                                                          expecting: Set(items.map(\.group)))
                    panes.append(Pane(id: "\(section.id)/\(slug ?? "-")", variant: variant, items: items,
                                      declared: declared, settings: settings))
                }
            }
        }
        return panes
    }

    func testEverySearchResultBelongsToAPaneThatShowsItsGroup() async throws {
        var missing: [String] = []
        for item in SettingsSearch.catalog where !SettingsPart.slugs(for: item.section).isEmpty {
            if item.part == nil { missing.append("\(item.id) has no pane") }
        }
        for pane in try await panes() {
            let shown = Set(pane.declared.flatMap(\.groups))
            for item in pane.items where !shown.contains(item.group) {
                missing.append("\(pane.name): \(item.id) expects the group \"\(item.group)\"")
            }
        }
        XCTAssertEqual(missing, [], missing.joined(separator: "\n"))
    }

    func testEveryGroupAPaneShowsIsInSearch() async throws {
        var unlisted: [String] = []
        for pane in try await panes() {
            for declaration in pane.declared where declaration.control == nil {
                if Self.unlistedGroups[pane.id]?.contains(declaration.groups[0]) == true { continue }
                if !pane.items.contains(where: { declaration.groups.contains($0.group) }) {
                    unlisted.append("\(pane.name): group \"\(declaration.groups[0])\"")
                }
            }
        }
        XCTAssertEqual(unlisted, [], unlisted.joined(separator: "\n"))
    }

    func testEveryControlAPaneShowsCanBeFoundByItsName() async throws {
        var unfindable: [String] = []
        let panes = try await panes()
        for pane in panes {
            for declaration in pane.declared {
                guard let shown = declaration.control, !Self.notSettings.contains(shown),
                      !shown.hasSuffix(" across all filters"),
                      !(pane.id == "general/setup" && declaration.groups.contains("Activity sets")) else { continue }
                // A count after the dot is not part of the name.
                let control = shown.components(separatedBy: " · ")[0]
                var search = SettingsSearch()
                search.update(control, autoPasteEnabled: pane.settings.pastes(allowed: true))
                // A control shown on two panes only has to lead to one of them.
                let found = search.results.contains { item in
                    panes.contains { other in
                        other.variant == pane.variant && other.items.contains { $0.id == item.id }
                            && other.declared.contains { $0.control == shown && $0.groups.contains(item.group) }
                    } || (pane.items.contains { $0.id == item.id } && declaration.groups.contains(item.group))
                }
                if !found {
                    unfindable.append("\(pane.name): \"\(control)\" in \(declaration.groups)")
                }
            }
        }
        XCTAssertEqual(unfindable, [], unfindable.joined(separator: "\n"))
    }
}
#endif
