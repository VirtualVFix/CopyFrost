// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

extension TTLOption {
    var selectionTitle: String {
        switch self {
        case .seconds(let n): n == 1 ? String(localized: "1 second") : String(localized: "\(n) seconds")
        case .minutes(let n): n == 1 ? String(localized: "1 minute") : String(localized: "\(n) minutes")
        case .hours(let n): n == 1 ? String(localized: "1 hour") : String(localized: "\(n) hours")
        case .days(let n): n == 1 ? String(localized: "1 day") : String(localized: "\(n) days")
        case .weeks(let n): n == 1 ? String(localized: "1 week") : String(localized: "\(n) weeks")
        case .months(let n): n == 1 ? String(localized: "1 month") : String(localized: "\(n) months")
        case .forever: String(localized: "Never")
        }
    }

    fileprivate var compactSelectionTitle: String {
        switch self {
        case .seconds(let count): String(localized: "\(count.formatted()) sec")
        case .minutes(let count): String(localized: "\(count.formatted()) min")
        default: selectionTitle
        }
    }
}

struct CategoryTTLRow: View {
    let label: String
    @Binding var binding: TTLOption
    let identifier: String
    @State private var custom = false
    private let presets: [TTLOption] = [.seconds(60), .minutes(5), .minutes(10), .hours(1), .hours(24),
                                        .days(7), .days(30), .forever]

    var body: some View {
        SettingsRow(label) {
            MenuField(title: String(localized: "\(label) expiration"), value: binding.selectionTitle,
                      short: binding.compactSelectionTitle, height: 21) {
                ForEach(presets, id: \.self) { value in
                    Toggle(value.selectionTitle, isOn: Binding(get: { value == binding }, set: { _ in binding = value }))
                }
                Divider()
                Button("Custom…") { custom = true }
                    .accessibilityIdentifier(identifier + ".custom")
            }
            .frame(width: 125)
            .accessibilityIdentifier(identifier)
            .popover(isPresented: $custom) {
                CustomExpirationPicker(label: label, initial: binding, scope: .newItems) { binding = $0 }
            }
        }
    }
}

struct CustomExpirationPicker: View {
    enum Scope {
        case selectedItem, newItems

        var actionTitle: String { self == .newItems ? String(localized: "Save default") : String(localized: "Apply") }

        func caption(for label: String) -> String {
            self == .newItems ? "\(label) · \(String(localized: "New items only"))" : label
        }
    }

    private enum Unit: CaseIterable {
        case minutes, hours, days, weeks, months

        var title: String {
            switch self {
            case .minutes: String(localized: "Minutes")
            case .hours: String(localized: "Hours")
            case .days: String(localized: "Days")
            case .weeks: String(localized: "Weeks")
            case .months: String(localized: "Months")
            }
        }

        func duration(_ value: Int) -> TTLOption {
            switch self {
            case .minutes: .minutes(value)
            case .hours: .hours(value)
            case .days: .days(value)
            case .weeks: .weeks(value)
            case .months: .months(value)
            }
        }
    }

    let label: String
    let scope: Scope
    let apply: (TTLOption) -> Void
    @State private var amount: String
    @State private var unit: Unit
    @Environment(\.dismiss) private var dismiss

    init(label: String, initial: TTLOption = .weeks(2), scope: Scope = .selectedItem,
         apply: @escaping (TTLOption) -> Void) {
        self.label = label
        self.scope = scope
        self.apply = apply
        let pair: (Int, Unit) = switch initial {
        case .minutes(let n): (n, .minutes)
        case .hours(let n): (n, .hours)
        case .days(let n): (n, .days)
        case .weeks(let n): (n, .weeks)
        case .months(let n): (n, .months)
        case .seconds(let n): (max(n / 60, 1), .minutes)
        case .forever: (2, .weeks)
        }
        _amount = State(initialValue: String(pair.0))
        _unit = State(initialValue: pair.1)
    }

    var body: some View {
        let duration = unit.duration(Int(amount) ?? 0)
        VStack(alignment: .leading, spacing: 12) {
            if scope == .newItems {
                HStack(spacing: 10) {
                    Image(systemName: "timer")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.orange)
                        .frame(width: 35, height: 35)
                        .background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Custom expiration").font(.system(size: 16, weight: .bold))
                        Text(scope.caption(for: label)).settingsNote()
                    }
                }
            } else {
                Text("Custom expiration").font(.headline)
                Text(scope.caption(for: label)).foregroundStyle(.secondary)
            }
            HStack {
                TextField("Amount", text: $amount).frame(width: 92).accessibilityLabel("Duration")
                    .accessibilityIdentifier("expiration.quantity")
                MenuField(String(localized: "Unit"), selection: $unit, choices: Unit.allCases.map { ($0, $0.title) })
                    .fixedSize()
                    .accessibilityIdentifier("expiration.unit")
            }
            if !duration.isValid {
                Text("Choose a positive whole number up to one year.").font(.callout).foregroundStyle(.red)
            } else if scope == .newItems {
                Text("New items expire after \(duration.selectionTitle). Existing items keep their current expiration.")
                    .preferenceNote()
            } else if let end = duration.expiration(from: Date()) {
                Text("From now until \(end.formatted(date: .abbreviated, time: .shortened))").preferenceNote()
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(ReviewButtonStyle()).keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("expiration.cancel")
                Button(scope.actionTitle) { apply(duration); dismiss() }
                    .buttonStyle(ReviewButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!duration.isValid)
                    .accessibilityIdentifier("expiration.save")
            }
        }
        .frame(width: scope == .newItems ? 310 : 265)
        .padding(16)
    }
}
#endif
