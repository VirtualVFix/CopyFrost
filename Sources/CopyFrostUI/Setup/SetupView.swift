// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyFrostCore

@MainActor
final class SetupWindow: NSWindow {
    /// Runs once for the red button and for Skip. Finish clears it first.
    var onCancel: (() -> Void)?
    var pendingCommit: GuideCommit?
    private let stepCount = NSTextField(labelWithString: "")

    /// The label holds only its text. It stays in the title bar when a lock takes the content away.
    func addStepCount() {
        let holder = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 28))
        stepCount.font = .systemFont(ofSize: 12, weight: .medium)
        stepCount.alignment = .right
        stepCount.setAccessibilityIdentifier("setup.stepCount")
        stepCount.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(stepCount)
        NSLayoutConstraint.activate([
            stepCount.trailingAnchor.constraint(equalTo: holder.trailingAnchor, constant: -13),
            stepCount.leadingAnchor.constraint(greaterThanOrEqualTo: holder.leadingAnchor),
            stepCount.centerYAnchor.constraint(equalTo: holder.centerYAnchor)
        ])
        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = holder
        accessory.layoutAttribute = .trailing
        addTitlebarAccessoryViewController(accessory)
    }

    func showStepCount(_ text: String, color: NSColor) {
        if stepCount.stringValue != text {
            stepCount.stringValue = text
            // The title bar takes the width from the holder and cuts what is wider.
            stepCount.superview?.setFrameSize(NSSize(width: max(100, ceil(stepCount.intrinsicContentSize.width) + 13), height: 28))
        }
        stepCount.textColor = color
    }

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

/// A finished step is every step before the current one.
enum SetupStepMark: Equatable {
    case done, current, next

    static let doneFill = Color(.sRGB, red: 39/255, green: 151/255, blue: 80/255)

    init(_ step: SetupStep, current: SetupStep) {
        self = step == current ? .current : step.rawValue < current.rawValue ? .done : .next
    }

    func label(for step: SetupStep) -> String {
        switch self {
        case .done: String(localized: "Back to \(step.longTitle)")
        case .current: String(localized: "Current step, \(step.longTitle)")
        case .next: String(localized: "Go to \(step.longTitle)")
        }
    }

    /// The green check is a picture, so VoiceOver gets the same news as a value.
    var value: String { self == .done ? String(localized: "Finished") : "" }
}

@MainActor
@Observable
final class SetupSession {
    var draft: SetupDraft
    let commit = GuideCommit()
    var needsConfirmation = false
    /// What the pending proposal weakens.
    private(set) var privacyEffects: [String] = []
    private let catalog: SetupCatalog
    private let snapshot: () -> SetupSnapshot
    private let readStatus: () -> SetupStatus
    private(set) var status: SetupStatus
    /// The saved appearance. The draft's choice shows in the sample and applies with Finish.
    private(set) var appearance: AppearanceChoice
    private let onLaunchAtLogin: @MainActor (Bool) -> Void
    private let onFinish: @MainActor (SetupSnapshot) async -> Bool
    private let onSuccess: @MainActor () -> Void

    init(draft: SetupDraft, catalog: SetupCatalog, snapshot: @escaping () -> SetupSnapshot,
         status: @escaping () -> SetupStatus = { SetupStatus() },
         onLaunchAtLogin: @escaping @MainActor (Bool) -> Void = { _ in },
         onFinish: @escaping @MainActor (SetupSnapshot) async -> Bool,
         onSuccess: @escaping @MainActor () -> Void) {
        self.draft = draft
        self.catalog = catalog
        self.snapshot = snapshot
        readStatus = status
        self.status = status()
        appearance = snapshot().settings.appAppearance
        self.onLaunchAtLogin = onLaunchAtLogin
        self.onFinish = onFinish
        self.onSuccess = onSuccess
    }

    // Settings and capture consent live outside this window's observation graph.
    private var reviewRevision = 0

    func refreshFromSettings() {
        // These display preferences belong to Settings. They can change while setup
        // is open and must not overwrite the owner's independent Layout choices.
        let live = snapshot().settings
        if appearance != live.appAppearance { appearance = live.appAppearance }
        draft.value.settings.iconAppearance = live.iconAppearance
        draft.value.settings.captureAnimationEnabled = live.captureAnimationEnabled
        draft.value.settings.captureAnimationCategories = live.captureAnimationCategories
        if draft.step == .review { reviewRevision &+= 1 }
    }

    /// Pause and Accessibility change outside this window too.
    func refreshStatus() {
        let current = readStatus()
        if current != status { status = current }
    }

    var reviewSnapshot: SetupSnapshot {
        _ = reviewRevision
        return draft.finished(over: snapshot(), catalog: catalog)
    }

    var savedSnapshot: SetupSnapshot {
        _ = reviewRevision
        return snapshot()
    }

    /// Settings shows the same saved choice, so the draft never holds it. Nil when a login item
    /// is not up to this setup.
    var launchAtLogin: Bool? {
        draft.firstRun && status.offersLogin ? savedSnapshot.settings.launchAtLogin : nil
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard launchAtLogin != nil, !commit.pending else { return }
        onLaunchAtLogin(enabled)
        reviewRevision &+= 1
    }

    var displayedSnapshot: SetupSnapshot {
        draft.step == .review ? reviewSnapshot : draft.value
    }

    func submit(confirmed: Bool = false) {
        guard draft.step == .review, !commit.pending else { return }
        let current = snapshot()
        let proposal = draft.finished(over: current, catalog: catalog)
        if !confirmed && proposal.settings.weakensProtection(from: current.settings) {
            privacyEffects = proposal.privacyEffects(from: current.settings)
            needsConfirmation = true
            return
        }
        commit.submit({ [snapshot, onFinish] in
            guard snapshot() == current else { return false }
            return await onFinish(proposal)
        }, accepted: onSuccess)
    }
}

/// A transparent title bar shows the window's own color, with the step at its right end.
private struct WindowChrome: View {
    let stepCount: String
    @Environment(\.paperNestPalette) private var palette

    private struct Fill: NSViewRepresentable {
        let color: Color
        let ink: Color
        let stepCount: String

        final class Attachment: NSView {
            var apply: (NSWindow) -> Void = { _ in } { didSet { applyToWindow() } }

            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                applyToWindow()
            }

            private func applyToWindow() {
                if let window { apply(window) }
            }
        }

        func makeNSView(context: Context) -> Attachment { Attachment() }
        func updateNSView(_ view: Attachment, context: Context) {
            view.apply = { [color, ink, stepCount] window in
                window.backgroundColor = NSColor(color)
                (window as? SetupWindow)?.showStepCount(stepCount, color: NSColor(ink))
            }
        }
    }

    var body: some View {
        Fill(color: palette.chrome, ink: palette.dim, stepCount: stepCount).accessibilityHidden(true)
    }
}

public struct SetupView: View {
    @Bindable private(set) var session: SetupSession
    private let library: SetupCatalog
    private let skip: () -> Void
    /// An activity, filter or transform ID, depending on the step.
    @State private var example: String?
    @State private var help = false
    @State private var enlarged = false
    @State private var afterLock = false
    @State private var recording = true
    @State private var reviewScene = SetupScene.history
    @State private var reviewFocus = SettingsPartFocus()
    @FocusState private var focus: SetupStep?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// This view sets the appearance for everything below it, so it can't read its own palette there.
    private var palette: PaperNestPalette {
        PaperNestPalette(session.appearance, system: scheme, contrast: contrast, reduceTransparency: reduceTransparency)
    }

    private var draft: SetupDraft {
        get { session.draft }
        nonmutating set { session.draft = newValue }
    }

    private init(session: SetupSession, catalog: SetupCatalog, skip: @escaping () -> Void) {
        self.session = session
        library = catalog
        self.skip = skip
    }

    /// Everything on screen reads this one, so a hidden name has no other way in.
    private var catalog: SetupCatalog { session.status.namesHidden ? library.hidingCustomNames : library }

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

    /// What closing the window would hand back. A lock takes the window away without closing it.
    public static func closedDraft(in window: NSWindow?) -> SetupDraft? {
        (window?.contentView as? NSHostingView<SetupView>)?.rootView.session.draft.closed()
    }

    public static func refreshStatus(in window: NSWindow?) {
        (window?.contentView as? NSHostingView<SetupView>)?.rootView.session.refreshStatus()
    }

    public static func makeWindow(
        catalog: SetupCatalog, snapshot: @escaping () -> SetupSnapshot,
        status: @escaping () -> SetupStatus = { SetupStatus() }, firstRun: Bool = false, resume: SetupDraft? = nil,
        onLaunchAtLogin: @escaping @MainActor (Bool) -> Void = { _ in },
        onFinish: @escaping @MainActor (SetupSnapshot) async -> Bool, onSkip: @escaping (SetupDraft) -> Void,
        onCancel: @escaping (SetupDraft?) -> Void = { _ in }
    ) -> NSWindow {
        let current = snapshot()
        let draft = resume?.resumed(over: current) ??
            SetupDraft(snapshot: current, catalog: catalog, firstRun: firstRun)
        let size = GuideWindow.fitted(GuideWindow.setup)
        let window = SetupWindow(contentRect: NSRect(origin: .zero, size: size),
                                 styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = String(localized: "Set Up CopyFrost")
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.addStepCount()
        window.isReleasedWhenClosed = false
        let session = SetupSession(draft: draft, catalog: catalog, snapshot: snapshot, status: status,
                                   onLaunchAtLogin: onLaunchAtLogin, onFinish: onFinish) {
            [weak window] in
            window?.onCancel = nil
            window?.close()
        }
        window.pendingCommit = session.commit
        // Only the Skip button skips. The red button leaves a first run pending and hands its draft back.
        window.onCancel = { onCancel(session.draft.closed()) }
        let view = SetupView(session: session, catalog: catalog, skip: { [weak window] in
            if let saved = session.draft.skipped() { window?.onCancel = { onSkip(saved) } }
            window?.close()
        })
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(size)
        CopyFrostAppearance.prepare(window)
        WindowPlacement.center(window)
        return window
    }

    public var body: some View {
        VStack(spacing: 0) {
            progress.padding(.horizontal, 16).padding(.top, 13)
            VStack(alignment: .leading, spacing: 13) {
                heading.frame(minHeight: 77)
                SetupColumns {
                    Group {
                        // The shortcut list scrolls by itself.
                        if draft.step.library != nil {
                            options.accessibilityElement(children: .contain)
                        } else {
                            // The room around the choices keeps shadows and focus rings whole.
                            ScrollView {
                                options.padding(4).frame(maxWidth: .infinity, alignment: .leading)
                            }.padding(-4)
                        }
                    }
                    .accessibilityIdentifier("setup.options")
                    .id(draft.step)
                } preview: {
                    preview.id(draft.step)
                }
            }.padding(.horizontal, GuideWindow.inset).padding(.vertical, draft.step == .layout ? 14 : 13)
            footer.guideFooter(inset: GuideWindow.inset)
        }
        .disabled(session.commit.pending)
        .background { WindowPlate() }
        .background(WindowChrome(stepCount: stepCount))
        .background(ProtectedWindowAttachment())
        .question(isPresented: $session.needsConfirmation, ask: {
            .question(String(localized: "Confirm privacy changes"), session.privacyEffects.asSentences,
                      choices: [String(localized: "Verify and apply")])
        }, onConfirm: { session.submit(confirmed: true) })
        .sheet(isPresented: $help) {
            SetupHelpSheet(help: SetupHelp(draft.step, draft: draft, catalog: catalog, status: session.status)) {
                help = false
            }
            .background { PaperNestFill(role: \.plate) }
        }
        .onChange(of: example) { _, id in
            guard let id, let list = draft.step.library,
                  let name = catalog[list].first(where: { $0.id == id })?.name else { return }
            var words = AttributedString(String(localized: "Example for \(name)"))
            words.accessibilitySpeechAnnouncementPriority = .low
            AccessibilityNotification.Announcement(words).post()
        }
        .sheet(isPresented: $enlarged) {
            SetupEnlargedPreview(close: { enlarged = false }) { sample }
        }
        .paperNestAppearance(session.appearance)
    }

    private var progress: some View {
        HStack(spacing: 0) {
            ForEach(SetupStep.allCases, id: \.self) { step in
                let mark = SetupStepMark(step, current: draft.step)
                Button { visit(step) } label: {
                    VStack(spacing: 5) {
                        HStack(spacing: 4) {
                            track(hidden: step == .activities, complete: mark != .next)
                            ZStack {
                                switch mark {
                                case .done:
                                    Circle().fill(SetupStepMark.doneFill)
                                    Image(systemName: "checkmark").foregroundStyle(.white).fontWeight(.bold)
                                case .current:
                                    Circle().fill(Color.accentColor)
                                    Text(String(step.rawValue + 1)).foregroundStyle(.white)
                                case .next:
                                    Circle().fill(palette.panel).strokeBorder(palette.edge)
                                    Text(String(step.rawValue + 1)).foregroundStyle(palette.dim)
                                }
                            }
                            .font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
                            .frame(width: 22, height: 22)
                            // The check mark symbol would mark the whole button as selected.
                            .accessibilityHidden(true)
                            track(hidden: step == .review, complete: mark == .done)
                        }
                        Text(step.title).font(.system(size: 11.5, weight: mark == .current ? .semibold : .medium))
                            .foregroundStyle(mark == .next ? palette.dim : palette.link)
                    }.padding(.bottom, 6).frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($focus, equals: step)
                .accessibilityLabel(mark.label(for: step))
                .accessibilityValue(mark.value)
                .accessibilityAddTraits(mark == .current ? .isSelected : [])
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
        .accessibilityValue(draft.step.longTitle + " · " + stepCount)
    }

    private var stepCount: String {
        let number = draft.step.rawValue + 1, total = SetupStep.allCases.count
        return String(localized: "Step \(number) of \(total)")
    }

    private func track(hidden: Bool, complete: Bool) -> some View {
        Rectangle().fill(complete ? Color.accentColor : palette.edge)
            .frame(height: 2).opacity(hidden ? 0 : 1)
    }

    private func visit(_ step: SetupStep) {
        draft.visit(step)
        example = nil
        help = false
        afterLock = false
    }

    private var heading: some View {
        GuideHeading(title: draft.step.heading,
                     detail: draft.step.detail(firstRun: draft.firstRun, status: session.status)) {
            CopyFrostMark(appearance: draft.value.settings.iconAppearance == .system
                          ? draft.value.settings.appAppearance : draft.value.settings.iconAppearance)
                .frame(width: 56, height: 56).accessibilityHidden(true)
        } accessory: {
            Button { help.toggle() } label: {
                HStack(spacing: 4) {
                    GuideGlyph("info.circle")
                    Text("How it works").font(.system(size: 12, weight: .medium))
                }
            }
            .buttonStyle(.link).foregroundStyle(palette.link)
            .accessibilityLabel("How it works")
            .accessibilityIdentifier("setup.help")
        } extra: {
            if let library = draft.step.library {
                let context = draft.context(library, catalog: catalog)
                HStack(spacing: 10) {
                    (Text(context.lead).foregroundStyle(palette.dim) + Text(context.name).fontWeight(.semibold)
                        + Text(context.tail).foregroundStyle(palette.dim))
                        .lineLimit(1).truncationMode(.tail)
                        .accessibilityIdentifier("setup.context")
                    Button("Change activities") { visit(.activities) }.buttonStyle(.link)
                        .accessibilityIdentifier("setup.changeActivities")
                }.font(.system(size: 12)).lineLimit(1)
            }
        }
    }

    @ViewBuilder private var options: some View {
        switch draft.step {
        case .activities:
            VStack(alignment: .leading, spacing: 15) {
                SetupActivityTiles(choices: catalog.activities.map(\.choice), selected: draft.value.activities) { id in
                    draft.toggleActivity(id, catalog: catalog)
                    example = nil
                }
                activitySummary
            }
            .padding(.top, 1)
        case .filters, .transforms:
            SetupPinEditor(draft: $session.draft, example: $example, catalog: catalog,
                           library: draft.step == .filters ? .filters : .transforms)
        case .layout, .capture, .privacy:
            SetupPreferences(value: $session.draft.value, step: draft.step, status: session.status)
        case .review: review
        }
    }

    private var activitySummary: some View {
        let ids = draft.value.activities
        let basic = draft.startsFromBasic
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Text(!ids.isEmpty ? activity.name : basic ? catalog.basic.choice.name : String(localized: "Current setup")).font(.system(size: 13, weight: .semibold))
                if ids.count > 1 { SettingsBadge(text: String(localized: "\(ids.count) selected"), color: .accentColor) }
                Spacer()
                switch draft.activityAction {
                case .restore:
                    Button("Restore choices") { draft.restore(); example = nil }.buttonStyle(.link)
                        .accessibilityIdentifier("setup.restoreChoices")
                case .useBasic:
                    Button("Use Basic") { draft.useBasic(catalog); example = nil }.buttonStyle(.link)
                        .accessibilityIdentifier("setup.useBasic")
                case .isDefault:
                    SettingsBadge(text: String(localized: "Default"), color: .accentColor)
                }
            }.frame(minHeight: 22)
            Text(!ids.isEmpty ? activity.description : basic ? Self.basicNote :
                 String(localized: "Keep your current filter and transform lists or select an activity."))
                .font(.system(size: 12)).lineSpacing(2).foregroundStyle(palette.dim).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 2)
    }

    static let basicNote = String(localized: "No activities selected. Basic starts with everyday copies like text, links and photos. Choose any activities above to tailor the next two steps.")

    private var activity: SetupChoice {
        (example ?? draft.value.activities.last).flatMap { catalog.activity($0)?.choice } ?? catalog.basic.choice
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

    private var privacySample: SetupPrivacySample? {
        scene != .privacy ? nil :
            SetupPrivacySample(session.displayedSnapshot.settings, afterLock: afterLock, recording: recording)
    }

    private var history: SampleHistoryScene {
        let subject: SampleHistoryScene.Subject = switch scene {
        case .transforms: .transforms(draft.step == .transforms ? example : nil)
        case .filters: .filters(draft.step == .filters ? example : nil)
        default: .layout
        }
        // Outside the first step `example` is a filter or a transform.
        let shown = draft.step == .activities ? activity.id : draft.value.activities.last ?? catalog.basic.id
        return SampleHistoryScene(session.displayedSnapshot, catalog: catalog, subject: subject, activity: shown)
    }

    @ViewBuilder private var sample: some View {
        switch scene {
        case .capture, .privacy:
            ScaledSample(canvas: SetupSampleWindow.size) {
                SetupSampleWindow(snapshot: session.displayedSnapshot, status: session.status, privacy: privacySample)
            }
        default:
            SampleHistory(snapshot: session.displayedSnapshot, scene: history, canPaste: session.status.canPaste)
        }
    }

    /// Names what the sample shows, for the caption and for the button that enlarges it.
    private var previewTitle: String {
        switch scene {
        case .capture: return String(localized: "History preview")
        case .privacy: return privacySample?.title ?? ""
        default: return history.title
        }
    }

    private var preview: some View {
        VStack(spacing: 0) {
            SetupPreviewFrame(title: previewTitle, inset: previewInset, enlarge: { enlarged = true }) { sample }
            caption.padding(.top, 7)
            if draft.step == .review {
                SettingsSegments(values: [SetupScene.history, .transforms, .capture, .privacy], selection: reviewScene,
                                 label: Text("Review example"), focus: reviewFocus, compact: true, inset: 9,
                                 identifier: { "setup.review.scene.\($0)" },
                                 choose: { reviewScene = $0 }) { scene in
                    Text(Self.reviewName(scene))
                }
                .fixedSize().padding(.top, 8)
            }
            previewNote.padding(.horizontal, 1).padding(.top, noteGap)
        }.frame(maxHeight: .infinity, alignment: .top)
    }

    /// Quick strip is wide and low, so it gets the full width of the ground.
    private var previewInset: CGFloat {
        switch scene {
        case .capture, .privacy: 18
        default: history.layout == .strip ? 15 : 18
        }
    }

    private var noteGap: CGFloat {
        switch draft.step {
        case .activities: 6
        case .review: 7
        default: 9
        }
    }

    private static func reviewName(_ scene: SetupScene) -> String {
        switch scene {
        case .transforms: String(localized: "Transforms")
        case .capture: String(localized: "Capture")
        case .privacy: String(localized: "Privacy")
        default: String(localized: "History")
        }
    }

    private var caption: some View {
        Group {
            if scene == .privacy {
                HStack(spacing: 8) {
                    // The sample carries its own title, so long controls take the room of this one.
                    ViewThatFits(in: .horizontal) {
                        captionTitle
                        Color.clear.frame(width: 0, height: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) { privacyControls }.fixedSize().layoutPriority(1)
                }
            } else {
                HStack(spacing: 8) {
                    captionTitle
                    if draft.step == .activities && draft.value.activities.count > 1 {
                        Spacer(minLength: 0)
                        MenuField(String(localized: "Preview activity"), selection: Binding(get: { activity.id }, set: { example = $0 }),
                                  choices: draft.value.activities.compactMap { id in
                                      catalog.activity(id).map { (id, $0.choice.name) }
                                  }, height: 24)
                            .fixedSize()
                            .accessibilityIdentifier("setup.preview.activity")
                    } else if scene == .capture {
                        Spacer(minLength: 0)
                        Text("Example only")
                    }
                }
            }
        }
        .font(.system(size: 12)).foregroundStyle(palette.dim)
        .frame(maxWidth: .infinity, minHeight: 25)
    }

    private var captionTitle: some View {
        Text(previewTitle).lineLimit(1).accessibilityIdentifier("setup.preview.caption")
    }

    @ViewBuilder private var privacyControls: some View {
        Button { afterLock.toggle() } label: {
            Text(afterLock ? String(localized: "Back to preview") : String(localized: "Test Mac lock")).foregroundStyle(palette.dim)
        }
            .buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 25, minWidth: 96))
            .accessibilityIdentifier(afterLock ? "setup.privacy.endTest" : "setup.privacy.testLock")
        if !afterLock {
            Text("Recording").lineLimit(1).accessibilityHidden(true)
            Toggle("Simulate recording detection", isOn: $recording)
                .labelsHidden().toggleStyle(.switch).controlSize(.large)
                .tint(SettingsSwitch.tint(scheme, contrast))
                .accessibilityIdentifier("setup.privacy.recordingExample")
        }
    }

    @ViewBuilder private var previewNote: some View {
        switch draft.step {
        case .activities:
            VStack(spacing: 5) {
                Text("\(draft.value.filters.ids.count) filters").fontWeight(.semibold)
                    + Text(" · ").foregroundStyle(palette.dim)
                    + Text("\(draft.value.transforms.ids.count) transforms").fontWeight(.semibold)
                Text("Filters find copies. Transforms prepare a new version to use.")
                    .font(.system(size: 11.5)).foregroundStyle(palette.dim)
            }
            .font(.system(size: 12)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        case .review:
            note(session.status.finishNote).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        case .layout: leading(draft.value.layoutHint(canPaste: session.status.canPaste))
        case .capture:
            leading(draft.value.settings.proxyPolicy.largeFilesEnabled ?
                String(localized: "A proxy saves disk space. Keep the original file available to paste or export it.") :
                String(localized: "A full copy uses more space and stays available if the original moves."))
        case .privacy: leading(privacyWarning)
        case .filters: leading(history.matchNote)
        case .transforms:
            leading(String(localized: "Pin built-in or custom actions to show them first for matching items. Pinning an action never runs it."))
        }
    }

    private func leading(_ text: String) -> some View { note(text).frame(maxWidth: .infinity, alignment: .leading) }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).lineSpacing(1.5).foregroundStyle(palette.dim).fixedSize(horizontal: false, vertical: true)
    }

    private var privacyWarning: String {
        let settings = draft.value.settings
        if afterLock {
            return settings.lockOnScreenLock
                ? String(localized: "You’ll need to unlock CopyFrost separately after unlocking your Mac.")
                : String(localized: "Locking macOS won’t lock CopyFrost. Your separate auto-lock timer still applies.")
        }
        return settings.recordingMode == .manualMask ?
            String(localized: "The eye button reveals one item. Manual masking also works when detection misses a recording.") :
            String(localized: "Some recorders ignore exclusion. Check your recording before sharing it.")
    }

    private var review: some View {
        let value = session.displayedSnapshot
        let login = session.launchAtLogin.map { shown in
            Binding(get: { session.launchAtLogin ?? shown }, set: { session.setLaunchAtLogin($0) })
        }
        return SetupReview(snapshot: value, saved: session.savedSnapshot, catalog: catalog,
                           canPaste: session.status.canPaste, launchAtLogin: login, edit: visit)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Skip setup", action: skip).buttonStyle(ReviewButtonStyle(minWidth: 100))
                // On a first run Skip starts saving, so a stray Escape must not press it.
                .keyboardShortcut(draft.firstRun ? nil : .cancelAction)
                .accessibilityHint(!draft.firstRun ? String(localized: "Close without changing settings.") : session.status.startsSaving ?
                                   String(localized: "Start saving new copies with your current settings and resume setup later.") :
                                   String(localized: "Keep your current settings and resume setup later."))
                .accessibilityIdentifier("setup.skip")
            Spacer()
            if session.commit.rejected {
                Text("Couldn’t apply setup. Your choices are still here.")
                    .foregroundStyle(.secondary).font(.callout)
                    .accessibilityIdentifier("setup.commit.error")
            }
            if draft.step != .activities {
                Button("Back") { visit(draft.step.offset(-1)) }.accessibilityIdentifier("setup.back")
                    .buttonStyle(ReviewButtonStyle(minWidth: 82))
            }
            Button(session.commit.pending ? String(localized: "Applying…") :
                    draft.step != .review ? String(localized: "Continue") :
                    draft.firstRun ? String(localized: "Finish setup") : String(localized: "Apply changes")) {
                guard draft.step == .review else { visit(draft.step.offset(1)); return }
                session.submit()
            }
            .buttonStyle(ReviewButtonStyle(primary: true, minWidth: 94))
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("setup.continue")
        }.buttonStyle(ReviewButtonStyle())
    }
}
#endif
