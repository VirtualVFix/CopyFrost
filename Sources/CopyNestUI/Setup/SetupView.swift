// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyNestCore

@MainActor
private final class SetupWindow: NSWindow {
    var onCancel: (() -> Void)?
    var pendingCommit: GuideCommit?

    override func orderOut(_ sender: Any?) {
        pendingCommit?.cancel()
        super.orderOut(sender)
    }

    override func close() {
        pendingCommit?.cancel()
        let cancel = onCancel
        onCancel = nil
        super.close()
        cancel?()
    }
}

@MainActor
@Observable
final class SetupSession {
    var draft: SetupDraft
    let commit = GuideCommit()
    var needsConfirmation = false
    private let catalog: SetupCatalog
    private let snapshot: () -> SetupSnapshot
    private let onFinish: @MainActor (SetupSnapshot) async -> Bool
    private let onSuccess: @MainActor () -> Void

    init(draft: SetupDraft, catalog: SetupCatalog, snapshot: @escaping () -> SetupSnapshot,
         onFinish: @escaping @MainActor (SetupSnapshot) async -> Bool,
         onSuccess: @escaping @MainActor () -> Void) {
        self.draft = draft
        self.catalog = catalog
        self.snapshot = snapshot
        self.onFinish = onFinish
        self.onSuccess = onSuccess
    }

    // Settings and capture consent live outside this window's observation graph.
    private var reviewRevision = 0

    func refreshFromSettings() {
        // These display preferences belong to Settings. They can change while setup
        // is open and must not overwrite the owner's independent Layout choices.
        let live = snapshot().settings
        draft.value.settings.iconAppearance = live.iconAppearance
        draft.value.settings.captureAnimationEnabled = live.captureAnimationEnabled
        draft.value.settings.captureAnimationCategories = live.captureAnimationCategories
        if draft.step == .review { reviewRevision &+= 1 }
    }

    var reviewSnapshot: SetupSnapshot {
        _ = reviewRevision
        return draft.finished(over: snapshot(), catalog: catalog)
    }

    var displayedSnapshot: SetupSnapshot {
        draft.step == .review ? reviewSnapshot : draft.value
    }

    func submit(confirmed: Bool = false) {
        guard draft.step == .review, !commit.pending else { return }
        let current = snapshot()
        let proposal = draft.finished(over: current, catalog: catalog)
        if !confirmed && proposal.settings.weakensProtection(from: current.settings) {
            needsConfirmation = true
            return
        }
        commit.submit({ [snapshot, onFinish] in
            guard snapshot() == current else { return false }
            return await onFinish(proposal)
        }, accepted: onSuccess)
    }
}

public struct SetupView: View {
    @Bindable private(set) var session: SetupSession
    private let catalog: SetupCatalog
    private let skip: () -> Void
    @State private var example: SetupChoice?
    @State private var help = false
    @State private var enlarged = false
    @State private var afterLock = false
    @State private var recording = true
    @State private var reviewScene = SetupScene.history
    @FocusState private var focus: SetupStep?

    private var draft: SetupDraft {
        get { session.draft }
        nonmutating set { session.draft = newValue }
    }

    private init(session: SetupSession, catalog: SetupCatalog, skip: @escaping () -> Void) {
        self.session = session
        self.catalog = catalog
        self.skip = skip
    }

    /// Keep a retained first-run draft and an open guide in sync, without applying the
    /// draft's other settings or retaining any data from a different session.
    public static func updateMenuIconPreset(
        _ preset: MenuIconPreset, retained: inout SetupDraft?, window: NSWindow?
    ) {
        retained?.receiveMenuIconPreset(preset)
        let guide = (window?.contentView as? NSHostingView<SetupView>)?.rootView
        guide?.session.draft.receiveMenuIconPreset(preset)
    }

    public static func refreshFromSettings(in window: NSWindow?) {
        (window?.contentView as? NSHostingView<SetupView>)?.rootView.session.refreshFromSettings()
    }

    public static func makeWindow(
        catalog: SetupCatalog, snapshot: @escaping () -> SetupSnapshot,
        firstRun: Bool = false, resume: SetupDraft? = nil,
        onFinish: @escaping @MainActor (SetupSnapshot) async -> Bool, onSkip: @escaping (SetupDraft) -> Void,
        onCancel: @escaping () -> Void = {}
    ) -> NSWindow {
        let current = snapshot()
        let draft = resume?.resumed(over: current) ??
            SetupDraft(snapshot: current, catalog: catalog, firstRun: firstRun)
        let window = SetupWindow(contentRect: NSRect(origin: .zero, size: guideSize),
                                 styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Set Up CopyFrost"
        window.isReleasedWhenClosed = false
        let session = SetupSession(draft: draft, catalog: catalog, snapshot: snapshot, onFinish: onFinish) {
            [weak window] in
            window?.onCancel = nil
            window?.close()
        }
        window.pendingCommit = session.commit
        window.onCancel = {
            if let saved = session.draft.skipped() { onSkip(saved) } else { onCancel() }
        }
        let view = SetupView(session: session, catalog: catalog, skip: { [weak window] in window?.close() })
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(guideSize)
        CopyFrostAppearance.prepare(window)
        window.center()
        return window
    }

    static var guideSize: NSSize {
        let screen = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1280, height: 740)
        return NSSize(width: min(990, screen.width - 40), height: min(650, screen.height - 65))
    }

    public var body: some View {
        VStack(spacing: 0) {
            progress.padding(.horizontal, 22).padding(.vertical, 16)
            Divider()
            VStack(alignment: .leading, spacing: 16) {
                heading
                HStack(alignment: .top, spacing: 26) {
                    ScrollView {
                        options.padding(4).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("setup.options")
                    .id(draft.step).frame(maxWidth: .infinity)
                    ScrollView {
                        preview.padding(10).frame(maxWidth: .infinity)
                    }.id(draft.step).frame(maxWidth: .infinity)
                }
            }.padding(.horizontal, 23).padding(.vertical, 17)
            Divider()
            footer.padding(.horizontal, 24).padding(.vertical, 15)
        }
        .disabled(session.commit.pending)
        .background(ProtectedWindowAttachment())
        .alert("Reduce protection?", isPresented: $session.needsConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Apply changes") { session.submit(confirmed: true) }
        } message: {
            Text("These changes reduce protection for History or secrets. You may need to authenticate.")
        }
        .sheet(isPresented: $enlarged) {
            VStack {
                ScrollView { illustration.padding(22) }
                Button("Done") { enlarged = false }.keyboardShortcut(.defaultAction)
            }
            .padding().frame(width: 610, height: 480).background(ProtectedWindowAttachment())
        }
    }

    private var progress: some View {
        HStack(spacing: 0) {
            ForEach(SetupStep.allCases, id: \.self) { step in
                let current = draft.step == step
                Button { visit(step) } label: {
                    VStack(spacing: 5) {
                        HStack(spacing: 4) {
                            track(hidden: step == .activities, complete: step.rawValue <= draft.step.rawValue)
                            ZStack {
                                Circle().fill(current ? Color.accentColor : Color.primary.opacity(0.08))
                                if step.rawValue < draft.step.rawValue {
                                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                } else {
                                    Text(String(step.rawValue + 1)).foregroundStyle(current ? Color.white : .primary)
                                }
                            }.frame(width: 25, height: 25)
                            track(hidden: step == .review, complete: step.rawValue < draft.step.rawValue)
                        }
                        Text(step.title).font(.caption.weight(current ? .bold : .medium))
                    }.frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($focus, equals: step)
                .accessibilityLabel((current ? "Current step, " : step.rawValue < draft.step.rawValue ?
                                     "Back to " : "Go to ") + step.title)
                .accessibilityIdentifier("setup.step.\(step.rawValue + 1)")
                .onKeyPress(keys: [.leftArrow, .rightArrow, .home, .end]) { key in
                    switch key.key {
                    case .home: focus = .activities
                    case .end: focus = .review
                    case .leftArrow: focus = step.offset(-1)
                    default: focus = step.offset(1)
                    }
                    return .handled
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Setup progress")
    }

    private func track(hidden: Bool, complete: Bool) -> some View {
        Rectangle().fill(complete ? Color.accentColor : Color.secondary.opacity(0.25))
            .frame(height: 2).opacity(hidden ? 0 : 1)
    }

    private func visit(_ step: SetupStep) {
        draft.visit(step)
        example = nil
        help = false
        afterLock = false
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(draft.step.heading).font(.system(size: 21, weight: .bold)).accessibilityAddTraits(.isHeader)
                Button("How it works", systemImage: "info.circle") { help.toggle() }
                    .buttonStyle(.link)
                    .keyboardShortcut(help ? .cancelAction : nil)
                    .accessibilityLabel("How it works")
                    .accessibilityIdentifier("setup.help")
                    .popover(isPresented: $help) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(draft.step.heading).font(.headline)
                            Text(draft.step.help).fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("setup.help.detail")
                        }.padding(18).frame(width: 330)
                            .onExitCommand { help = false }
                    }
                Spacer()
                Text("Step \(draft.step.rawValue + 1) of \(SetupStep.allCases.count)").foregroundStyle(.secondary)
            }
            Text(draft.step.detail).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var options: some View {
        switch draft.step {
        case .activities:
            VStack(alignment: .leading, spacing: 14) {
                SetupCards(choices: catalog.activities.map(\.choice), selected: draft.value.activities) { id in
                    draft.toggleActivity(id, catalog: catalog)
                    example = nil
                }
                HStack {
                    Button("Use Basic") { draft.useBasic(catalog); example = nil }
                        .disabled(draft.canRestore)
                    if draft.canRestore { Button("Restore choices") { draft.restore(); example = nil } }
                }.buttonStyle(ReviewButtonStyle())
                Text(activity.name).font(.headline)
                Text(activity.description).foregroundStyle(.secondary)
            }
        case .filters, .transforms:
            SetupPinEditor(draft: $session.draft, example: $example, catalog: catalog,
                           library: draft.step == .filters ? .filters : .transforms)
        case .layout, .capture, .privacy:
            SetupPreferences(value: $session.draft.value, step: draft.step)
        case .review: review
        }
    }

    private var activity: SetupChoice {
        example ?? draft.value.activities.last.flatMap { catalog.activity($0)?.choice } ?? catalog.basic.choice
    }

    private var scene: SetupScene {
        switch draft.step {
        case .activities, .filters: .filters
        case .transforms: .transforms
        case .layout: .history
        case .capture: .capture
        case .privacy: .privacy
        case .review: reviewScene
        }
    }

    private var illustration: some View {
        SetupIllustration(snapshot: session.displayedSnapshot, catalog: catalog, scene: scene,
                          example: draft.step == .activities ? catalog.filterExample(for: activity) : example,
                          afterLock: afterLock, recording: recording)
    }

    private var preview: some View {
        VStack(spacing: 14) {
            if draft.step == .activities && draft.value.activities.count > 1 {
                Picker("Preview activity", selection: Binding(get: { activity.id }, set: {
                    example = catalog.activity($0)?.choice
                })) {
                    ForEach(draft.value.activities, id: \.self) { id in
                        if let choice = catalog.activity(id)?.choice { Text(choice.name).tag(id) }
                    }
                }
            }
            if draft.step == .review {
                Picker("Review example", selection: $reviewScene) {
                    Text("History").tag(SetupScene.history)
                    Text("Transforms").tag(SetupScene.transforms)
                    Text("Capture").tag(SetupScene.capture)
                    Text("Privacy").tag(SetupScene.privacy)
                }.labelsHidden().pickerStyle(.segmented)
            }
            illustration
            HStack {
                if scene == .privacy {
                    Button(afterLock ? "Back to preview" : "Test Mac lock") { afterLock.toggle() }
                        .buttonStyle(ReviewButtonStyle(compact: true))
                        .accessibilityIdentifier(afterLock ? "setup.privacy.endTest" : "setup.privacy.testLock")
                    if !afterLock { Toggle("Simulate recording", isOn: $recording).font(.caption) }
                }
                Spacer()
                Button("Enlarge", systemImage: "arrow.up.left.and.arrow.down.right") { enlarged = true }
                    .buttonStyle(.link)
            }
            Text("Examples use sample data only.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var review: some View {
        let value = session.displayedSnapshot
        let settings = value.settings
        return VStack(alignment: .leading, spacing: 11) {
            summary("Activities", value.activities.isEmpty ? catalog.basic.choice.name :
                    value.activities.compactMap { catalog.activity($0)?.choice.name }.joined(separator: ", "),
                    .activities, id: "activities")
            summary("History filters", "\(value.filters.ids.count) pins · " +
                    (settings.allowMultipleFilterMatches ? "Multiple matches" : "Best match"), .filters, id: "filters")
            summary("Transforms", "\(value.transforms.ids.count) pins", .transforms, id: "transforms")
            summary("Layout", value.layout.choice.name + " · " + settings.appAppearance.setupChoice.name, .layout, id: "layout")
            summary("Menu bar symbol", settings.menuIconPreset.title, .layout, id: "symbol")
            summary("Capture", value.captureEnabled ? "On · \(settings.maxItems) unpinned + pins" : "Off", .capture, id: "capture")
            summary("Delivery", settings.autoPasteEnabled ? "Paste into last app" : "Copy for ⌘V", .capture, id: "delivery")
            summary("Lock with macOS", settings.lockOnScreenLock ? "On" : "Off", .privacy, id: "lock")
            summary("Secret expiration", settings.categoryTTLs[.credential]?.selectionTitle ?? "Default", .privacy, id: "expiration")
            summary("Recording", settings.recordingMode == .exclude ? "Request exclusion" :
                    settings.recordingMode == .manualMask ? "Manual masking" : "Exclude and mask", .privacy, id: "recording")
        }
    }

    private func summary(_ name: String, _ detail: String, _ destination: SetupStep, id: String) -> some View {
        HStack {
            Text(name).fontWeight(.medium)
            Spacer()
            Text(detail).foregroundStyle(.secondary)
                .accessibilityIdentifier("setup.review." + id)
            Button("Edit") { visit(destination) }.buttonStyle(.link).accessibilityLabel("Edit " + name)
                .accessibilityIdentifier("setup.review.edit." + id)
        }.padding(.bottom, 5)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Skip setup", action: skip)
                // Escape belongs to the help popover while it is open.
                .keyboardShortcut(help ? nil : .cancelAction)
                .accessibilityHint(draft.firstRun ? "Keep your current settings and resume setup later." :
                                    "Close without changing settings.")
                .accessibilityIdentifier("setup.skip")
            Spacer()
            if session.commit.rejected {
                Text("Couldn’t apply setup. Your choices are still here.")
                    .foregroundStyle(.secondary).font(.callout)
                    .accessibilityIdentifier("setup.commit.error")
            }
            Button("Back") { visit(draft.step.offset(-1)) }.disabled(draft.step == .activities)
                .accessibilityIdentifier("setup.back")
            Button(session.commit.pending ? "Applying…" :
                    draft.step != .review ? "Continue" : draft.firstRun ? "Finish setup" : "Apply changes") {
                guard draft.step == .review else { visit(draft.step.offset(1)); return }
                session.submit()
            }
            .buttonStyle(ReviewButtonStyle(primary: true, width: 130))
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("setup.continue")
        }.buttonStyle(ReviewButtonStyle())
    }
}
#endif
