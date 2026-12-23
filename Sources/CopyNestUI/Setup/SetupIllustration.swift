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
    var afterLock = false
    var recording = false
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
            .padding(12).background(.primary.opacity(0.045))
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                switch scene {
                case .history: history
                case .filters: filterExample
                case .transforms: transformExample
                case .capture: capture
                case .privacy: privacy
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
            .padding(16).frame(maxWidth: .infinity, minHeight: 245, alignment: .leading)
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

    private var history: some View {
        let items = ["Review notes", "Harbor.jpg", "Outline.md", "Project brief", "Draft", "Agenda", "Sketch", "Report"]
        return VStack(alignment: .leading, spacing: 10) {
            Label(snapshot.layout.choice.name, systemImage: snapshot.layout.choice.symbol).font(.headline)
            if snapshot.layout == .strip {
                let rows = min(4, max(1, settings.quickStripRows))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(items.prefix(rows * 2), id: \.self) { name in
                        HStack(spacing: 5) {
                            if settings.quickStripShowsIcons { Image(systemName: "doc.text") }
                            Text(name).font(.caption)
                        }.frame(maxWidth: .infinity).padding(8)
                            .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                    }
                }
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
            Divider()
            Text((settings.pasteOnSelect ? "Click" : "Return") +
                 (settings.autoPasteEnabled ? " to paste" : " to copy for ⌘V"))
                .font(.caption).foregroundStyle(.secondary)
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
            Text("Before").font(.caption).foregroundStyle(.secondary)
            Text(verbatim: focus.sample).font(.system(.body, design: .monospaced))
            Divider()
            Text("After").font(.caption).foregroundStyle(.secondary)
            Text(verbatim: focus.result ?? "No sample result available.").font(.system(.body, design: .monospaced))
        } else { Text("Choose a transform to see its example.") }
        if !choices.isEmpty {
            Text(choices.prefix(4).map(\.name).joined(separator: " · ")).font(.caption)
        }
        Text("\(choices.count) pinned · Only compatible actions appear first.").font(.caption)
    }

    private func status(_ included: Bool) -> String {
        guard snapshot.captureEnabled else { return "Not saved" }
        return included ? "Saved" : "Skipped"
    }

    @ViewBuilder private var capture: some View {
        let media = settings.captureMediaEnabled
        let proxy = settings.proxyPolicy.largeFilesEnabled && settings.proxyPolicy.thresholdBytes <= 126_000_000
        Text(snapshot.captureEnabled ? "Saving on" : "Saving off").font(.headline)
        row("Review notes", "text.alignleft", status(true))
        row("Harbor.jpg", "photo", status(media && settings.captureClipboardImages))
        row(proxy ? "Cut.mov · Proxy" : "Cut.mov · 126 MB", "film", status(media && settings.captureVideo))
        row("Low tide.wav", "waveform", status(media && settings.captureAudio))
        Text("\(settings.maxItems) unpinned + pins · " + (settings.autoPasteEnabled ? "Paste" : "Copy for ⌘V"))
            .font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private var privacy: some View {
        if afterLock && settings.lockOnScreenLock {
            Label("CopyFrost is locked", systemImage: "lock.fill").font(.headline)
            Text("Unlock CopyFrost separately to see your saved items.")
        } else {
            let masked = settings.recordingMode == .manualMask ? settings.maskRecords :
                settings.recordingMode == .excludeAndMask && recording && !afterLock
            Text(afterLock ? "After Mac unlock" : recording ? "Recording detected" : "Privacy preview").font(.headline)
            row(masked ? "••••••••" : "Review notes", masked ? "eye.slash" : "doc.text", "")
            row("Protected item", "lock", settings.categoryTTLs[.credential]?.selectionTitle ?? "")
            Text(masked ? "Records are masked." : "Items remain visible on this Mac.")
            Text(settings.requireTouchIDForCredentials ?
                 (settings.credentialRevealPolicy == .everyTime ? "Verify every reveal" : "Verify once after unlocking")
                 : "Verification is off.").font(.caption).foregroundStyle(.secondary)
        }
    }
}
#endif
