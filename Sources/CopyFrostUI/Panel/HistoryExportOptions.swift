// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CopyFrostCore
import SwiftUI
import UniformTypeIdentifiers

extension HistoryExportFormat {
    var displayTitle: String {
        let name: String
        switch kind {
        case .original: name = String(localized: "Original")
        case .plainText: name = String(localized: "Plain text · UTF-8")
        case .caption: name = String(localized: "Caption only")
        case .markdown: name = "Markdown"
        case .formattedText: name = String(localized: "Formatted text")
        case .internetLocation: name = String(localized: "Internet location")
        case .sourceText: name = String(localized: "Source text")
        case .css: name = String(localized: "CSS color")
        case .png: name = String(localized: "PNG image")
        case .jpeg: name = String(localized: "JPEG image")
        case .data: name = String(localized: "Original data")
        }
        return "\(name) (.\(fileExtension))"
    }
}

/// The box under the format, with what the chosen copy means.
struct ExportNote: Equatable {
    let title: String
    var detail: String
    var symbol = "info.circle"
    var caution = false

    private init(_ title: String, _ detail: String, symbol: String = "info.circle", caution: Bool = false) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.caution = caution
    }

    init(isVideoFrame: Bool, isProtected: Bool, isPersonal: Bool, isFile: Bool, hasCaption: Bool) {
        let readable = String(localized: "Anyone with access to the saved file can read it. Expiration in CopyFrost will leave the file in place.")
        if isVideoFrame {
            self.init(String(localized: "Video frame"),
                      String(localized: "Save the selected frame as a separate PNG. The original video stays in place."))
        } else if isProtected {
            self.init(String(localized: "Protected item"), readable, symbol: "shield", caution: true)
        } else if isPersonal {
            self.init(String(localized: "Contains personal details"), readable, symbol: "shield", caution: true)
        } else if isFile {
            self.init(String(localized: "Save a copy of the file"),
                      String(localized: "Copy the verified original. The original file and its History entry stay in place."),
                      symbol: "folder")
        } else if hasCaption {
            self.init(String(localized: "Two representations"),
                      String(localized: "Choose the image or its caption. Each saved file contains only the format you select."),
                      symbol: "square.stack")
        } else {
            self.init(String(localized: "Independent copy"),
                      String(localized: "The History item, its position and its expiration stay unchanged."))
        }
    }
}

private struct ExportNoteView: View {
    static let width: CGFloat = 454
    let note: ExportNote

    var body: some View {
        let tone: NoticeTone = note.caution ? .caution : .info
        HStack(alignment: .top, spacing: 9) {
            NoticeIcon(tone: tone, symbol: note.symbol).font(.system(size: 14)).frame(width: 16)
            VStack(alignment: .leading, spacing: 3) {
                Text(note.title).font(.system(size: 12, weight: .semibold))
                Text(note.detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(width: Self.width)
        .modifier(NoticeCallout(tone: tone))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("export.note")
    }
}

@MainActor
final class HistoryExportOptions: NSObject {
    private weak var panel: NSSavePanel?
    private let formats: [HistoryExportFormat]
    private let defaultFolder: URL?
    private let onOpenSettings: () -> Void
    private let picker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let baseNote: ExportNote
    private let noteBox: NSHostingView<ExportNoteView>
    private let isVideoFrame: Bool
    private(set) var format: HistoryExportFormat

    static func makePanel() -> NSSavePanel {
        let panel = NSSavePanel()
        panel.title = String(localized: "Save to File")
        panel.canCreateDirectories = true
        panel.canSelectHiddenExtension = false
        panel.isExtensionHidden = false
        panel.allowsOtherFileTypes = false
        CopyFrostAppearance.prepare(panel)
        return panel
    }

    init(panel: NSSavePanel, source: HistoryExportSource, selected: HistoryExportFormat, defaultFolder: URL?,
         onOpenSettings: @escaping () -> Void) {
        self.panel = panel
        self.defaultFolder = defaultFolder
        self.onOpenSettings = onOpenSettings
        formats = source.formats
        isVideoFrame = source.isVideoFrame
        format = selected
        baseNote = ExportNote(isVideoFrame: source.isVideoFrame, isProtected: source.isProtected,
                              isPersonal: source.isPersonal, isFile: source.isFile,
                              hasCaption: source.formats.contains { $0.kind == .caption })
        noteBox = NSHostingView(rootView: ExportNoteView(note: baseNote))
        super.init()
        picker.autoenablesItems = false
        for choice in formats {
            picker.menu?.addItem(NSMenuItem(title: choice.displayTitle, action: nil, keyEquivalent: ""))
        }
        picker.selectItem(at: formats.firstIndex(of: selected) ?? 0)
        picker.isEnabled = formats.count > 1
        picker.setAccessibilityLabel(String(localized: "File format"))
        picker.target = self
        picker.action = #selector(changeFormat)
        let label = NSTextField(labelWithString: String(localized: "Format"))
        label.alignment = .right
        label.widthAnchor.constraint(equalToConstant: 74).isActive = true
        picker.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [label, picker])
        row.spacing = 12
        let accessory = NSStackView(views: [row, noteBox, settingsLink()])
        accessory.orientation = .vertical
        accessory.alignment = .leading
        accessory.spacing = 17
        if defaultFolder != nil {
            let useFolder = NSButton(title: String(localized: "Use default folder"), target: self,
                                     action: #selector(useDefault))
            let needed = 74 + 12 + picker.intrinsicContentSize.width + 12 + useFolder.intrinsicContentSize.width
            if needed <= ExportNoteView.width {
                row.addArrangedSubview(useFolder)
            } else {
                // The name of the format comes first. The button goes under it.
                let indent = NSView()
                indent.widthAnchor.constraint(equalToConstant: 74).isActive = true
                let second = NSStackView(views: [indent, useFolder])
                second.spacing = 12
                accessory.insertArrangedSubview(second, at: 1)
                accessory.setCustomSpacing(8, after: row)
            }
        }
        accessory.setCustomSpacing(10, after: noteBox)
        accessory.edgeInsets = NSEdgeInsets(top: 12, left: 20, bottom: 18, right: 20)
        row.widthAnchor.constraint(equalToConstant: ExportNoteView.width).isActive = true
        accessory.widthAnchor.constraint(equalToConstant: ExportNoteView.width + 40).isActive = true
        apply()
        accessory.setFrameSize(accessory.fittingSize)
        panel.accessoryView = accessory
    }

    private func settingsLink() -> NSButton {
        let link = NSButton(title: String(localized: "Save options…"), target: self, action: #selector(openSettings))
        link.isBordered = false
        link.attributedTitle = NSAttributedString(string: link.title, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor(name: nil) { appearance in
                let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return NSColor(PaperNestPalette(.system, system: dark ? .dark : .light).link)
            }
        ])
        link.setAccessibilityIdentifier("export.options")
        return link
    }

    @objc private func openSettings() { onOpenSettings() }

    @objc private func useDefault() {
        panel?.directoryURL = defaultFolder
    }

    @objc private func changeFormat() {
        guard let panel, formats.indices.contains(picker.indexOfSelectedItem) else { return }
        let base = Self.removingSuffix(format.fileExtension, from: panel.nameFieldStringValue)
        format = formats[picker.indexOfSelectedItem]
        apply()
        panel.nameFieldStringValue = (try? format.filename(base: base)) ?? base
        if let view = panel.accessoryView { view.setFrameSize(view.fittingSize) }
    }

    static func removingSuffix(_ suffix: String, from name: String) -> String {
        name.lowercased().hasSuffix("." + suffix.lowercased()) ? String(name.dropLast(suffix.count + 1)) : name
    }

    private func apply() {
        panel?.allowedContentTypes = [UTType(filenameExtension: format.fileExtension) ?? .data]
        let warning: String?
        switch format.kind {
        case .jpeg:
            warning = String(localized: "JPEG compression loses detail and transparency. Only the first frame is saved.")
        case .png where !isVideoFrame: warning = String(localized: "Only the first frame is saved.")
        case .data: warning = String(localized: "Opening this file may require the app that created it.")
        default: warning = nil
        }
        var note = baseNote
        if let warning { note.detail = [note.detail, warning].asSentences }
        noteBox.rootView = ExportNoteView(note: note)
        noteBox.setFrameSize(noteBox.fittingSize)
    }
}
