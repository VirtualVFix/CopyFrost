// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

extension TTLOption {
    var selectionTitle: String {
        switch self {
        case .seconds(let n): quantity(n, "second")
        case .minutes(let n): quantity(n, "minute")
        case .hours(let n): quantity(n, "hour")
        case .days(let n): quantity(n, "day")
        case .weeks(let n): quantity(n, "week")
        case .months(let n): quantity(n, "month")
        case .forever: "Never"
        }
    }

    private func quantity(_ count: Int, _ unit: String) -> String {
        "\(count) " + unit + (count == 1 ? "" : "s")
    }
}

struct CategoryTTLRow: View {
    let label: String
    @Binding var binding: TTLOption
    @State private var custom = false
    private let presets: [TTLOption] = [.seconds(60), .minutes(5), .minutes(10), .hours(1), .hours(24),
                                        .days(7), .days(30), .forever]

    var body: some View {
        LabeledContent(label) {
            Menu {
                ForEach(presets, id: \.self) { value in
                    Button { binding = value } label: {
                        if value == binding {
                            Label(value.selectionTitle, systemImage: "checkmark")
                        } else { Text(value.selectionTitle) }
                    }
                }
                Divider()
                Button("Custom…") { custom = true }
            } label: {
                Text(binding.selectionTitle).frame(minWidth: 100, alignment: .leading)
            }
            .fixedSize()
            .accessibilityLabel(label + " expiration")
            .accessibilityValue(binding.selectionTitle)
            .popover(isPresented: $custom) {
                CustomExpirationPicker(label: label, initial: binding) { binding = $0 }
            }
        }
    }
}

struct CustomExpirationPicker: View {
    private enum Unit: String, CaseIterable {
        case minutes = "Minutes", hours = "Hours", days = "Days", weeks = "Weeks", months = "Months"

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
    let apply: (TTLOption) -> Void
    @State private var amount: String
    @State private var unit: Unit
    @Environment(\.dismiss) private var dismiss

    init(label: String, initial: TTLOption = .weeks(2), apply: @escaping (TTLOption) -> Void) {
        self.label = label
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
            Text("Custom expiration").font(.headline)
            Text(label).foregroundStyle(.secondary)
            HStack {
                TextField("Amount", text: $amount).frame(width: 92).accessibilityLabel("Duration")
                Picker("Unit", selection: $unit) {
                    ForEach(Unit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden()
            }
            if !duration.isValid {
                Text("Choose a positive whole number up to one year.").font(.callout).foregroundStyle(.red)
            } else if let end = duration.expiration(from: Date()) {
                Text("From now until \(end.formatted(date: .abbreviated, time: .shortened))").preferenceNote()
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply") { apply(duration); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!duration.isValid)
            }
        }
        .frame(width: 265)
        .padding(16)
    }
}
#endif
