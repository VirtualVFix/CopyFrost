// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

struct SetupCards: View {
    let choices: [SetupChoice]
    let selected: [String]
    let choose: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 9)], spacing: 9) {
            ForEach(choices) { choice in
                let active = selected.contains(choice.id)
                Button { choose(choice.id) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: choice.symbol)
                            .foregroundStyle(.white).font(.system(size: 13, weight: .semibold))
                            .frame(width: 28, height: 28)
                            .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 7))
                        Text(choice.name).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: active ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(active ? Color.accentColor : .secondary)
                    }
                    .padding(9).frame(minHeight: 50)
                    .background(active ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(active ? Color.accentColor : Color(nsColor: .separatorColor)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.name)
                .accessibilityHint(choice.description)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

enum SetupScene {
    case history, filters, transforms, capture, privacy, save, appearance
}

struct SetupIllustration: View {
    let snapshot: SetupSnapshot
    let catalog: SetupCatalog
    let scene: SetupScene
    var example: SetupChoice?
    @Environment(\.colorScheme) private var scheme

    private var settings: AppSettings { snapshot.settings }
    private var iconAppearance: CopyNestAppearance {
        settings.iconAppearance == .system ? settings.appAppearance : settings.iconAppearance
    }

    private var dark: Bool {
        let systemScheme = CopyFrostAppearance.shared.systemScheme ?? scheme
        return CopyFrostAppearance.resolve(settings.appAppearance, system: systemScheme) == .dark
    }

    private func pins(_ library: SetupLibrary) -> [SetupChoice] {
        snapshot[library].ids.compactMap { id in catalog[library].first { $0.id == id } }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { _ in
                    Circle().fill(.secondary.opacity(0.4)).frame(width: 9, height: 9)
                }
                HStack(spacing: 5) {
                    CopyFrostMark(appearance: iconAppearance)
                        .frame(width: 20, height: 20)
                        .accessibilityHidden(true)
                    Text("Sample preview").font(.caption.weight(.medium))
                }.frame(maxWidth: .infinity)
                Image(systemName: "lock.shield").foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 12).background(.primary.opacity(0.045))
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                switch scene {
                case .history: history
                case .filters: filterExample
                case .transforms: transformExample
                case .capture, .privacy: EmptyView() // SetupSampleWindow draws these.
                case .save:
                    Label(snapshot.textFormat.choice.sample, systemImage: "doc.text")
                        .font(.title2.weight(.semibold))
                    Text(snapshot.textFormat == .markdown ? "## Review notes" : "Review notes")
                        .font(.system(.body, design: .monospaced))
                    Text("Check the illustrations before Friday.")
                    Divider()
                    Text(snapshot.textFormat.title).foregroundStyle(.secondary)
                case .appearance:
                    HStack(spacing: 18) {
                        ForEach([CopyNestAppearance.light, .dark], id: \.self) { choice in
                            VStack {
                                HStack(alignment: .bottom) {
                                    ForEach([50, 26], id: \.self) { size in
                                        CopyFrostMark(appearance: choice)
                                            .frame(width: CGFloat(size), height: CGFloat(size))
                                            .shadow(color: .black.opacity(0.16), radius: 3)
                                            .accessibilityHidden(true)
                                    }
                                }
                                Text(choice.title).font(.caption)
                            }
                        }
                    }.frame(maxWidth: .infinity)
                    history
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 16).frame(maxWidth: .infinity, minHeight: 245, alignment: .leading)
        }
        .background(dark ? Color(white: settings.appAppearance == .dark ? 0.137 : 0.16) : .white)
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.secondary.opacity(0.25)))
        .shadow(color: .black.opacity(0.12), radius: 9, y: 4)
        .environment(\.colorScheme, dark ? .dark : .light)
        .accessibilityElement(children: .contain)
    }

    private func row(_ title: String, _ symbol: String, _ note: String, selected: Bool = false) -> some View {
        HStack {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(Color.accentColor)
            Text(title).lineLimit(2)
            Spacer(minLength: 4)
            Text(note).font(.caption).foregroundStyle(.secondary)
        }.padding(8).background(selected ? Color.accentColor.opacity(0.14) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
    }

    /// One row of cards stays large. More rows share a taller area.
    nonisolated static func stripHeight(rows: Int) -> CGFloat { rows > 1 ? 214 : 132 }

    private var history: some View {
        let items = ["Review notes", "Harbor.jpg", "Outline.md"]
        return VStack(alignment: .leading, spacing: 10) {
            Label(snapshot.layout.choice.name, systemImage: snapshot.layout.choice.symbol).font(.headline)
            if snapshot.layout == .strip {
                GeometryReader { area in
                    SampleStrip(settings: settings, fit: .init(rows: settings.quickStripRows, in: area.size))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }.frame(height: Self.stripHeight(rows: settings.quickStripRows))
            } else {
                HStack(spacing: 9) {
                    VStack(alignment: .leading, spacing: 3) {
                        row(items[0], "text.alignleft", "", selected: true)
                        if snapshot.layout == .peek { Text("Check the illustrations.").padding(.leading, 14) }
                        row(items[1], "photo", "")
                        row(items[2], "doc.text", "")
                    }
                    if snapshot.layout == .side {
                        Divider().frame(height: 110)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(items[0]).bold()
                            Text("Check the illustrations before Friday.")
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    @ViewBuilder private var filterExample: some View {
        let choices = pins(.filters)
        let focus = example ?? choices.first
        let winners = focus.map { catalog.matchingFilters(for: $0, in: snapshot) } ?? []
        Text("History").font(.headline)
        if settings.wrapFilters {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 95))]) { chips(winners) }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack { chips(winners) }
            }
        }
        if let focus {
            row(focus.sample, focus.symbol, "", selected: true)
            Text(focus.description).foregroundStyle(.secondary)
        } else { Text("All shows every saved item.") }
        Divider()
        Text(settings.allowMultipleFilterMatches ? "All matching filters" : "Best match only")
            .font(.caption)
        Text("\(choices.count) pinned filters · \(snapshot.transforms.ids.count) pinned transforms")
            .font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func chips(_ winners: [SetupChoice]) -> some View {
        Text(winners.isEmpty ? "All" : "All  1").bold()
        ForEach(winners) { choice in
            Text(choice.name + "  1").padding(.horizontal, 9).padding(.vertical, 4)
                .background(Color.accentColor.opacity(0.16), in: Capsule())
        }
    }

    @ViewBuilder private var transformExample: some View {
        let choices = pins(.transforms)
        if let focus = example ?? choices.first {
            Label(focus.name, systemImage: focus.symbol).font(.headline)
            Text("Original").font(.caption).foregroundStyle(.secondary)
            Text(verbatim: focus.sample).font(.system(.body, design: .monospaced))
            Divider()
            Text("Result").font(.caption).foregroundStyle(.secondary)
            Text(verbatim: focus.result ?? "No sample result available.").font(.system(.body, design: .monospaced))
        } else { Text("Choose a transform to see its example.") }
        if !choices.isEmpty {
            Text(choices.prefix(4).map(\.name).joined(separator: " · ")).font(.caption)
        }
        Text("\(choices.count) pinned · Only compatible actions appear first.").font(.caption)
    }
}
#endif
