// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

/// Settings and the panel popover commit each interdependent change in one write.
struct ViewSettingsControls: View {
    @Binding var settings: AppSettings

    var markdownPicker: PreviewModePicker {
        PreviewModePicker(title: "Markdown", preview: $settings.renderMarkdown)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            SettingsGroup("Row actions", note: "Paste button lets you select a row first. Paste on click hides the button and pastes immediately. Pins and other actions stay separate.") {
                actionPicker("History", selection: historyAction, id: "view.history-action")
                actionPicker("Menu", selection: $settings.menuPasteOnSelect, id: "view.menu-action")
            }
            ViewRowButtonControls(settings: $settings)
            SettingsGroup("History appearance", note: "Changes here also apply to View options in history.") {
                SettingsRow("Row density") {
                    Picker("Row density", selection: $settings.rowDensity) {
                        Text("Compact").tag(RowDensity.compact)
                        Text("Comfortable").tag(RowDensity.comfortable)
                        Text("Rich").tag(RowDensity.rich)
                    }.labelsHidden()
                }
                SettingsRow("Type indicator") {
                    Picker("Type indicator", selection: $settings.typeIndicator) {
                        Text("Icon chip").tag(TypeIndicator.chip)
                        Text("Color bar").tag(TypeIndicator.bar)
                        Text("None").tag(TypeIndicator.none)
                    }.labelsHidden()
                }
                SettingsSwitch("Image thumbnails", note: "Show images, video and PDF thumbnails at every density. Quick strip keeps its own previews.",
                               isOn: $settings.showImageThumbnails)
                    .accessibilityIdentifier("view.thumbnails")
                SettingsRow("Markdown", note: "Show the original text or a formatted preview.") {
                    markdownPicker
                        .accessibilityIdentifier("view.markdown")
                }
                SettingsSwitch("Inline actions", note: "A pinned row keeps its pin button in the same slot.",
                               isOn: $settings.inlineActions)
                SettingsSwitch("Preview pane", note: "Shows the selected item alongside the list.", isOn: preview)
                    .accessibilityIdentifier("view.preview-pane")
                SettingsSwitch("Space peek", note: peekNote, isOn: peek)
                    .disabled(settings.pasteOnSelect)
                    .accessibilityIdentifier("view.space-peek")
                SettingsSwitch("Open as quick strip", note: "Press the history shortcut again for the full list.",
                               isOn: $settings.quickStripMode)
            }
            SettingsGroup("Quick strip", note: "The window grows only when more rows are needed. Scroll sideways in one row or vertically in multiple rows. A faded edge shows more clips.") {
                SettingsRow("Row limit") {
                    Picker("Row limit", selection: $settings.quickStripRows) {
                        Text("One row").tag(1)
                        ForEach(2...4, id: \.self) { Text("Up to \($0) rows").tag($0) }
                    }.labelsHidden()
                }
                SettingsSwitch("Show item icons", note: "Hide type icons for more text. Keep media previews and actions.",
                               isOn: $settings.quickStripShowsIcons)
            }
            ContentFontControls(settings: $settings)
        }
    }

    private func actionPicker(_ title: String, selection: Binding<Bool>, id: String) -> some View {
        SettingsRow(title) {
            Picker(title, selection: selection) {
                Text("Paste button").tag(false)
                Text("Paste on click").tag(true)
            }.labelsHidden().accessibilityIdentifier(id)
        }
    }

    private var peekNote: String {
        if settings.pasteOnSelect { return "Choose Paste button to enable Space peek." }
        let key = settings.shortcuts[.peek].label
        if settings.previewPaneEnabled {
            return "Turning this on closes the side pane. Press \(key) or click a row to expand one item at a time."
        }
        if !settings.peekOnClick { return "Turn this on to expand a row with \(key) or a click." }
        return "Press \(key) or click a row to expand or collapse it. Only one opens at a time."
    }

    private var historyAction: Binding<Bool> {
        Binding(get: { settings.pasteOnSelect }, set: { enabled in
            var next = settings
            next.pasteOnSelect = enabled
            if enabled { next.peekOnClick = false }
            settings = next
        })
    }

    private var preview: Binding<Bool> {
        Binding(get: { settings.previewPaneEnabled }, set: { enabled in
            var next = settings
            next.previewPaneEnabled = enabled
            if enabled { next.peekOnClick = false }
            settings = next
        })
    }

    private var peek: Binding<Bool> {
        Binding(get: { settings.peekOnClick && !settings.previewPaneEnabled && !settings.pasteOnSelect }, set: { enabled in
            guard !settings.pasteOnSelect else { return }
            var next = settings
            next.peekOnClick = enabled
            if enabled { next.previewPaneEnabled = false }
            settings = next
        })
    }
}

struct ViewTab: View {
    @Binding var settings: AppSettings
    let onRestoreSize: (() -> Void)?
    let onOpenHistory: (() -> Void)?

    var body: some View {
        SettingsPage {
            ViewSettingsControls(settings: $settings)
            if let onRestoreSize {
                SettingsGroup("Window layout") {
                    SettingsRow("History and preview", note: "Drag any outside edge to resize History. Drag the border between the list and preview to adjust their widths.") {
                        Button("Restore size", action: onRestoreSize)
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .accessibilityIdentifier("view.restore-size")
                    }
                }
            }
            if let onOpenHistory {
                SettingsGroup("Preview") {
                    SettingsRow("Try the current appearance", note: "Preview the current history layout.") {
                        Button("Open history", action: onOpenHistory)
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .accessibilityIdentifier("view.open-history")
                    }
                }
            }
        }
    }
}
#endif
