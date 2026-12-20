// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct MenuAnimationHints: View {
    @State private var showingExamples = false
    @State private var replay = UUID()
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        SettingsRow("Menu bar icon", note: "A green dot confirms a capture.") {
            Button { showingExamples = true } label: {
                HStack(spacing: 6) {
                    MenuAnimationPlayer(example: .init(activity: .capture), replay: replay)
                    Text("Preview animations")
                }
            }
            .buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 28))
            .focused($focused)
            .onHover { if $0 { previewCapture() } }
            .onChange(of: focused) { if focused { previewCapture() } }
            .onKeyPress(.return, phases: .down) { press in
                guard enabled, press.modifiers.isEmpty else { return .ignored }
                showingExamples = true
                return .handled
            }
            .help("Hover or focus to preview a capture. Click to see all animations.")
            .accessibilityLabel("Preview animations")
            .accessibilityHint("Shows sample menu bar actions without changing your settings.")
            .accessibilityIdentifier("general.animation.preview")
            .popover(isPresented: $showingExamples) { MenuAnimationExamples() }
        }
    }

    private func previewCapture() {
        if enabled && !showingExamples { replay = UUID() }
    }
}

struct MenuAnimationExamples: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: String?
    @State private var selected = MenuAnimationExample(activity: .capture)
    @State private var replay = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MenuAnimationPlayer(example: selected, replay: replay)
                Text("Menu bar animations").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(ReviewIconStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel("Close preview")
                    .accessibilityIdentifier("animation.close")
            }
            HStack(spacing: 8) {
                MenuAnimationPlayer(example: selected, replay: replay, magnification: 4)
                    .frame(width: 104, height: 104)
                VStack(alignment: .leading, spacing: 4) {
                    Text(selected.title).font(.system(size: 14, weight: .semibold))
                    Text(selected.hint).settingsNote()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            .padding(.trailing, 12)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(selected.title + ". " + selected.hint)
            .accessibilityIdentifier("animation.preview")
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                let examples = MenuAnimationExample.all
                ForEach(Array(stride(from: 0, to: examples.count, by: 3)), id: \.self) { start in
                    GridRow {
                        ForEach(examples[start...].prefix(3)) { example in
                            button(for: example)
                        }
                    }
                }
            }
            Text("Choose an action to replay it here. Your menu bar stays unchanged.")
                .settingsNote()
        }
        .padding(14)
        .frame(width: 360)
        .onAppear { replay = UUID() }
    }

    private func play(_ example: MenuAnimationExample) {
        selected = example
        replay = UUID()
    }

    private func button(for example: MenuAnimationExample) -> some View {
        let current = selected.id == example.id
        let shape = RoundedRectangle(cornerRadius: 6)
        return Button { play(example) } label: {
            HStack(spacing: 5) {
                MenuAnimationGlyph(frame: example.frame(phase: 0, reduceMotion: true))
                Text(example.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .background(current ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.055), in: shape)
            .overlay(shape.strokeBorder(current ? Color.accentColor : Color(nsColor: .separatorColor)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focused, equals: example.id)
        .onChange(of: focused == example.id) { if focused == example.id { play(example) } }
        .onHover { if $0 { play(example) } }
        .onKeyPress(.return, phases: .down) { press in
            guard press.modifiers.isEmpty else { return .ignored }
            play(example)
            return .handled
        }
        .accessibilityLabel("Preview \(example.title)")
        .accessibilityHint(example.hint)
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier(example.id)
    }
}

/// A sample event has no category, history item or connection to a status item.
struct MenuAnimationExample: Identifiable, Sendable {
    static let all = MenuBarController.Activity.allCases.map { Self(activity: $0) }
    let activity: MenuBarController.Activity
    var id: String { "animation.example." + details.name }
    var title: String { details.name.capitalized }
    var hint: String { details.hint }

    private var details: (name: String, hint: String) {
        switch activity {
        case .capture: ("capture", "A green dot confirms a new capture without revealing the type of item.")
        case .paste: ("paste", "A return arrow confirms a paste into another app.")
        case .copy: ("copy", "Two pages show that an item was copied to the clipboard.")
        case .pin: ("pin", "An orange pin marks an item pinned in history.")
        case .unpin: ("unpin", "A crossed-out pin shows that the item was unpinned.")
        case .delete: ("delete", "A trash can confirms removal from history.")
        case .lock: ("lock", "The lock stays visible while history is locked.")
        case .unlock: ("unlock", "An open lock confirms access to history.")
        case .pause: ("pause", "Pause bars stay visible while capture is paused.")
        case .resume: ("resume", "A play symbol confirms that capture resumed.")
        case .warning: ("warning", "An orange triangle flags a warning.")
        }
    }

    var keyframes: some Keyframes<Double> {
        let duration = activity == .capture || activity == .copy ? 0.35 : 0.52
        return KeyframeTrack {
            MoveKeyframe(0.0)
            LinearKeyframe(0.4, duration: duration * 0.4, timingCurve: .easeOut)
            LinearKeyframe(1.0, duration: duration * 0.6, timingCurve: .easeIn)
        }
    }

    struct Frame {
        let base: String
        let badge: BadgeSpec?
        let scale: Double
        let lift: Double
    }

    func frame(phase: Double, reduceMotion: Bool, keepBadge: Bool = false) -> Frame {
        let symbol: (base: String, badge: BadgeSpec?)
        // The small player returns to the real resting icon. The enlarged
        // sample keeps the chosen badge for inspection after the motion ends.
        if phase >= 1 && !keepBadge {
            let resting: MenuBarIconState = switch activity {
            case .lock: .locked
            case .pause: .paused
            default: .idle
            }
            symbol = resting.symbol
        } else if activity == .capture {
            symbol = MenuBarIconState.capturing.symbol
        } else {
            let amber = activity == .pin || activity == .unpin || activity == .warning
            symbol = (MenuBarIconState.idle.symbol.base, BadgeSpec(symbol: activity.symbol, corner: .bottomTrailing,
                                                                  tint: amber ? .advisory : .accent))
        }
        let lift = activity == .unpin || activity == .unlock
        let amount = reduceMotion ? 0 : min(phase / 0.4, (1 - phase) / 0.6)
        return Frame(base: symbol.base, badge: symbol.badge,
                     scale: lift ? 1 : 1 + 0.22 * amount, lift: lift ? 3 * amount : 0)
    }
}

private struct MenuAnimationPlayer: View {
    let example: MenuAnimationExample
    let replay: UUID
    var magnification: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        KeyframeAnimator(initialValue: 1.0, trigger: replay) { phase in
            let frame = example.frame(phase: phase, reduceMotion: reduceMotion, keepBadge: magnification > 1)
            MenuAnimationGlyph(frame: frame, magnification: magnification)
                .scaleEffect(frame.scale)
                .offset(y: -frame.lift * magnification)
        } keyframes: { _ in
            example.keyframes
        }
    }
}

/// Render SF Symbols at the requested size to keep the 4× sample sharp.
private struct MenuAnimationGlyph: View {
    let frame: MenuAnimationExample.Frame
    var magnification: CGFloat = 1

    var body: some View {
        Image(systemName: frame.base)
            .font(.system(size: 15 * magnification, weight: .regular))
            .foregroundStyle(Color(nsColor: .labelColor))
            .overlay {
                if let badge = frame.badge {
                    GeometryReader { proxy in
                        let side = min(proxy.size.width, proxy.size.height) * 0.6
                        Image(systemName: badge.symbol)
                            .resizable()
                            .scaledToFit()
                            .font(.system(size: 7 * magnification, weight: .bold))
                            .foregroundStyle(tint(badge.tint))
                            .frame(width: side, height: side)
                            .background(Color(nsColor: .windowBackgroundColor), in: Circle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity,
                                   alignment: badge.corner == .topTrailing ? .topTrailing : .bottomTrailing)
                    }
                }
            }
            .frame(width: 22 * magnification, height: 22 * magnification)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    private func tint(_ tint: BadgeSpec.Tint) -> Color {
        switch tint {
        case .capturing: Color(nsColor: .systemGreen)
        case .neutral: Color(nsColor: .secondaryLabelColor)
        case .accent: Color(nsColor: .controlAccentColor)
        case .advisory: Color(nsColor: .systemOrange)
        case .permission: Color(nsColor: .systemRed)
        case .update: Color(nsColor: .systemIndigo)
        }
    }
}
