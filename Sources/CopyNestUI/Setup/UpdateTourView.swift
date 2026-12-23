// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyNestCore

public extension WhatsNewTour {
    /// Invalidate a pending reply when the app locks with a retained tour window.
    static func cancelPending(in window: NSWindow?) {
        let host = window?.contentView as? NSHostingView<WhatsNewView>
        host?.rootView.tourSession?.commit.cancel()
    }
}

enum TourAction: Hashable {
    case go(TourSlide), back, next, done, apply, setup

    var identifier: String {
        switch self {
        case .go(let slide): slide.identifier
        case .back: "updates.back"
        case .next: "updates.next"
        case .done: "updates.continue"
        case .apply: "updates.apply"
        case .setup: "updates.setup"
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
    var footer: [TourAction] { [.setup, .back, forward] }
    let applyAction = TourAction.apply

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
        case .done:
            commit.cancel()
            dismiss()
        }
    }
}

struct UpdateTourView<Header: View>: View {
    let session: TourSession
    @Binding var showAfterUpdates: Bool
    let preferenceIdentifier: String
    @ViewBuilder let header: () -> Header
    @State private var enlarged = false
    @FocusState private var focused: Bool

    private var draft: TourDraft { session.draft }
    private var slide: TourSlide { draft.slide }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("What’s New").font(.headline)
                header()
                Spacer()
                Text("\(slide.rawValue + 1) of \(TourSlide.allCases.count)").foregroundStyle(.secondary)
            }
            Divider()
            Text(slide.title).font(.system(size: 23, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(slide.detail).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollView {
                        SetupCards(choices: draft.choices, selected: draft.selected) { id in
                            session.draft.choose(id)
                        }.padding(4)
                    }.id(slide)
                    if slide == .transforms && draft.current.transforms.custom != nil {
                        Button("Custom transforms") { session.draft.chooseCustomTransforms() }
                            .buttonStyle(.link)
                    }
                    if let choice = draft.choice {
                        Text(choice.name).font(.headline)
                        Text(choice.description).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } else if slide == .transforms {
                        Text("Your saved Custom transforms")
                    }
                    if session.commit.rejected {
                        Text("Couldn’t apply this change. Review your choice and try again.")
                            .font(.callout).foregroundStyle(.secondary)
                            .accessibilityIdentifier("updates.commit.error")
                    }
                    HStack {
                        if slide == .filters, let edit = session.tour.onEditFilter {
                            Button("Build a filter…", action: edit).buttonStyle(.link)
                        }
                        Spacer()
                        action(session.applyAction, title: session.commit.pending ? "Applying…" : draft.applied ? "Applied" :
                               draft.change == nil && slide == .filters ? "Pinned" : slide.action)
                            .disabled(draft.applied || draft.change == nil)
                    }
                }.frame(maxWidth: .infinity)
                ScrollView {
                    illustration.padding(12)
                    Button("Enlarge", systemImage: "arrow.up.left.and.arrow.down.right") { enlarged = true }
                        .buttonStyle(.link)
                }.frame(maxWidth: .infinity)
            }
            HStack {
                Spacer()
                ForEach(session.navigation, id: \.self) { command in
                    if case .go(let page) = command {
                        Button { session.perform(command) } label: {
                            Circle().fill(page == slide ? Color.accentColor : Color.secondary.opacity(0.5))
                                .frame(width: 9, height: 9).frame(width: 24, height: 24).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(page.title)
                        .accessibilityIdentifier(command.identifier)
                        .accessibilityAddTraits(page == slide ? .isSelected : [])
                    }
                }
                Spacer()
            }
            Divider()
            HStack(spacing: 10) {
                Toggle("Show after updates", isOn: $showAfterUpdates).toggleStyle(.checkbox)
                    .accessibilityIdentifier(preferenceIdentifier)
                Spacer()
                ForEach(session.footer, id: \.self) { command in
                    switch command {
                    case .setup: action(command, title: "Set Up CopyFrost…")
                    case .back: action(command, title: "Back").disabled(slide == .activities)
                    case .next, .done:
                        action(command, title: command == .done ? "Done" : "Next")
                            .buttonStyle(ReviewButtonStyle(primary: true, width: 82))
                            .keyboardShortcut(.defaultAction)
                    default: EmptyView()
                    }
                }
            }
        }
        .padding(24)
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
            VStack {
                ScrollView { illustration.padding(20) }
                Button("Done") { enlarged = false }.keyboardShortcut(.defaultAction)
            }.padding().frame(width: 610, height: 480).background(ProtectedWindowAttachment())
        }
    }

    private func action(_ command: TourAction, title: String) -> some View {
        Button(title) { session.perform(command) }.accessibilityIdentifier(command.identifier)
    }

    private var illustration: some View {
        let scene: SetupScene
        let example: SetupChoice?
        switch slide {
        case .activities:
            scene = .filters
            example = draft.choice.flatMap { draft.catalog.filterExample(for: $0) }
        case .filters: scene = .filters; example = draft.choice
        case .transforms: scene = .transforms; example = nil
        case .layout: scene = .history; example = nil
        case .save: scene = .save; example = nil
        case .appearance: scene = .appearance; example = nil
        }
        return SetupIllustration(snapshot: draft.preview, catalog: draft.catalog, scene: scene, example: example)
    }
}
#endif
