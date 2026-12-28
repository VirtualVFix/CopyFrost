// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyFrostCore
import SwiftUI

/// The pinned column in Settings, the only place where filters and transforms change order.
struct PinnedOrderList: View {
    let library: SetupLibrary
    let choices: [SetupChoice]
    let ids: [String]
    let send: (SetupActivitySelection.Action) -> Void

    @StateObject private var drag = ListReorder<String>(splitsRows: true)
    @FocusState private var focused: String?
    @State private var moved: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.paperNestPalette) private var palette

    private static let unpinWidth: CGFloat = 20
    private static let inset: CGFloat = 7
    private var prefix: String { "activity." + library.rawValue }

    static func hint(for library: SetupLibrary) -> String {
        library == .filters
            ? String(localized: "Drag a row or select it and press ↑ or ↓ to reorder. All stays first. Changes save to Custom.")
            : String(localized: "Drag a row or select it and press ↑ or ↓ to reorder. Changes save to Custom.")
    }

    static func rowLabel(_ name: String, index: Int, count: Int) -> String {
        // A place in a list takes no plural forms, so the numbers go in as text.
        String(localized: "\(name), \((index + 1).formatted()) of \(count.formatted())",
               comment: "VoiceOver label of a pinned row: its name and its place in the list")
    }

    static func step(for key: KeyEquivalent, modifiers: EventModifiers) -> Int? {
        guard modifiers.isDisjoint(with: [.command, .option, .control, .shift]) else { return nil }
        switch key {
        case .upArrow: return -1
        case .downArrow: return 1
        default: return nil
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if ids.isEmpty {
                        Text("No pins yet. Choose an entry from the list.").settingsNote().padding()
                    }
                    ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                        row(id, index: index).reorderItem(id, ids: ids, drag: drag)
                        Divider()
                    }
                }
                // Only a move animates. While a new set slid in, a click could focus a row on its way out.
                .animation(reduceMotion || moved == nil ? nil : .default, value: ids)
            }
            .modifier(ReorderRegion(drag: drag, ids: ids, proxy: proxy,
                                    trailingControl: Self.inset + Self.unpinWidth) { id, place in
                guard let index = ids.firstIndex(of: place) else { return }
                moved = id
                send(.place(id, at: index, in: library))
            })
            .onChange(of: ids) { _, _ in
                guard let moved else { return }
                self.moved = nil
                proxy.scrollTo(moved)
            }
        }
        .onKeyPress(.escape) {
            guard drag.dragging else { return .ignored }
            drag.cancel()
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(library == .filters ? String(localized: "Pinned filters") : String(localized: "Pinned transforms"))
    }

    /// The word before the name of the list. Languages with gender need one form for each kind.
    nonisolated static func heading(for library: SetupLibrary) -> String {
        switch library {
        case .filters: String(localized: "list.pinnedFilters", defaultValue: "Pinned", comment: "Heading of the list of pinned filters")
        case .transforms: String(localized: "list.pinnedTransforms", defaultValue: "Pinned", comment: "Heading of the list of pinned transforms")
        }
    }

    private func move(_ id: String, by offset: Int) {
        guard let index = ids.firstIndex(of: id), ids.indices.contains(index + offset) else { return }
        moved = id
        send(.move(id, by: offset, in: library))
    }

    private func row(_ id: String, index: Int) -> some View {
        let item = choices.first { $0.id == id }
        let name = item?.name ?? String(localized: "Unavailable shortcut")
        return HStack(spacing: 5) {
            HStack(spacing: 5) {
                PinGrip()
                Text("\(index + 1)").font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                    .frame(minWidth: 16)
                if let item { LibraryGlyph(item: item, library: library) }
                Text(name).lineLimit(1).truncationMode(.tail)
                if item.map({ LibrarySelectionView.category(for: $0.id, in: library) == "Custom" }) == true {
                    SettingsBadge(text: String(localized: "Custom"), color: .secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .help(name)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.rowLabel(name, index: index, count: ids.count))
            .accessibilityHint(Self.hint(for: library))
            .accessibilityActions {
                if index > 0 { Button("Move up") { move(id, by: -1) } }
                if index < ids.count - 1 { Button("Move down") { move(id, by: 1) } }
            }
            .accessibilityIdentifier("\(prefix).row.\(id)")
            .pointerStyle(drag.dragging ? .grabActive : .grabIdle)
            .focusable(true, interactions: .edit)
            // A click already focuses the row. Setting `focused` as well sends focus to the sidebar.
            .focused($focused, equals: id)
            .focusEffectDisabled()
            .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                guard let offset = Self.step(for: press.key, modifiers: press.modifiers) else { return .ignored }
                move(id, by: offset)
                return .handled
            }
            Button { send(.unpin(id, in: library)) } label: {
                RecordPinGlyph(filled: true).foregroundStyle(palette.pin)
            }
            .buttonStyle(ReviewIconStyle(size: Self.unpinWidth))
            .help(String(localized: "Unpin \(name)")).accessibilityLabel(String(localized: "Unpin \(name)"))
            .accessibilityIdentifier("\(prefix).unpin.\(id)")
        }
        .font(.system(size: 12))
        .padding(.horizontal, Self.inset).padding(.vertical, 5)
        .frame(height: 32)
        .background {
            if focused == id {
                RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.14))
                    .strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .opacity(drag.source == id ? 0.55 : 1)
    }
}

private struct PinGrip: View {
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 2, height: 2) }
                }
            }
        }
        .foregroundStyle(PreviewText.Ink.dim)
        .frame(width: 7, height: 12)
        .opacity(0.7)
        .accessibilityHidden(true)
    }
}

struct LibraryGlyph: View {
    let item: SetupChoice
    let library: SetupLibrary

    /// The transform an entry stands for. Filters and custom transforms have none.
    static func builtin(_ item: SetupChoice, in library: SetupLibrary) -> BuiltinTransform? {
        guard library == .transforms else { return nil }
        return BuiltinTransform.allCases.first { PaperNestCatalog.key(for: $0.id) == item.id }
    }

    var body: some View {
        if let builtin = Self.builtin(item, in: library) {
            TransformIcon(builtin).foregroundStyle(.secondary)
        } else if let glyph = TransformIcon(librarySymbol: item.symbol) {
            glyph.foregroundStyle(.secondary)
        } else {
            Image(systemName: item.symbol).frame(width: 16).foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }
}
#endif
