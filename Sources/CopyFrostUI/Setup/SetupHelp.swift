// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import Foundation
import SwiftUI
import CopyFrostCore

/// "How it works" for one step.
struct SetupHelp {
    struct Section: Identifiable, Equatable {
        let title: String
        let text: String
        /// An example stands in a box.
        var example = false
        var id: String { title }
    }

    let title: String
    let path: String
    let sections: [Section]

    init(_ step: SetupStep, draft: SetupDraft, catalog: SetupCatalog, status: SetupStatus) {
        let value = draft.value, settings = draft.value.settings, first = draft.firstRun
        switch step {
        case .activities:
            title = String(localized: "How activities shape setup"); path = String(localized: "Activity sets")
            let filterCount = value.filters.ids.count, transformCount = value.transforms.ids.count
            let filters = filterCount == 1 ? String(localized: "1 filter") : String(localized: "\(filterCount) filters")
            let transforms = transformCount == 1 ? String(localized: "1 transform")
                : String(localized: "\(transformCount) transforms")
            let names = value.activities.compactMap { catalog.activity($0)?.choice.name }.joined(separator: " + ")
            sections = [
                .init(title: String(localized: "Start with what you do"), text: String(localized: "Pick one activity or combine several. Each suggests filters for finding copies and transforms for preparing them to paste.")),
                .init(title: names.isEmpty ? catalog.basic.choice.name : names, text: String(localized: "You’ll start with \(filters) and \(transforms). Shared shortcuts appear only once. You can change both lists in the next steps."), example: true),
                .init(title: String(localized: "Keep Basic if you’re unsure"), text: String(localized: "Try the usual shortcuts for text, links and photos. Choosing an activity leaves saving and privacy settings alone."))
            ]
        case .filters:
            title = String(localized: "How History filters work"); path = String(localized: "Filters")
            let multiple = settings.allowMultipleFilterMatches
            sections = [
                .init(title: String(localized: "Find a saved copy"), text: String(localized: "A filter narrows the list in History. Check a filter to give it a shortcut when it has matches. Unchecking it leaves your copies in All.")),
                .init(title: multiple ? String(localized: "Multiple matches are on") : String(localized: "One best match is on"), text: multiple ?
                    String(localized: "One item can appear under several filters. All keeps a single entry. Turn this off to show it only in its best filter and All.") :
                    String(localized: "Each copy appears in All and its most specific matching filter. If two filters match equally well, the first one in your list wins.")),
                .init(title: String(localized: "Suggested or Custom"), text: String(localized: "Checking or unchecking a filter switches this list to Custom. Suggested restores the activity defaults. Finish setup to save changes."))
            ]
        case .transforms:
            title = String(localized: "How transforms work"); path = String(localized: "Transforms")
            sections = [
                .init(title: String(localized: "Prepare a copy for pasting"), text: String(localized: "Select a copy in History and open Transform. Choose an action and review the result before using it. The original stays in History unless you explicitly replace it.")),
                .init(title: String(localized: "Built-in and pinned"), text: String(localized: "Built-in actions come with CopyFrost. Pin a built-in or your own action to put it first for matching copies. Unpinning leaves it in All transforms. Disabling it makes it unavailable even when pinned.")),
                .init(title: String(localized: "Suggested or Custom"), text: String(localized: "Checking or unchecking a transform switches this list to Custom. Filter choices stay separate. Finish setup to save changes."))
            ]
        case .layout:
            title = String(localized: "Choosing a History layout"); path = String(localized: "View")
            sections = [
                .init(title: String(localized: "Two ways to preview"), text: String(localized: "Side preview shows the selected copy beside the list. Space peek expands a row as you click it or use ↑ ↓. In List only, press Space to open or close a preview.")),
                .init(title: String(localized: "Your layout") + " · " + value.layout.choice.name, text: [value.layout.choice.description, value.layoutHint(canPaste: status.canPaste)].asSentences, example: true),
                .init(title: String(localized: "Quick strip"), text: String(localized: "Use arrows to browse cards. Space previews a card. Return uses the selection. Drag the left or right edge to resize. In Full history, every edge and corner works.")),
                .init(title: String(localized: "Appearance"), text: String(localized: "System follows your Mac. Light and Dark keep CopyFrost in the selected appearance."))
            ]
        case .capture:
            title = String(localized: "Saving and reusing copies"); path = String(localized: "Capture")
            var parts: [Section] = [
                .init(title: String(localized: "What goes into History"), text: status.awaitingSetup
                    ? String(localized: "Nothing is saved until you finish or skip setup. After that, CopyFrost saves eligible new copies on this Mac while it runs. Choose Pause in the menu bar to skip new copies and keep using History. Resume saves only future copies. Quit closes CopyFrost.")
                    : String(localized: "CopyFrost saves eligible new copies on this Mac while it runs. Choose Pause in the menu bar to skip new copies and keep using History. Resume saves only future copies. Quit closes CopyFrost.")),
                .init(title: String(localized: "Example · Copying a meeting link"), text: String(localized: "If you copy a link while monitoring is paused, it stays on the macOS clipboard until replaced. Resuming does not add it to History."), example: true),
                .init(title: String(localized: "Media and storage"), text: String(localized: "Images, videos and audio have separate clipboard choices. Choose folders for images and videos independently in Settings → Capture. Keep up to \(settings.maxItems) unpinned items. A proxy stores a link to the original, so a moved or deleted file may need locating."))
            ]
            #if COPYFROST_AUTO_PASTE
            parts.insert(.init(title: String(localized: "Using saved items"), text: [
                SetupPreferences.deliveryNote(pastes: settings.autoPasteEnabled, canPaste: status.canPaste, asks: status.asksForPaste),
                String(localized: "You can change delivery later in General → Menu & paste.")].asSentences), at: 0)
            #endif
            sections = parts
        case .privacy:
            title = String(localized: "Protecting your History"); path = String(localized: "Security")
            sections = [
                .init(title: String(localized: "Locking History"), text: [
                    settings.lockOnScreenLock ? String(localized: "After macOS locks, unlock CopyFrost separately to see saved copies.") :
                        String(localized: "Locking macOS alone won’t lock CopyFrost. Turn on the switch to require a separate unlock. Your inactivity timer is independent."),
                    String(localized: "Locking CopyFrost stops capture until you unlock it.")].asSentences),
                .init(title: String(localized: "Try Test Mac lock"), text: String(localized: "The preview shows what you’ll see after unlocking your Mac. It only uses example items and never locks your computer."), example: true),
                .init(title: String(localized: "Secrets"), text: String(localized: "Secrets stay hidden until you reveal them. Their timer applies to newly saved secrets. Verifying every reveal asks you to confirm your identity each time you look.")),
                .init(title: String(localized: "Recording and masking"), text: String(localized: "Exclusion asks a compatible recorder to leave CopyFrost out of its video. Masking hides items on your screen. The combined option adds masking when a recording is detected. Some recorders ignore exclusion, and external cameras can escape detection."))
            ]
        case .review:
            title = String(localized: "What happens when you finish"); path = String(localized: "General")
            sections = [
                .init(title: String(localized: "Review before applying"), text: String(localized: "Edit takes you back to that choice. Switch between the sample views to check the effects. Looking at a preview never changes your clipboard.")),
                .init(title: first ? String(localized: "Finish setup") : String(localized: "Apply changes"), text: String(localized: "Your preferences take effect together. Applying them never ends a pause."), example: true),
                .init(title: String(localized: "Skip setup"), text: first ? [
                    status.startsSaving ? String(localized: "Keep your current choices and start saving new copies.") : String(localized: "Keep your current choices."),
                    String(localized: "A reminder lets you pick up where you left off.")].asSentences :
                    String(localized: "Close the guide without applying these changes. Your earlier settings stay in place."))
            ]
        }
    }
}

struct SetupHelpSheet: View {
    let help: SetupHelp
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(help.title).font(.system(size: 16, weight: .semibold)).accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(help.sections) { section in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.title).font(.system(size: 13, weight: .semibold))
                            Text(section.text).font(.system(size: 12.5)).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(section.example ? 11 : 0)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background { if section.example { Color.clear.libraryCard() } }
                        .accessibilityElement(children: .combine)
                    }
                }.padding(.trailing, 4)
            }
            .frame(maxHeight: 400).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("setup.help.detail")
            HStack {
                Text(String(localized: "Settings → \(help.path)")).settingsNote()
                Spacer()
                Button("Done", action: close).buttonStyle(ReviewButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("setup.help.done")
            }
        }
        .padding(20).frame(width: 480)
        .background(ProtectedWindowAttachment())
        .onExitCommand(perform: close)
    }
}
#endif
