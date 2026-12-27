// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import SwiftUI

enum MenuSymbolScope: String {
    case general, setup

    func identifier(for preset: MenuIconPreset) -> String { rawValue + ".symbol." + preset.rawValue }
    var previewIdentifier: String { rawValue + ".animation.preview" }
}

struct MenuSymbolPicker: View {
    @Binding var selection: MenuIconPreset
    let scope: MenuSymbolScope
    let animationsEnabled: Bool
    @FocusState private var focused: MenuIconPreset?
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        SettingsGroup(String(localized: "Menu bar icon set"), compact: scope == .setup,
                      rows: scope == .setup ? .init(padding: 5, titleWeight: .regular, wideSeparators: true,
                                              border: 0, headingHeight: 16) : nil) {
            HStack(spacing: 6) {
                ForEach(MenuIconPreset.allCases, id: \.self) { preset in
                    option(preset)
                }
            }
            MenuAnimationHints(preset: selection, scope: scope, animationsEnabled: animationsEnabled)
                .padding(.bottom, scope == .setup ? 1 : 0)
        }
    }

    private func option(_ preset: MenuIconPreset) -> some View {
        let current = selection == preset
        let shape = RoundedRectangle(cornerRadius: 6)
        return Button { select(preset) } label: {
            HStack(spacing: 4) {
                MenuAnimationGlyph(preset: preset, frame: .idle)
                Text(preset.title).fixedSize()
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).opacity(current ? 1 : 0)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(current ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.055), in: shape)
            .overlay(shape.strokeBorder(current ? Color.accentColor : Color(nsColor: .separatorColor)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focused, equals: preset)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .return, .space], phases: .down) { key in
            guard enabled, key.modifiers.intersection([.command, .option, .control, .shift]).isEmpty else {
                return .ignored
            }
            if key.key == .return || key.key == .space {
                select(preset)
            } else if let index = MenuIconPreset.allCases.firstIndex(of: preset) {
                let choices = MenuIconPreset.allCases
                let offset = key.key == .leftArrow ? -1 : 1
                focused = choices[(index + offset + choices.count) % choices.count]
            }
            return .handled
        }
        .accessibilityLabel(preset.title)
        .accessibilityHint(MenuAnimationExample.capture.hint(for: preset))
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier(scope.identifier(for: preset))
    }

    func select(_ preset: MenuIconPreset) {
        if selection != preset { selection = preset }
    }
}

struct MenuAnimationHints: View {
    let preset: MenuIconPreset
    let scope: MenuSymbolScope
    let animationsEnabled: Bool
    @State private var showingExamples = false
    @State private var replay = UUID()
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        SettingsRow(preset.title, note: MenuAnimationExample.capture.hint(for: preset)) {
            Button { showingExamples = true } label: {
                HStack(spacing: 6) {
                    MenuAnimationPlayer(preset: preset, example: .capture, replay: replay,
                                        animationsEnabled: animationsEnabled)
                    Text("Preview animations")
                }
            }
            .buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 28))
            .focusable()
            .focused($focused)
            .onHover { if $0 { previewCapture() } }
            .onChange(of: focused) { if focused { previewCapture() } }
            .onKeyPress(.return, phases: .down) { press in
                guard enabled, press.modifiers.isEmpty else { return .ignored }
                showingExamples = true
                return .handled
            }
            .help("Hover or focus to preview a capture with \(preset.title). Click to see all animations.")
            .accessibilityLabel("Preview \(preset.title) animations")
            .accessibilityHint("Shows sample actions with \(preset.title) without changing your settings or clipboard.")
            .accessibilityIdentifier(scope.previewIdentifier)
            .onChange(of: preset) { previewCapture() }
            .popover(isPresented: $showingExamples) {
                MenuAnimationExamples(preset: preset, animationsEnabled: animationsEnabled)
            }
        }
    }

    private func previewCapture() {
        if enabled && !showingExamples { replay = UUID() }
    }
}

struct MenuAnimationExamples: View {
    let preset: MenuIconPreset
    let animationsEnabled: Bool
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: String?
    @State private var selected = MenuAnimationExample.capture
    @State private var replay = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("\(preset.title) animations").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { play(selected) } label: {
                    HStack(spacing: 5) {
                        MenuAnimationPlayer(preset: preset, example: selected, replay: replay,
                                            animationsEnabled: animationsEnabled)
                        Text("Replay")
                    }
                }
                .buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 28))
                .accessibilityLabel("Replay \(selected.title) with \(preset.title)")
                .accessibilityIdentifier("animation.replay")
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(ReviewIconStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel("Close preview")
                    .accessibilityIdentifier("animation.close")
            }
            HStack(spacing: 8) {
                MenuAnimationPlayer(preset: preset, example: selected, replay: replay,
                                    animationsEnabled: animationsEnabled, enlarged: true)
                    .frame(width: 104, height: 104)
                VStack(alignment: .leading, spacing: 4) {
                    Text(selected.title).font(.system(size: 14, weight: .semibold))
                    Text(selected.hint(for: preset)).settingsNote()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            .padding(.trailing, 12)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(preset.title + ", " + selected.title + ". " + selected.hint(for: preset))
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
        .onChange(of: preset) { replay = UUID() }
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
                MenuAnimationGlyph(preset: preset, frame: example.frame(phase: 1, reduceMotion: true, keepBadge: true))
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
        .focusable()
        .focused($focused, equals: example.id)
        .onChange(of: focused == example.id) { if focused == example.id { play(example) } }
        .onHover { if $0 { play(example) } }
        .onKeyPress(.return, phases: .down) { press in
            guard press.modifiers.isEmpty else { return .ignored }
            play(example)
            return .handled
        }
        .accessibilityLabel("Preview \(example.title) with \(preset.title)")
        .accessibilityHint(example.hint(for: preset))
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier(example.id)
    }
}

/// A sample event has no category, history item or connection to a status item.
struct MenuAnimationExample: Identifiable, Sendable {
    static let capture = Self(activity: .capture)
    static let all = MenuBarController.Activity.allCases.filter { $0 != .paste || AppSettings.offersAutoPaste }
        .map { Self(activity: $0) }
    let activity: MenuBarController.Activity
    var id: String { "animation.example." + name }
    var title: String {
        switch activity {
        case .capture: String(localized: "Capture")
        case .paste: String(localized: "Paste")
        case .copy: String(localized: "Copy")
        case .pin: String(localized: "Pin")
        case .unpin: String(localized: "Unpin")
        case .delete: String(localized: "Delete")
        case .lock: String(localized: "Lock")
        case .unlock: String(localized: "Unlock")
        case .pause: String(localized: "capture.pause", defaultValue: "Pause", comment: "Stop saving copies for now")
        case .resume: String(localized: "capture.resume", defaultValue: "Resume", comment: "Start saving copies again")
        case .warning: String(localized: "Warning")
        }
    }

    private var name: String {
        switch activity {
        case .capture: "capture"
        case .paste: "paste"
        case .copy: "copy"
        case .pin: "pin"
        case .unpin: "unpin"
        case .delete: "delete"
        case .lock: "lock"
        case .unlock: "unlock"
        case .pause: "pause"
        case .resume: "resume"
        case .warning: "warning"
        }
    }

    func hint(for preset: MenuIconPreset) -> String {
        switch activity {
        case .capture:
            switch preset {
            case .fox: String(localized: "The fox dips her head to pick up the new item. Her eye glows green.")
            case .paws: String(localized: "All four toes turn green on capture.")
            case .clipboard: String(localized: "A green dot confirms a new capture.")
            }
        case .paste: String(localized: "The return arrow means CopyFrost sent the Paste command.")
        case .copy: String(localized: "Two sheets indicate a copy to the clipboard.")
        case .pin: String(localized: "The pin marks an item kept in History.")
        case .unpin: String(localized: "A crossed-out pin shows that the item was unpinned.")
        case .delete: String(localized: "The trash can confirms removal from History.")
        case .lock: String(localized: "The lock stays visible while History is locked.")
        case .unlock: String(localized: "An open lock confirms access to History.")
        case .pause: String(localized: "Pause bars stay visible while capture is paused.")
        case .resume: String(localized: "The play symbol confirms that capture resumed.")
        case .warning: String(localized: "An amber triangle flags a warning.")
        }
    }

    @MainActor func keyframes(for preset: MenuIconPreset) -> some Keyframes<Double> {
        let duration = MenuIconRenderer.duration(for: activity, preset: preset)
        return KeyframeTrack {
            MoveKeyframe(0.0)
            LinearKeyframe(1.0, duration: duration)
        }
    }

    struct Frame: Equatable {
        let state: MenuBarIconState
        let activity: MenuBarController.Activity?
        let phase: Double
        let reduceMotion: Bool

        static let idle = Self(state: .idle, activity: nil, phase: 1, reduceMotion: true)

        @MainActor func image(preset: MenuIconPreset, dark: Bool, size: CGFloat) -> NSImage {
            MenuIconRenderer.image(preset: preset, state: state, activity: activity, phase: phase,
                                   reduceMotion: reduceMotion, dark: dark, size: size)
        }
    }

    func frame(phase: Double, reduceMotion: Bool, animationsEnabled: Bool = true, keepBadge: Bool = false) -> Frame {
        let stationary = reduceMotion || !animationsEnabled
        if phase < 1 || keepBadge {
            return Frame(state: .idle, activity: activity, phase: stationary ? 1 : phase, reduceMotion: stationary)
        }
        let resting: MenuBarIconState = switch activity {
        case .lock: .locked
        case .pause: .paused
        default: .idle
        }
        return Frame(state: resting, activity: nil, phase: 1, reduceMotion: stationary)
    }
}

private struct MenuAnimationPlayer: View {
    let preset: MenuIconPreset
    let example: MenuAnimationExample
    let replay: UUID
    let animationsEnabled: Bool
    var enlarged = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        KeyframeAnimator(initialValue: 1.0, trigger: replay) { phase in
            let frame = example.frame(phase: phase, reduceMotion: reduceMotion,
                                      animationsEnabled: animationsEnabled, keepBadge: enlarged)
            MenuAnimationGlyph(preset: preset, frame: frame, size: enlarged ? 82 : 22)
        } keyframes: { _ in
            example.keyframes(for: preset)
        }
    }
}

private struct MenuAnimationGlyph: View {
    let preset: MenuIconPreset
    let frame: MenuAnimationExample.Frame
    var size: CGFloat = 22
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Image(nsImage: frame.image(preset: preset, dark: scheme == .dark, size: size))
            .renderingMode(.original)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
