// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import CopyNestCore
import SwiftUI

/// The review window always derives a new proposal from the original text. Switching transforms
/// abandons the previous result, including any pending replace confirmation.
@MainActor
public struct TransformReviewContainer: View {
    private let original: String
    private let options: TransformOptions
    private let transforms: [Transform]
    private let canPaste: Bool
    private let onUse: (Transform, String, TransformOptions) -> Void
    private let onReplace: (Transform, String) -> Void
    private let onCancel: () -> Void
    private let onResize: (CGSize) -> Void
    @State private var selected: Transform
    @State private var proposal = UUID()

    public init(original: String, initial: Transform, options: TransformOptions,
                transforms: [Transform], canPaste: Bool,
                onUse: @escaping (Transform, String, TransformOptions) -> Void,
                onReplace: @escaping (Transform, String) -> Void,
                onCancel: @escaping () -> Void, onResize: @escaping (CGSize) -> Void) {
        self.original = original
        self.options = options
        self.transforms = transforms
        self.canPaste = canPaste
        self.onUse = onUse
        self.onReplace = onReplace
        self.onCancel = onCancel
        self.onResize = onResize
        _selected = State(initialValue: initial)
    }

    public var body: some View {
        let candidate = selected
        let token = proposal
        return TransformPreviewPane(
            original: original, transform: candidate, options: options,
            onUse: { output, reviewed in
                guard token == proposal, candidate == selected else { return }
                onUse(candidate, output, reviewed)
            },
            onReplace: { output in
                guard token == proposal, candidate == selected else { return }
                onReplace(candidate, output)
            },
            onCancel: onCancel, canPaste: canPaste,
            availableTransforms: transforms,
            onChooseTransform: { id in
                let matches = transforms.filter { $0.id == id }
                guard token == proposal, candidate == selected else { return }
                guard matches.count == 1, let next = matches.first, next != candidate else {
                    onCancel()
                    return
                }
                proposal = UUID()
                selected = next
                onResize(TransformPreviewPane.preferredSize(for: next))
            }
        )
        .id(token)
    }

    /// Keep the title and confirmation row within the current display when the proposal changes.
    public static func resize(_ window: NSWindow, to preferred: CGSize) {
        let display = window.sheetParent?.screen ?? window.screen ?? NSScreen.main
        guard let visible = display?.visibleFrame else { window.setContentSize(preferred); return }
        let area = visible.insetBy(dx: 10, dy: 10)
        let previous = window.frame
        let height = min(area.height, preferred.height)
        let width = min(area.width, preferred.width)
        var frame = NSRect(x: previous.midX - width / 2, y: previous.maxY - height,
                           width: width, height: height)
        frame.origin.x = min(max(area.minX, frame.minX), area.maxX - frame.width)
        frame.origin.y = min(max(area.minY, frame.minY), area.maxY - frame.height)
        window.setFrame(frame, display: window.isVisible)
    }

    /// The view supplies the title and close action. Keep the system window and its accessibility
    /// identity, without reserving a second title bar above the review.
    public static func install(_ view: Self, in window: NSWindow, initial: Transform) {
        window.title = "Transform"
        window.setAccessibilityIdentifier("transform.window")
        window.styleMask.insert(.fullSizeContentView)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = true
        }
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = [.minSize]
        controller.safeAreaRegions = []
        window.contentViewController = controller
        resize(window, to: TransformPreviewPane.preferredSize(for: initial))
        ScreenCaptureExclusion.apply(to: window)
    }
}
#endif
