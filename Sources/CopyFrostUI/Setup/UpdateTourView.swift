// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyFrostCore

public extension WhatsNewTour {
    /// Invalidate a pending reply when the app locks with a retained tour window.
    static func cancelPending(in window: NSWindow?) {
        let host = window?.contentView as? NSHostingView<WhatsNewView>
        host?.rootView.tourSession?.commit.cancel()
    }
}

enum TourAction: Hashable {
    case go(TourSlide), back, next, done, apply, setup, editFilter, editPins, openHistory

    var identifier: String {
        switch self {
        case .go(let slide): slide.identifier
        case .back: "updates.back"
        case .next: "updates.next"
        case .done: "updates.continue"
        case .apply: "updates.apply"
        case .setup: "updates.setup"
        case .editFilter: "updates.editFilter"
        case .editPins: "updates.editPins"
        case .openHistory: "updates.openHistory"
        }
    }
}

@Observable
@MainActor
final class TourSession: NSObject {
    let tour: WhatsNewTour
    let dismiss: () -> Void
    let commit = GuideCommit()
    var draft: TourDraft

    init(tour: WhatsNewTour, dismiss: @escaping () -> Void) {
        self.tour = tour
        self.dismiss = dismiss
        draft = TourDraft(snapshot: tour.snapshot(), catalog: tour.catalog)
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(windowClosing(_:)),
                                               name: NSWindow.willCloseNotification, object: nil)
    }

    @objc private func windowClosing(_ notification: Notification) {
        guard commit.pending, let window = notification.object as? NSWindow,
              let host = window.contentView as? NSHostingView<WhatsNewView>,
              host.rootView.tourSession === self else { return }
        commit.cancel()
    }

    var forward: TourAction { draft.slide == .appearance ? .done : .next }
    var navigation: [TourAction] { TourSlide.allCases.map(TourAction.go) }
    var pager: [TourAction] { [.back] + navigation + [.next] }
    var footer: [TourAction] { [.setup, forward] }
    let applyAction = TourAction.apply

    /// The one place the slide points to, when the owner gave it a way there.
    var link: TourAction? {
        switch draft.slide {
        case .filters: tour.onEditFilter == nil ? nil : .editFilter
        case .transforms: tour.onEditPins == nil ? nil : .editPins
        case .layout: tour.onOpenHistory == nil ? nil : .openHistory
        case .activities, .save, .appearance: nil
        }
    }

    func isEnabled(_ action: TourAction) -> Bool {
        switch action {
        case .back: draft.slide != .activities
        case .next: draft.slide != .appearance
        default: true
        }
    }

    func reset() {
        commit.cancel()
        draft = TourDraft(snapshot: tour.snapshot(), catalog: tour.catalog)
    }

    func perform(_ action: TourAction) {
        guard !commit.pending || action == .done else { return }
        switch action {
        case .go(let destination):
            guard destination != draft.slide else { return }
            commit.cancel()
            draft.visit(destination, snapshot: tour.snapshot())
        case .back: perform(.go(draft.slide.offset(-1)))
        case .next: perform(.go(draft.slide.offset(1)))
        case .apply:
            guard !draft.applied, let change = draft.change else { return }
            commit.submit({ [tour] in await tour.onApply(change) }, accepted: { [weak self] in
                guard let self else { return }
                self.draft.acknowledge(self.tour.snapshot())
            })
        case .setup: tour.onSetup()
        case .editFilter: tour.onEditFilter?()
        case .editPins: tour.onEditPins?()
        case .openHistory: tour.onOpenHistory?()
        case .done:
            commit.cancel()
            dismiss()
        }
    }
}

struct UpdateTourView<Footnote: View>: View {
    let session: TourSession
    @Binding var showAfterUpdates: Bool
    let preferenceIdentifier: String
    /// The version and the release notes, beside the checkbox.
    @ViewBuilder let footnote: () -> Footnote
    @State private var enlarged = false
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    /// A full column may use the gaps above and below it.
    private let overhang: CGFloat = 13
    private var draft: TourDraft { session.draft }
    private var slide: TourSlide { draft.slide }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                heading
                SetupColumns {
                    VStack(spacing: 12) {
                        ViewThatFits(in: .vertical) {
                            choices
                            ScrollView { choices }
                        }
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, -overhang)
                        .id(slide)
                        applyRow.padding(.horizontal, 1).frame(height: 32)
                    }
                } preview: {
                    VStack(spacing: 12) {
                        VStack(spacing: slide == .appearance ? 4 : 7) {
                            sample.padding(.top, slide == .appearance ? 4 : 0)
                            Text(caption).font(.system(size: 12)).foregroundStyle(palette.dim).frame(height: 25)
                                .accessibilityIdentifier("updates.preview.caption")
                        }
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, -overhang)
                        Text("Only changes you apply take effect.")
                            .font(.system(size: 11.5)).foregroundStyle(palette.dim).frame(height: 32)
                    }
                }
                .padding(.top, 12)
                pager.padding(.top, 13)
            }
            .padding(.horizontal, GuideWindow.inset).padding(.top, 19).padding(.bottom, 14)
            footer.guideFooter(inset: 19)
        }
        .disabled(session.commit.pending)
        .onDisappear { session.commit.cancel() }
        .buttonStyle(ReviewButtonStyle())
        .focusable().focusEffectDisabled().focused($focused)
        .onAppear { focused = true }
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { key in
            session.perform(key.key == .leftArrow ? .back : .next)
            return .handled
        }
        .sheet(isPresented: $enlarged) {
            SetupEnlargedPreview(note: String(localized: "Only changes you apply take effect."), close: { enlarged = false }) { largeSample }
        }
    }

    private var heading: some View {
        HStack(spacing: 12) {
            GuideHeading(title: slide.title, detail: slide.detail(draft.current.settings),
                         titleSize: 22, tracking: -0.66, detailSize: 12.5) {
                SetupTileIcon(activity: "tour", symbol: slide.symbol, color: .accentColor, side: 42)
                    .accessibilityHidden(true)
            } accessory: {
                EmptyView()
            } extra: {
                EmptyView()
            }
            Text("\(slide.rawValue + 1) of \(TourSlide.allCases.count)")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(palette.dim)
        }
        .frame(minHeight: 62)
    }

    var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(slide.label).font(.system(size: 12.5, weight: .semibold)).padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if slide == .activities || slide.library != nil {
                    chip(String(localized: "Basic"), label: String(localized: "Use Basic"), selected: draft.selected == [draft.catalog.basic.id]) {
                        session.draft.choose(draft.catalog.basic.id)
                    }
                }
            }
            .frame(minHeight: 24).padding(.bottom, 8)
            tiles.padding(2)
            if let library = slide.library {
                chip(String(localized: "Custom"), label: library == .filters ? String(localized: "Custom filters")
                         : String(localized: "Custom transforms"),
                     symbol: slide.symbol, selected: draft.selected.isEmpty) {
                    session.draft.chooseCustom()
                }.padding(.top, 6).padding(.leading, 1)
            }
            summary.padding(.top, slide.library == nil ? 10 : 8).padding(.horizontal, 2)
        }
        .padding(.bottom, slide.library == nil ? 1 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var tiles: some View {
        let shown = draft.choices.filter { $0.id != draft.catalog.basic.id }
        let tones: [UInt32] = switch slide {
        case .activities, .filters, .transforms: []
        case .save: [0x087ceb, 0x728096, 0x178778]
        case .layout: [0x087ceb]
        case .appearance: [0x087ceb, 0xd18a08, 0x5f5ec7]
        }
        var colors: [String: Color] = [:]
        for (index, choice) in shown.enumerated() where !tones.isEmpty {
            let value = tones[index % tones.count]
            colors[choice.id] = Color(.sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
                                      blue: Double(value & 255) / 255)
        }
        let columns = slide == .layout ? 2 : 3
        let height: CGFloat = switch slide {
        case .activities: 70.5
        case .filters, .transforms: 64.5
        case .layout: 91
        case .save, .appearance: 97
        }
        return SetupActivityTiles(choices: shown, selected: draft.selected, columns: columns, height: height,
                                  identifier: "updates.choice.", group: slide.label,
                                  colors: colors) { id in
            session.draft.choose(id)
        }
    }

    private func chip(_ title: String, label: String, symbol: String? = nil, selected: Bool,
                      action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        return Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { GuideGlyph(symbol, side: 13) }
                Text(title)
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(selected ? palette.link : Color.primary)
            .padding(.horizontal, 10).frame(height: 24)
            .background(selected ? palette.selection : palette.panel, in: shape)
            .overlay { shape.strokeBorder(selected ? Color.accentColor : palette.edge) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(draft.choice?.name ?? String(localized: "Custom")).font(.system(size: 13, weight: .semibold))
                Spacer()
                if slide == .activities {
                    SettingsBadge(text: String(localized: "\(draft.preview.filters.ids.count) filters") + " · "
                                  + String(localized: "\(draft.preview.transforms.ids.count) transforms"), color: .accentColor)
                } else if let library = slide.library {
                    SettingsBadge(text: String(localized: "\(draft.preview[library].ids.count) pinned"), color: .accentColor)
                }
            }
            .frame(minHeight: 22)
            Text(draft.choice?.description ?? customNote)
                .font(.system(size: 12)).lineSpacing(1).foregroundStyle(palette.dim).fixedSize(horizontal: false, vertical: true)
            if session.commit.rejected {
                Text("Couldn’t apply this change. Review your choice and try again.")
                    .font(.system(size: 12)).foregroundStyle(palette.dim)
                    .accessibilityIdentifier("updates.commit.error")
            }
        }
    }

    private var customNote: String {
        slide.library.flatMap { draft.current[$0].custom } == nil ? String(localized: "Start with the current pins.")
            : String(localized: "Your last ordered selection.")
    }

    private var applyRow: some View {
        HStack {
            if let link = session.link {
                action(link, title: title(of: link)).buttonStyle(.link).font(.system(size: 12, weight: .medium))
            }
            Spacer()
            action(session.applyAction, title: session.commit.pending ? String(localized: "Applying…")
                   : draft.applied ? String(localized: "Applied") : slide.action)
                .buttonStyle(ReviewButtonStyle(primary: true))
                .disabled(draft.applied || draft.change == nil)
        }
    }

    private func title(of link: TourAction) -> String {
        switch link {
        case .editPins: return String(localized: "Edit pins…")
        case .openHistory: return String(localized: "Open History")
        default:
            #if COPYFROST_NEW_FILTER
            return "Build a filter…"
            #else
            return String(localized: "Manage filters…")
            #endif
        }
    }

    private var pager: some View {
        HStack(spacing: 2) {
            chevron(.back, symbol: "chevron.left", label: String(localized: "Previous slide"), identifier: TourAction.back.identifier)
                .keyboardShortcut("[", modifiers: .command)
            ForEach(session.navigation, id: \.self) { command in
                if case .go(let page) = command {
                    Button { session.perform(command) } label: {
                        Circle().fill(page == slide ? Color.accentColor : palette.edge)
                            .frame(width: 7, height: 7).frame(width: 16, height: 18).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(page.title)
                    .accessibilityIdentifier(command.identifier)
                    .accessibilityAddTraits(page == slide ? .isSelected : [])
                }
            }
            // The footer's Next keeps "updates.next".
            chevron(.next, symbol: "chevron.right", label: String(localized: "Next slide"), identifier: "updates.pager.next")
        }
    }

    private func chevron(_ command: TourAction, symbol: String, label: String, identifier: String) -> some View {
        Button { session.perform(command) } label: { Image(systemName: symbol).font(.system(size: 11)) }
            .buttonStyle(ReviewIconStyle())
            .disabled(!session.isEnabled(command))
            .accessibilityLabel(label)
            .accessibilityIdentifier(identifier)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Toggle("Show after updates", isOn: $showAfterUpdates).toggleStyle(.checkbox).font(.system(size: 12))
                .accessibilityIdentifier(preferenceIdentifier)
            footnote()
            Spacer()
            ForEach(session.footer, id: \.self) { command in
                switch command {
                case .setup:
                    Button { session.perform(command) } label: {
                        HStack(spacing: 6) {
                            GuideGlyph("sparkle")
                            Text("Set Up CopyFrost…")
                        }
                    }
                    .buttonStyle(ReviewButtonStyle(minWidth: 156))
                    .accessibilityIdentifier(command.identifier)
                case .next, .done:
                    action(command, title: command == .done ? String(localized: "Done") : String(localized: "Next"))
                        .buttonStyle(ReviewButtonStyle(primary: true, width: 94))
                        .keyboardShortcut(.defaultAction)
                default: EmptyView()
                }
            }
        }
    }

    private func action(_ command: TourAction, title: String) -> some View {
        Button(title) { session.perform(command) }.accessibilityIdentifier(command.identifier)
    }

    private var dark: Bool {
        CopyFrostAppearance.resolve(draft.preview.settings.appAppearance,
                                    system: CopyFrostAppearance.shared.systemScheme ?? scheme) == .dark
    }

    /// The draft as History would show it for this slide.
    private var history: (snapshot: SetupSnapshot, scene: SampleHistoryScene) {
        var shown = draft.preview
        let catalog = draft.catalog
        let basic = catalog.basic.id
        let current = draft.current.activities.last ?? basic
        let subject: SampleHistoryScene.Subject
        let activity: String
        switch slide {
        case .filters: (subject, activity) = (.filters(nil), draft.choice?.id ?? current)
        case .transforms:
            (subject, activity) = (.transforms(nil), draft.choice?.id ?? current)
            // Only the pins are applied. The sample shows the matching filters so they have something to work on.
            if let id = draft.choice?.id {
                shown.filters.suggest(.filters, activities: id == basic ? [] : [id], catalog: catalog)
            }
        case .layout: (subject, activity) = (.layout, basic)
        default: (subject, activity) = (.filters(nil), draft.choice?.id ?? basic)
        }
        return (shown, SampleHistoryScene(shown, catalog: catalog, subject: subject, activity: activity))
    }

    private var caption: String {
        switch slide {
        case .save: return String(localized: "Text export") + " · " + draft.preview.textFormat.choice.name
        case .appearance:
            let system = draft.preview.settings.appAppearance == .system ? String(localized: "System") + " · " : ""
            return system + (dark ? String(localized: "Dark appearance") : String(localized: "Light appearance"))
        default: return history.scene.title
        }
    }

    @ViewBuilder private var sample: some View {
        if slide == .appearance {
            SampleAppearancePair(chosen: dark ? .dark : .light) { enlarged = true }
        } else {
            let wide = slide == .save || history.scene.layout == .strip
            SetupPreviewFrame(title: caption, inset: wide ? 15 : 18, enlarge: { enlarged = true }) { largeSample }
        }
    }

    @ViewBuilder private var largeSample: some View {
        switch slide {
        case .save:
            ScaledSample(canvas: SampleSaveWindow.canvas) {
                SampleSaveWindow(format: draft.preview.textFormat,
                                 defaultFolder: draft.preview.settings.exportFolderBookmark.isEmpty)
                    .paperNestAppearance(draft.preview.settings.appAppearance)
                    .environment(\.colorScheme, dark ? .dark : .light)
            }
        case .appearance:
            SampleAppearancePair(chosen: dark ? .dark : .light) {}
        default:
            let shown = history
            SampleHistory(snapshot: shown.snapshot, scene: shown.scene, canPaste: session.tour.canPaste())
        }
    }
}
#endif
