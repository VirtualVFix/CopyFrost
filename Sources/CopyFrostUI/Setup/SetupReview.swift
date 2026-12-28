// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

struct SetupReview: View {
    struct Row: Identifiable, Equatable {
        let id: String
        let name: String
        let value: String
        let step: SetupStep
    }

    let snapshot: SetupSnapshot
    /// The settings as stored now, to name what the proposal replaces.
    let saved: SetupSnapshot
    let catalog: SetupCatalog
    let canPaste: Bool
    /// The saved choice, only while Finish still decides about the login item.
    var launchAtLogin: Binding<Bool>?
    let edit: (SetupStep) -> Void

    static func rows(_ value: SetupSnapshot, catalog: SetupCatalog, canPaste: Bool) -> [Row] {
        let settings = value.settings
        func pins(_ library: SetupLibrary) -> String {
            value.setName(library, catalog: catalog) + " · \(value[library].ids.count)"
        }
        let recording = switch settings.recordingMode {
        case .exclude: String(localized: "Exclude")
        case .manualMask: settings.maskRecords ? String(localized: "Mask all") : String(localized: "Manual mask, off")
        case .excludeAndMask: String(localized: "Exclude + mask")
        }
        var rows: [Row] = [
            Row(id: "filters", name: String(localized: "Filters"), value: pins(.filters), step: .filters),
            Row(id: "matching", name: String(localized: "Matching"),
                value: settings.allowMultipleFilterMatches ? String(localized: "All matches")
                    : String(localized: "One best match"), step: .filters),
            Row(id: "transforms", name: String(localized: "Transforms"), value: pins(.transforms), step: .transforms),
            Row(id: "layout", name: String(localized: "History"), value: value.layout.choice.name, step: .layout),
            Row(id: "appearance", name: String(localized: "Appearance"),
                value: settings.appAppearance.setupChoice.name, step: .layout),
            Row(id: "symbol", name: String(localized: "Menu bar icon set"),
                value: settings.menuIconPreset.title, step: .layout),
            Row(id: "capture", name: String(localized: "History limit"),
                value: String(localized: "\(settings.maxItems) unpinned"), step: .capture),
            Row(id: "lock", name: String(localized: "Lock with macOS"),
                value: settings.lockOnScreenLock ? String(localized: "On") : String(localized: "Off"), step: .privacy),
            Row(id: "expiration", name: String(localized: "Secrets"),
                value: (settings.categoryTTLs[.credential] ?? .minutes(10)).selectionTitle, step: .privacy),
            Row(id: "recording", name: String(localized: "Recording"), value: recording, step: .privacy)
        ]
        #if COPYFROST_AUTO_PASTE
        let delivery = !settings.autoPasteEnabled ? String(localized: "Copy for ⌘V")
            : canPaste ? String(localized: "Paste into active app") : String(localized: "Copy until allowed")
        rows.insert(Row(id: "delivery", name: String(localized: "Using saved items"), value: delivery, step: .capture),
                    at: rows.firstIndex { $0.id == "capture" } ?? rows.endIndex)
        #endif
        return rows
    }

    /// Several activities are saved as Custom, so they can replace a list the user built earlier.
    static func customNote(_ value: SetupSnapshot, saved: SetupSnapshot, catalog _: SetupCatalog) -> String? {
        let replaced = SetupLibrary.allCases.filter { saved[$0].custom != nil && value[$0].custom != saved[$0].custom }
        if replaced.count == 2 { return String(localized: "Your saved Custom filters and transforms will be replaced.") }
        if let library = replaced.first {
            return library == .filters ? String(localized: "Your saved Custom filters will be replaced.")
                : String(localized: "Your saved Custom transforms will be replaced.")
        }
        let custom = SetupLibrary.allCases.filter { value[$0] != saved[$0] && value.savesAsCustom($0) }
        if custom.count == 2 {
            return String(localized: "Filters and transforms each keep one Custom list. You can change them separately.")
        }
        return custom.first.map {
            $0 == .filters
                ? String(localized: "Only your Custom filters will be updated. The other Custom list stays as it is.")
                : String(localized: "Only your Custom transforms will be updated. The other Custom list stays as it is.")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Your setup").font(.system(size: 12.5, weight: .semibold)).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    let rows = Self.rows(snapshot, catalog: catalog, canPaste: canPaste)
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { PaperNestFill(role: \.edge).frame(height: 1) }
                        HStack(spacing: 8) {
                            Text(row.name)
                            Spacer(minLength: 8)
                            Text(row.value).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                .accessibilityIdentifier("setup.review." + row.id)
                            Button("Edit") { edit(row.step) }.buttonStyle(.link)
                                .font(.system(size: 12, weight: .medium))
                                .accessibilityLabel(String(localized: "Edit \(row.name)"))
                                .accessibilityIdentifier("setup.review.edit." + row.id)
                        }.font(.system(size: 12.5)).frame(minHeight: 26)
                    }
                }.padding(.horizontal, 13).padding(.top, 2).padding(.bottom, 1).modifier(SettingsSurface())
            }
            if let launchAtLogin {
                SettingsGroup(String(localized: "General"), compact: true, rows: .init(padding: 5.8)) {
                    SettingsSwitch(String(localized: "Launch CopyFrost at login"), isOn: launchAtLogin)
                        .accessibilityIdentifier("setup.review.login")
                }.padding(.top, 5)
            }
            if let note = Self.customNote(snapshot, saved: saved, catalog: catalog) {
                Text(note).settingsNote().accessibilityIdentifier("setup.review.custom")
            }
        }
    }
}
#endif
