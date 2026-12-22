// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CopyNestCore
import UniformTypeIdentifiers

extension HistoryExportFormat {
    var displayTitle: String {
        let name: String
        switch kind {
        case .original: name = "Original"
        case .plainText: name = "Plain text · UTF-8"
        case .caption: name = "Caption only"
        case .markdown: name = "Markdown"
        case .formattedText: name = "Formatted text"
        case .internetLocation: name = "Internet location"
        case .sourceText: name = "Source text"
        case .css: name = "CSS color"
        case .png: name = "PNG image"
        case .jpeg: name = "JPEG image"
        case .data: name = "Original data"
        }
        return "\(name) (.\(fileExtension))"
    }
}

@MainActor
final class HistoryExportOptions: NSObject {
    private weak var panel: NSSavePanel?
    private let formats: [HistoryExportFormat]
    private let defaultFolder: URL?
    private let picker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let note = NSTextField(wrappingLabelWithString: "")
    private let guidance: String
    private let isVideoFrame: Bool
    private(set) var format: HistoryExportFormat

    static func makePanel() -> NSSavePanel {
        let panel = NSSavePanel()
        panel.title = "Save to File"
        panel.canCreateDirectories = true
        panel.canSelectHiddenExtension = false
        panel.isExtensionHidden = false
        panel.allowsOtherFileTypes = false
        ScreenCaptureExclusion.apply(to: panel)
        return panel
    }

    init(panel: NSSavePanel, source: HistoryExportSource, selected: HistoryExportFormat, defaultFolder: URL?) {
        self.panel = panel
        self.defaultFolder = defaultFolder
        formats = source.formats
        isVideoFrame = source.isVideoFrame
        format = selected
        if source.isVideoFrame {
            guidance = "Save the selected frame as a separate PNG. The original video stays in place."
        } else if source.isProtected || source.isPersonal {
            guidance = "Anyone with access to the file can read it. Expiration in CopyNest will leave the file in place."
        } else if source.isFile {
            guidance = "Copy the verified original. The original file and its History entry stay in place."
        } else if source.formats.contains(where: { $0.kind == .caption }) {
            guidance = "Choose the image or its caption. Only the selected format will be saved."
        } else {
            guidance = "Saving a copy leaves the History item and its expiration unchanged."
        }
        super.init()
        picker.autoenablesItems = false
        for choice in formats {
            picker.menu?.addItem(NSMenuItem(title: choice.displayTitle, action: nil, keyEquivalent: ""))
        }
        picker.selectItem(at: formats.firstIndex(of: selected) ?? 0)
        picker.isEnabled = formats.count > 1
        picker.setAccessibilityLabel("File format")
        picker.target = self
        picker.action = #selector(changeFormat)
        let row = NSStackView(views: [NSTextField(labelWithString: "Format"), picker])
        row.spacing = 8
        if defaultFolder != nil {
            row.addArrangedSubview(NSButton(title: "Use default folder", target: self, action: #selector(useDefault)))
        }
        note.maximumNumberOfLines = 0
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 380
        let accessory = NSStackView(views: [row, note])
        accessory.orientation = .vertical
        accessory.alignment = .leading
        accessory.spacing = 8
        accessory.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        note.widthAnchor.constraint(equalToConstant: 380).isActive = true
        apply()
        accessory.setFrameSize(accessory.fittingSize)
        panel.accessoryView = accessory
    }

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
        let warning: String
        switch format.kind {
        case .jpeg: warning = " JPEG compression loses detail and transparency. Only the first frame is saved."
        case .png where !isVideoFrame: warning = " Only the first frame is saved."
        case .data: warning = " Opening this file may require the app that created it."
        default: warning = ""
        }
        note.stringValue = guidance + warning
    }
}
