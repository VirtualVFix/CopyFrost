// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import Foundation
import CopyNestCore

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
    case delete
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
        case .oneHour: return (3600, "1 hour")
        case .oneDay: return (86_400, "1 day")
        case .sevenDays: return (7 * 86_400, "7 days")
        case .thirtyDays: return (30 * 86_400, "30 days")
        case .forever: return (nil, "Never")
        }
    }

    var interval: TimeInterval? { spec.interval }
    var title: String { spec.title }
}

/// One rendered menu entry. `keyHint` is DISPLAY-ONLY (the panel key monitor owns the
/// real bindings) and appears only on entries whose keys actually work today (↩ / ⌥↩),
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

    var isCustomExpiration: Bool { id == "ttl-custom" }

    enum KeyHint: Equatable {
        case returnKey            // ↩
        case optionReturn         // ⌥↩
        case optionCommandReturn  // ⌥⌘↩ (paste with the last transform; feature-06)
    }
}

extension HistoryRow {
    var canTransformText: Bool { hasPlainText && !isProtected && !unreadable && !isProxy && !hasFileURL }
}

/// One row's action menu, as data. Pure so the matrix (which entries show for which
/// row shape/state) unit-tests without SwiftUI or AppKit, and so the .contextMenu and
/// the keyboard action menu render the same entries.
enum RowMenuModel {
    static var expirationItems: [RowMenuEntry] {
        RowMenuTTL.allCases.flatMap { choice -> [RowMenuEntry] in
            let item = RowMenuEntry(id: "ttl-\(choice.rawValue)", title: choice.title,
                                    systemImage: "timer", action: .setTTL(choice))
            if choice == .forever {
                return [RowMenuEntry(id: "ttl-custom", title: "Custom…", systemImage: "calendar"), item]
            }
            return [item]
        }
    }

    /// Empty while locked, including a menu opened before a state transition.
    static func sections(for row: HistoryRow, isLocked: Bool, transforms: [Transform] = [],
                         isMasked: Bool = false, revealed: Bool = false) -> [[RowMenuEntry]] {
        guard !isLocked else { return [] }
        var sections: [[RowMenuEntry]] = []

        if row.isAvailable {
            var delivery = [RowMenuEntry(id: "paste", title: "Paste",
                                         systemImage: "arrow.right.doc.on.clipboard",
                                         keyHint: .returnKey, action: .paste)]
            if row.hasPlainText && !isMasked {
                delivery.append(RowMenuEntry(id: "paste-plain", title: "Paste as plain text",
                                             systemImage: "doc.plaintext",
                                             keyHint: .optionReturn, action: .pastePlainText))
            }
            delivery.append(RowMenuEntry(id: "copy", title: "Copy without pasting",
                                         systemImage: "doc.on.doc", action: .copyWithoutPasting))
            if !isMasked && row.revision != nil {
                delivery.append(RowMenuEntry(id: "save-to-file", title: "Save to File…",
                                             systemImage: "square.and.arrow.down", action: .saveToFile))
            }
            sections.append(delivery)
        }

        if !isMasked && !row.unreadable {
            if !row.isProtected && row.isProxy {
                let action = row.originalUnavailable
                    ? RowMenuEntry(id: "relink", title: "Locate original…", systemImage: "folder.badge.questionmark", action: .relinkProxy)
                    : RowMenuEntry(id: "finder", title: "Go to Folder", systemImage: "folder", action: .showInFinder)
                sections.append([action])
            } else if row.canEditInline && (!row.isProtected || revealed) {
                sections.append([RowMenuEntry(id: "edit", title: "Edit item", systemImage: "pencil", action: .editItem)])
            }
        }

        let expirations = isMasked ? expirationItems.filter { !$0.isCustomExpiration } : expirationItems
        var stateSection: [RowMenuEntry] = [
            RowMenuEntry(id: "pin",
                         title: row.pinned ? "Unpin" : "Pin",
                         systemImage: row.pinned ? "pin.slash" : "pin",
                         action: .togglePin),
            RowMenuEntry(id: "ttl", title: "Expiration", systemImage: "timer",
                         submenu: expirations)
        ]
        // ui-17: escalate to the Secrets category. Offered only for a non-secret row (an
        // already-secret row has nothing to escalate), the same isSecretShaped gate the inline
        // shield reads, so the menu and the cluster never disagree. No keyHint: there is no global
        // hotkey for this, and the no-dead-hints rule forbids advertising a key that does nothing.
        if !isMasked && !row.isProtected && row.isAvailable {
            stateSection.append(RowMenuEntry(id: "move-to-secure", title: "Move to Secure",
                                             systemImage: "lock.shield", action: .moveToSecure))
        }
        if !isMasked && row.isProtected && row.isAvailable && row.revision != nil {
            stateSection.append(RowMenuEntry(id: "move-out", title: "Move out of Secrets…",
                                             systemImage: "lock.open", action: .moveOutOfSecrets))
        }
        sections.append(stateSection)

        // "Paste with transform" submenu: a credential cannot be transformed (the done-criterion),
        // so it is offered ONLY for non-secret rows, and only when at least one transform exists.
        // The ⌥⌘↩ hint sits on the submenu PARENT (the hotkey applies the last transform); the
        // children carry no hint.
        if !isMasked, row.canTransformText, !transforms.isEmpty {
            sections.append([
                RowMenuEntry(id: "transform", title: "Paste with transform",
                             systemImage: "wand.and.stars",
                             keyHint: .optionCommandReturn,
                             submenu: transforms.map { t in
                                 RowMenuEntry(id: "transform-\(t.id.rawValue)", title: t.displayTitle,
                                              systemImage: "wand.and.stars",
                                              action: .pasteWithTransform(t.id))
                             })
            ])
        }

        // Open URL only for link rows that are not secret-shaped: a redacted or
        // credential-labelled link must not offer a content-reading action. The read
        // itself (fullPreview) still fail-closes if this races a state change.
        if !isMasked, row.primaryType == .link, row.canTransformText {
            sections.append([
                RowMenuEntry(id: "open-url", title: "Open URL",
                             systemImage: "arrow.up.right.square", action: .openURL)
            ])
        }

        var info: [RowMenuEntry] = []
        if let bundleID = row.sourceBundleID {
            let appName = row.sourceAppName ?? bundleID
            let title = isMasked || row.isProtected
                ? "Never capture from this app" : "Never capture from \u{201C}\(appName)\u{201D}"
            info.append(RowMenuEntry(id: "never-capture", title: title,
                                     systemImage: "nosign", action: .neverCaptureFromApp))
        }
        info.append(RowMenuEntry(id: "details", title: "Show details",
                                 systemImage: "info.circle", action: .showDetails))
        sections.append(info)

        sections.append([
            RowMenuEntry(id: "delete", title: "Delete", systemImage: "trash",
                         isDestructive: true, action: .delete)
        ])
        return sections
    }
}
#endif
