// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import Foundation
import CopyFrostCore

/// What a menu entry does when picked. Every case routes through
/// HistoryPanelViewModel.performMenuAction into an EXISTING action method; the menu
/// adds no mutation or decrypt path of its own beyond the ones ui-07 defines
/// (copyRow / setTTL / openLinkRow).
enum RowMenuAction: Equatable {
    case paste
    case pastePlainText
    case copyWithoutPasting
    case saveToFile
    case togglePin
    case setTTL(RowMenuTTL)
    case pasteWithTransform(TransformID)   // feature-06
    case openURL
    case neverCaptureFromApp
    case showDetails
    case moveToSecure                      // feature-14 reclassify; ui-17 surface
    case showInFinder, relinkProxy, moveOutOfSecrets, editItem
    case reveal, delete
}

/// The Set TTL choices: a fresh countdown FROM NOW ("keep this one more hour"), never
/// from capturedAt, so applying a choice can never expire the row on the spot.
/// `forever` (nil) clears the TTL, the same explicit-keep power as pinning.
enum RowMenuTTL: String, CaseIterable, Equatable {
    case oneHour, oneDay, sevenDays, thirtyDays, forever

    /// One switch keeps the interval and its label in lockstep: a new choice can't ship
    /// with a duration but no title (or vice versa). `forever` is the nil-interval clear.
    private var spec: (interval: TimeInterval?, title: String) {
        switch self {
        case .oneHour: return (3600, String(localized: "1 hour"))
        case .oneDay: return (86_400, String(localized: "1 day"))
        case .sevenDays: return (7 * 86_400, String(localized: "7 days"))
        case .thirtyDays: return (30 * 86_400, String(localized: "30 days"))
        case .forever: return (nil, String(localized: "Never"))
        }
    }

    var interval: TimeInterval? { spec.interval }
    var title: String { spec.title }
}

/// One rendered menu entry. `keyHint` is DISPLAY-ONLY (the panel key monitor owns the
/// real bindings) and appears only on entries whose keys actually work,
/// per the ui-02 no-dead-hints rule. A non-empty `submenu` makes this a submenu parent
/// (`action` nil).
struct RowMenuEntry: Identifiable, Equatable {
    let id: String
    let title: String
    let systemImage: String
    var isDestructive: Bool = false
    var keyHint: KeyHint? = nil
    var action: RowMenuAction? = nil
    var submenu: [RowMenuEntry] = []
    var separatorBefore = false

    var isCustomExpiration: Bool { id == "ttl-custom" }
    /// A line of explanation inside a menu, never an action.
    var isNote: Bool { id == "ttl-note" }

    enum KeyHint: Equatable {
        case returnKey            // ↩
        case optionReturn         // ⌥↩
        case optionCommandReturn  // ⌥⌘↩ (paste with the last transform; feature-06)
        case pin, reveal, save, delete
    }
}

extension HistoryRow {
    var canTransformText: Bool { hasPlainText && !isProtected && !unreadable && !isProxy && !hasFileURL }
}

struct RowDeliveryLabels {
    let autoPasteEnabled: Bool

    /// The return arrow belongs to Paste.
    var symbol: String { autoPasteEnabled ? "return" : "doc.on.doc" }

    var title: String {
        autoPasteEnabled ? String(localized: "Paste") : String(localized: "Copy")
    }

    var plainText: String {
        autoPasteEnabled ? String(localized: "Paste as text") : String(localized: "Copy as text")
    }

    var transform: String {
        autoPasteEnabled ? String(localized: "Paste with transform") : String(localized: "Copy with transform")
    }

    var masked: String {
        autoPasteEnabled
            ? String(localized: "Paste unavailable while masked")
            : String(localized: "Copy unavailable while masked")
    }

    var missingOriginal: String {
        autoPasteEnabled
            ? String(localized: "Locate the original before pasting.")
            : String(localized: "Locate the original before copying.")
    }

    func explicitCopy(alongsidePrimary: Bool) -> RowMenuEntry {
        let label: String
        if autoPasteEnabled {
            label = String(localized: "Copy without pasting")
        } else {
            label = alongsidePrimary ? String(localized: "Copy original") : title
        }
        return RowMenuEntry(id: "copy", title: label, systemImage: "doc.on.doc", action: .copyWithoutPasting)
    }
}

/// One row's action menu, as data. Pure so the matrix (which entries show for which
/// row shape/state) unit-tests without SwiftUI or AppKit, and so the .contextMenu and
/// the keyboard action menu render the same entries.
enum RowMenuModel {
    static func expirationItems(pinned: Bool) -> [RowMenuEntry] {
        var items = RowMenuTTL.allCases.map { choice in
            RowMenuEntry(id: "ttl-\(choice.rawValue)", title: choice.title,
                         systemImage: "timer", action: .setTTL(choice))
        }
        items.append(RowMenuEntry(id: "ttl-custom", title: String(localized: "Custom…"), systemImage: "calendar",
                                  separatorBefore: true))
        if pinned {
            items.append(RowMenuEntry(id: "ttl-note", title: String(localized: "A pin keeps the record past its deadline."),
                                      systemImage: ""))
        }
        return items
    }

    /// Empty while locked, including a menu opened before a state transition.
    static func sections(for row: HistoryRow, isLocked: Bool, transforms: [Transform] = [],
                         isMasked: Bool = false, revealed: Bool = false,
                         autoPasteEnabled: Bool = true, repeatTransform: TransformID? = nil,
                         previewTransforms: [(id: TransformID, title: String, isMedia: Bool)]? = nil,
                         strip: Bool = false) -> [[RowMenuEntry]] {
        guard !isLocked else { return [] }
        if row.isDamaged { return damaged }
        let labels = RowDeliveryLabels(autoPasteEnabled: autoPasteEnabled)
        var sections: [[RowMenuEntry]] = []

        if row.isAvailable {
            var delivery = [RowMenuEntry(id: "paste", title: labels.title,
                                         systemImage: labels.symbol,
                                         keyHint: .returnKey, action: .paste)]
            if row.hasPlainText && !isMasked {
                delivery.append(RowMenuEntry(id: "paste-plain", title: labels.plainText,
                                             systemImage: "doc.plaintext",
                                             keyHint: .optionReturn, action: .pastePlainText))
            }
            // The primary action can apply a source rule even when automatic paste is off.
            delivery.append(labels.explicitCopy(alongsidePrimary: true))
            if !isMasked && row.revision != nil {
                delivery.append(RowMenuEntry(id: "save-to-file", title: String(localized: "Save to File…"),
                                             systemImage: "square.and.arrow.down",
                                             keyHint: .save, action: .saveToFile))
            }
            sections.append(delivery)
        }

        var stateSection: [RowMenuEntry] = [
            RowMenuEntry(id: "pin",
                         title: row.pinned ? String(localized: "Unpin") : String(localized: "Pin"),
                         systemImage: row.pinned ? "pin.slash" : "pin",
                         keyHint: .pin, action: .togglePin)
        ]
        if !isMasked && !row.unreadable {
            if !row.isProtected && row.isProxy {
                stateSection.append(row.originalUnavailable
                    ? RowMenuEntry(id: "relink", title: String(localized: "Locate original…"),
                                   systemImage: "folder.badge.questionmark", action: .relinkProxy)
                    : RowMenuEntry(id: "finder", title: String(localized: "Go to Folder"), systemImage: "folder",
                                   action: .showInFinder))
            } else if row.canEditInline && (!row.isProtected || (revealed && !strip)) {
                stateSection.append(RowMenuEntry(id: "edit", title: String(localized: "Edit item…"),
                                                 systemImage: "pencil", action: .editItem))
            }
        }
        let expirations = expirationItems(pinned: row.pinned).filter { !isMasked || !$0.isCustomExpiration }
        stateSection.append(RowMenuEntry(id: "ttl", title: String(localized: "Set expiration"), systemImage: "timer",
                                         submenu: expirations))
        // ui-17: escalate to the Secrets category. Offered only for a non-secret row (an
        // already-secret row has nothing to escalate), the same isSecretShaped gate the inline
        // shield reads, so the menu and the cluster never disagree.
        if !isMasked && !row.isProtected && row.isAvailable {
            stateSection.append(RowMenuEntry(id: "move-to-secure", title: String(localized: "Move to Secrets…"),
                                             systemImage: "checkmark.shield", action: .moveToSecure))
        }
        if !isMasked && row.isProtected && row.isAvailable && row.revision != nil {
            stateSection.append(RowMenuEntry(id: "move-out", title: String(localized: "Move out of Secrets…"),
                                             systemImage: "lock.open", action: .moveOutOfSecrets))
        }
        if row.canRevealInRow(recording: isMasked || revealed) {
            stateSection.append(RowMenuEntry(id: "reveal", title: revealed ? String(localized: "Hide again")
                                                 : String(localized: "Reveal…"),
                                             systemImage: revealed ? "eye.slash" : "eye",
                                             keyHint: .reveal, action: .reveal))
        }
        sections.append(stateSection)

        // Only a preview can supply verified media actions. Repeat still applies to text only.
        let textTransforms = !isMasked && row.canTransformText ? transforms : []
        let choices = previewTransforms ?? textTransforms.map { (id: $0.id, title: $0.displayTitle, isMedia: false) }
        var convert: [RowMenuEntry] = []
        if !isMasked, !row.isProtected, row.isAvailable, !choices.isEmpty {
            let textOnly = row.canTransformText && !choices.contains { $0.isMedia }
            let title = textOnly ? labels.transform : String(
                localized: "preview.more.transform", defaultValue: "Transform",
                comment: "Preview More submenu for actions that can copy or save a result."
            )
            convert.append(
                RowMenuEntry(id: "transform", title: title,
                             systemImage: "wand.and.stars",
                             submenu: choices.map { t in
                                 RowMenuEntry(id: "transform-\(t.id.rawValue)", title: t.title,
                                              systemImage: "wand.and.stars",
                                              action: .pasteWithTransform(t.id))
                             })
            )
        }

        // Open URL only for link rows that are not secret-shaped: a redacted or
        // credential-labelled link must not offer a content-reading action. The read
        // itself (fullPreview) still fail-closes if this races a state change.
        if !isMasked, row.primaryType == .link, row.canTransformText {
            convert.append(RowMenuEntry(id: "open-url", title: String(localized: "Open link…"),
                                        systemImage: "arrow.up.right.square", action: .openURL))
        }

        if let id = repeatTransform, !row.isProtected, row.isAvailable,
           textTransforms.contains(where: { $0.id == id }) {
            convert.append(RowMenuEntry(id: "repeat-transform", title: String(localized: "Repeat transform"),
                                        systemImage: "repeat", keyHint: .optionCommandReturn,
                                        action: .pasteWithTransform(id)))
        }
        if !convert.isEmpty { sections.append(convert) }

        var info: [RowMenuEntry] = []
        if !isMasked, row.hasIgnorableApp {
            let app = row.isProtected ? nil : row.sourceAppName ?? row.sourceBundleID
            let title = app.map { String(localized: "Never capture from \u{201C}\($0)\u{201D}") }
                ?? String(localized: "Never capture from this app")
            info.append(RowMenuEntry(id: "never-capture", title: title,
                                     systemImage: "nosign", action: .neverCaptureFromApp))
        }
        info.append(RowMenuEntry(id: "details", title: String(localized: "Show details"),
                                 systemImage: "info.circle", action: .showDetails))
        sections.append(info)

        return sections + damaged
    }

    /// Delete alone. A damaged record offers nothing else, because only its id is known.
    static var damaged: [[RowMenuEntry]] {
        [[RowMenuEntry(id: "delete", title: String(localized: "Delete"), systemImage: "trash",
                       isDestructive: true, keyHint: .delete, action: .delete)]]
    }
}
#endif
