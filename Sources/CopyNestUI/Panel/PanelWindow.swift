// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import Combine
import SwiftUI
import CopyNestCore

@MainActor
struct StripResize {
    let left: Bool
    let initial: CGRect
    let startX: CGFloat

    func frame(at x: CGFloat, visible: CGRect, layout: StripLayout) -> CGRect {
        let room = left ? initial.maxX - visible.minX : visible.maxX - initial.minX
        let delta = (x - startX).rounded()
        let width = min(room, max(StripLayout.minimumWidth, initial.width + (left ? -delta : delta)))
        let size = layout.size(fitting: visible.size, preferredWidth: width)
        let origin = CGPoint(x: left ? initial.maxX - size.width : initial.minX,
                             y: max(visible.minY, initial.maxY - size.height))
        return CGRect(origin: origin, size: size)
    }
}

/// Borderless floating NSPanel that hosts the ⌥⌘V history view.
@MainActor
public final class PanelWindow: NSPanel {
    private var requestedSize = QuickStripView.fullSize
    private var stripLayout: StripLayout?
    private var stripPeekHeight: CGFloat?
    private var measuredStrip: StripLayout? {
        guard var layout = stripLayout else { return nil }
        if let stripPeekHeight { layout.peekHeight = stripPeekHeight }
        return layout
    }
    /// Where the panel wanted its top edge while a tall Peek had to push it up, and the frame it got instead.
    private var pushed: (top: CGFloat, frame: CGRect)?
    private var stripResize: StripResize?
    private static let stripWidthKey = "history.geometry.stripWidth"
    private static let stripWidthRowsKey = "history.geometry.stripWidthRows"

    /// A width dragged under another row limit was sized for that limit's columns, so it is dropped.
    static func savedStripWidth(limit: Int, defaults: UserDefaults = .standard) -> CGFloat? {
        let width = CGFloat(defaults.double(forKey: stripWidthKey))
        guard width.isFinite, width >= StripLayout.minimumWidth else { return nil }
        if let rows = defaults.object(forKey: stripWidthRowsKey) as? Int, rows != limit {
            defaults.removeObject(forKey: stripWidthKey)
            defaults.removeObject(forKey: stripWidthRowsKey)
            return nil
        }
        defaults.set(limit, forKey: stripWidthRowsKey)
        return width
    }

    static func saveStripWidth(_ width: CGFloat, limit: Int, defaults: UserDefaults = .standard) {
        defaults.set(width, forKey: stripWidthKey)
        defaults.set(limit, forKey: stripWidthRowsKey)
    }
    private let stripEdges = [StripEdge(left: true), StripEdge(left: false)]
    private var mode: PanelDisplayMode { stripLayout == nil ? .full : .strip }
    private var paneEnabled = false
    private var geometryKey: String { paneEnabled ? "history.geometry.wide" : "history.geometry.list" }
    static let splitKey = "history.geometry.split"
    private var rememberedFrame: NSRect? {
        guard let value = UserDefaults.standard.string(forKey: geometryKey) else { return nil }
        let rect = NSRectFromString(value)
        guard rect.width.isFinite, rect.height.isFinite, rect.minX.isFinite, rect.minY.isFinite,
              rect.width >= 330, rect.height >= 420 else { return nil }
        return rect
    }

    public init<Content: View>(rootView: Content) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 560),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        setAccessibilityIdentifier("history.window")
        self.isFloatingPanel = true
        self.level = .floating
        // NOT hidesOnDeactivate: this is an accessory app showing a non-activating panel,
        // so the app is almost always "inactive". hidesOnDeactivate would drop the panel
        // into AppKit's hidden-by-deactivate set once anything (Settings/About) activates
        // the app and it deactivates again; the panel then refuses to surface on
        // makeKeyAndOrderFront while inactive and re-appears on the next activation (i.e.
        // ghosting in alongside the Settings window). Click-away close is done explicitly
        // in resignKey() instead.
        self.hidesOnDeactivate = false
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.isOpaque = false
        self.backgroundColor = .clear
        self.isMovableByWindowBackground = true
        hideWindowButtons()
        // .canJoinAllSpaces and .moveToActiveSpace are mutually exclusive; AppKit
        // throws NSInternalInconsistencyException if both are set. We want the
        // panel on every Space (Spotlight-style utility window), so keep only
        // .canJoinAllSpaces.
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // §6.5: excluded from screen capture; the debug-only opt-in flips to .readOnly.
        CopyFrostAppearance.prepare(self)

        let hosting = NSHostingView(rootView: rootView.onPreferenceChange(StripPeekHeight.self) { [weak self] height in
            Task { @MainActor in
                guard let self, self.stripPeekHeight != height else { return }
                self.stripPeekHeight = height
                if self.stripLayout?.expanded == true, self.stripResize == nil { self.fitToActiveScreen() }
            }
        })
        hosting.sizingOptions = []
        // The panel draws its own title row. A second AppKit title inset clips the last strip row.
        hosting.safeAreaRegions = []
        hosting.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView()
        container.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        self.contentView = container
        for edge in stripEdges {
            container.addSubview(edge)
            edge.translatesAutoresizingMaskIntoConstraints = false
            edge.isHidden = true
            NSLayoutConstraint.activate([
                edge.widthAnchor.constraint(equalToConstant: 7),
                edge.topAnchor.constraint(equalTo: container.topAnchor),
                edge.bottomAnchor.constraint(equalTo: container.bottomAnchor),
                edge.left ? edge.leftAnchor.constraint(equalTo: container.leftAnchor)
                          : edge.rightAnchor.constraint(equalTo: container.rightAnchor)
            ])
        }
        NotificationCenter.default.addObserver(self, selector: #selector(didMovePanel(_:)),
                                               name: NSWindow.didMoveNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(didEndLiveResize(_:)),
                                               name: NSWindow.didEndLiveResizeNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(displayChanged(_:)),
                                               name: NSWindow.didChangeScreenNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(displayChanged(_:)),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    /// AppKit builds the title bar again for a new style, with its buttons visible.
    public override var styleMask: NSWindow.StyleMask {
        didSet { hideWindowButtons() }
    }

    private func hideWindowButtons() {
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(kind)?.isHidden = true
        }
    }

    public func show(near point: NSPoint? = nil) {
        if let point {
            setFrameTopLeftPoint(point)
        } else if mode == .full, let rememberedFrame,
                  NSScreen.screens.contains(where: { $0.visibleFrame.intersects(rememberedFrame) }) {
            setFrameOrigin(rememberedFrame.origin)
        } else {
            center()
        }
        fitToActiveScreen()
        makeKeyAndOrderFront(nil)
    }

    /// Fired after the panel orders out, whatever initiated the hide: the X/⎋ close
    /// (onClose), a successful paste, lockNow, or the resignKey click-away that never
    /// reaches the app delegate. The app wires this to the VM's panelDidHide() so the
    /// pending expiry reload dies with the panel's visibility.
    public var onHide: (() -> Void)?

    /// fix-09 #3: veto the click-away auto-hide while true. The system auth sheet (Touch ID /
    /// password) takes `NSApp.keyWindow` away from the panel, which `resignKey()` cannot tell
    /// apart from a real click-away; without this the panel closes mid-auth and the reveal is
    /// cancelled before the secret ever shows. The app wires this to the VM's
    /// `isAuthenticating`. Defaults to a constant `false` so a panel built without wiring
    /// (every test, and any caller that doesn't need it) behaves exactly as before.
    public var suppressAutoHide: @MainActor () -> Bool = { false }

    public func hide() {
        cancelStripResize()
        OpenMenus.shared.close(from: self)
        orderOut(nil)
        onHide?()
    }

    /// Click-away / focus-loss close. We replace the dropped `hidesOnDeactivate` with an
    /// explicit dismiss: when the panel loses key status and key did NOT move to one of the
    /// panel's own child windows, close it. The check is deferred a turn because the
    /// key-window handoff isn't settled while `resignKey()` runs (NSApp.keyWindow can still
    /// read the old value or nil), which would misfire.
    public override func resignKey() {
        super.resignKey()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible, self.attachedSheet == nil else { return }
            let belongsToPanel = Self.keyWindowBelongsToPanel(NSApp.keyWindow, panel: self)
            if Self.shouldAutoHide(keyBelongsToPanel: belongsToPanel, suppressed: self.suppressAutoHide()) {
                self.hide()
            }
        }
    }

    /// The resignKey close decision, pure so it unit-tests without a real key-window handoff
    /// (unstable under `swift test`, per `keyWindowBelongsToPanel`'s note). Never hide when key
    /// stayed within the panel's own hierarchy, or while the caller has suppressed auto-hide
    /// (the auth sheet is up).
    static func shouldAutoHide(keyBelongsToPanel: Bool, suppressed: Bool) -> Bool {
        !keyBelongsToPanel && !suppressed
    }

    /// True when `keyWindow` is the panel itself or one of its descendant child windows.
    /// The view-options popover (HistoryPanelView) opens as a child window of the panel and
    /// takes key, which would otherwise read as a click-away and dismiss the panel; walking
    /// the `parent` chain back to the panel keeps it open while the popover is up.
    static func keyWindowBelongsToPanel(_ keyWindow: NSWindow?, panel: NSWindow) -> Bool {
        ancestryContains(panel, from: keyWindow) { $0.sheetParent ?? $0.parent }
    }

    /// Generic upward walk: does following `parent` from `start` reach `target`? Pulled out
    /// of the NSWindow specifics so the popover-stays-open logic unit-tests without building
    /// a real window hierarchy (`addChildWindow` is unstable under `swift test`).
    static func ancestryContains<Node: AnyObject>(
        _ target: Node, from start: Node?, parent: (Node) -> Node?
    ) -> Bool {
        var node = start
        while let current = node {
            if current === target { return true }
            node = parent(current)
        }
        return false
    }

    /// Resize the panel in place to `size`, keeping the TOP-LEFT corner fixed so the
    /// panel grows/shrinks downward (the strip and the full panel share a top edge, so
    /// the rows the user is already looking at don't jump), then clamp onto the active
    /// screen's `visibleFrame` so a grown panel never spills off-screen. Multi-monitor
    /// safe: clamps against the screen the panel is currently on, the same active-screen
    /// discipline `center()` / `show(near:)` already follow.
    public func setContentSize(_ size: NSSize, anchoredTopLeft: Bool) {
        requestedSize = size
        fitToActiveScreen(anchoredTopLeft: anchoredTopLeft)
    }

    /// Retain the subscription for the lifetime of the panel. Reapply synchronously before reopening.
    public func observeLayout(of model: HistoryPanelViewModel) -> AnyCancellable {
        if !model.isPanelHidden { configure(for: model) }
        let stripChanges = model.$peekedID
            .combineLatest(model.$historyFull, model.$showSetupReminder, model.$isMaskedForRecording)
            .dropFirst().map { _ in () }.receive(on: RunLoop.main)
        let recordingChanges = model.$isRecordingDetected.dropFirst().map { _ in () }.receive(on: RunLoop.main)
        return model.windowLayoutChanges.merge(with: stripChanges).merge(with: recordingChanges).sink { [weak self, weak model] in
            guard let self, let model, !model.isPanelHidden else { return }
            // Compare against the applied layout, including any synchronous resize before show().
            guard self.stripLayout != Self.layout(for: model) ||
                  self.paneEnabled != model.settings.previewPaneEnabled else { return }
            self.configure(for: model)
        }
    }

    private static func layout(for model: HistoryPanelViewModel) -> StripLayout? {
        guard var layout = model.stripLayout else { return nil }
        layout.expanded = StripLayout.peekedCard(in: model) != nil
        layout.noticeHeight = HistoryNoticeLayout(model).stripHeight
        layout.recording = model.isRecordingDetected && !model.isLocked && !model.isPanelHidden
        return layout
    }

    public func configure(for model: HistoryPanelViewModel) {
        configure(strip: Self.layout(for: model), previewPaneEnabled: model.settings.previewPaneEnabled)
    }

    public func configure(mode: PanelDisplayMode, previewPaneEnabled: Bool, quickStripRows: Int,
                          stripItemCount: Int = 0) {
        let strip = mode == .strip ? StripLayout(limit: quickStripRows, itemCount: stripItemCount) : nil
        configure(strip: strip, previewPaneEnabled: previewPaneEnabled)
    }

    private func configure(strip: StripLayout?, previewPaneEnabled: Bool) {
        stripResize = nil
        stripLayout = strip
        paneEnabled = previewPaneEnabled
        for edge in stripEdges { edge.isHidden = strip == nil }
        if let strip {
            if styleMask.contains(.resizable) { styleMask.remove(.resizable) }
            contentMinSize = .zero
            requestedSize = QuickStripView.size(rows: strip.limit)
            requestedSize.height += strip.additionalHeight
            if let width = Self.savedStripWidth(limit: strip.limit) { requestedSize.width = width }
        } else {
            if !styleMask.contains(.resizable) { styleMask.insert(.resizable) }
            let minimum = CGSize(width: paneEnabled ? 612 : 330, height: 420)
            contentMinSize = (screen ?? NSScreen.main).map {
                Self.fittedSize(minimum, visibleFrame: $0.visibleFrame)
            } ?? minimum
            let fallback = paneEnabled ? QuickStripView.fullWithPaneSize : QuickStripView.fullSize
            requestedSize = rememberedFrame.map { contentRect(forFrameRect: $0).size } ?? fallback
        }
        fitToActiveScreen()
    }

    public func resetHistorySize() {
        for key in ["history.geometry.wide", "history.geometry.list", Self.splitKey, Self.stripWidthKey,
                    Self.stripWidthRowsKey] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        configure(strip: stripLayout, previewPaneEnabled: paneEnabled)
        center()
        fitToActiveScreen()
    }

    @objc private func didMovePanel(_ notification: Notification) {
        guard mode == .full, isVisible, !inLiveResize, NSEvent.pressedMouseButtons & 1 != 0,
              NSApp.currentEvent?.type == .leftMouseDragged else { return }
        UserDefaults.standard.set(NSStringFromRect(frame), forKey: geometryKey)
    }

    @objc private func didEndLiveResize(_ notification: Notification) {
        guard mode == .full else { return }
        requestedSize = contentRect(forFrameRect: frame).size
        UserDefaults.standard.set(NSStringFromRect(frame), forKey: geometryKey)
    }

    @objc private func displayChanged(_ notification: Notification) {
        if isVisible { fitToActiveScreen() }
    }

    static func fittedSize(_ size: CGSize, visibleFrame: CGRect) -> CGSize {
        CGSize(width: min(size.width, visibleFrame.width), height: min(size.height, visibleFrame.height))
    }

    private func fitToActiveScreen(anchoredTopLeft: Bool = true) {
        guard let visible = (screen ?? NSScreen.main)?.visibleFrame else {
            super.setContentSize(measuredStrip?.size(fitting: requestedSize, preferredWidth: requestedSize.width) ?? requestedSize)
            return
        }
        let available = Self.fittedSize(requestedSize, visibleFrame: visible)
        // A strip may use the whole free screen height. Its layout decides how much of it the Peek needs.
        let size = measuredStrip?.size(fitting: CGSize(width: available.width, height: visible.height),
                                       preferredWidth: requestedSize.width) ?? available
        var next = frameRect(forContentRect: CGRect(origin: frame.origin, size: size))
        // Moving the panel by hand drops the remembered edge.
        let top = pushed.flatMap { $0.frame == frame ? $0.top : nil } ?? frame.maxY
        next = Self.placed(next, top: anchoredTopLeft ? top : nil, visible: visible)
        if frame != next { setFrame(next, display: true) }
        pushed = anchoredTopLeft && stripLayout != nil && next.maxY != top ? (top, frame) : nil
    }

    /// Hangs the frame from `top` and moves it back onto the screen when it would not fit there.
    static func placed(_ frame: CGRect, top: CGFloat?, visible: CGRect) -> CGRect {
        var next = frame
        if let top { next.origin.y = top - next.height }
        next.origin.x = min(max(next.minX, visible.minX), visible.maxX - next.width)
        next.origin.y = min(max(next.minY, visible.minY), visible.maxY - next.height)
        return next
    }

    @discardableResult
    func cancelStripResize() -> Bool {
        guard let resize = stripResize else { return false }
        stripResize = nil
        setFrame(resize.initial, display: true)
        return true
    }

    private func dragStrip(to x: CGFloat, commit: Bool) {
        guard let resize = stripResize, let stripLayout = measuredStrip, let visible = screen?.visibleFrame else { return }
        let next = resize.frame(at: x, visible: visible, layout: stripLayout)
        if next != frame { setFrame(next, display: true) }
        if commit {
            stripResize = nil
            guard next.width != resize.initial.width else { return }
            requestedSize.width = next.width
            Self.saveStripWidth(next.width, limit: stripLayout.limit)
            if stripLayout.expanded { fitToActiveScreen() }
        }
    }

    // Keep NSWindow's vertical and corner resize targets off the strip.
    private final class StripEdge: NSView {
        let left: Bool

        init(left: Bool) {
            self.left = left
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { return nil }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }

        override func mouseDown(with event: NSEvent) {
            guard let panel = window as? PanelWindow, panel.stripLayout != nil else { return }
            panel.stripResize = StripResize(left: left, initial: panel.frame,
                                            startX: panel.convertPoint(toScreen: event.locationInWindow).x)
        }

        override func mouseDragged(with event: NSEvent) { update(event, commit: false) }
        override func mouseUp(with event: NSEvent) { update(event, commit: true) }
        override func cancelOperation(_ sender: Any?) { (window as? PanelWindow)?.cancelStripResize() }

        private func update(_ event: NSEvent, commit: Bool) {
            guard let panel = window as? PanelWindow else { return }
            panel.dragStrip(to: panel.convertPoint(toScreen: event.locationInWindow).x, commit: commit)
        }
    }
}
#endif
