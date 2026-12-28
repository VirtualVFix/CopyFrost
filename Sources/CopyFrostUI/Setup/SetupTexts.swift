// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

/// The guide's words follow what the app does right now: a new install saves nothing yet,
/// and neither Finish nor Skip ends a pause.
extension SetupStep {
    func detail(firstRun: Bool, status: SetupStatus = SetupStatus()) -> String {
        switch self {
        case .activities where !firstRun:
            String(localized: "Choose activities for suggested shortcuts. Your current settings stay in place until you apply changes.")
        case .activities:
            [String(localized: "Choose activities for suggested shortcuts or skip setup to use Basic."),
             status.startsSaving ? String(localized: "CopyFrost starts saving new copies when you finish or skip.") : nil]
                .compactMap { $0 }.asSentences
        case .filters: String(localized: "Filters help you find saved copies. Choose which shortcuts appear above the list.")
        case .transforms: String(localized: "A transform makes a new version of a copy, like plain text from a formatted paragraph.")
        case .layout: String(localized: "Choose how to browse saved copies and what happens when you click one.")
        case .capture: AppSettings.offersAutoPaste ? String(localized: "Choose which media to keep and how to paste saved items.")
            : String(localized: "Choose which media to keep.")
        case .privacy: String(localized: "Protect History when you step away, reveal secrets or share your screen.")
        case .review: firstRun ? String(localized: "Choose Edit to revisit a step. Finish setup applies these choices.")
            : String(localized: "Choose Edit to revisit a step. Your current settings stay in place until you apply changes.")
        }
    }
}

extension SetupStatus {
    /// Finish or Skip is what starts saving. A pause stays a pause.
    var startsSaving: Bool { awaitingSetup && !paused }

    var captureTitle: String { paused ? String(localized: "Monitoring paused") : String(localized: "Automatic history") }

    var captureNote: String {
        if paused { return String(localized: "Resume from the menu bar to save new copies.") }
        let pause = String(localized: "Choose Pause in the menu bar to stop saving new copies. Your History stays available.")
        guard awaitingSetup else { return pause }
        return [String(localized: "CopyFrost starts saving when you finish or skip setup."), pause].asSentences
    }

    var finishNote: String {
        if paused { return String(localized: "Monitoring will stay paused. Choose Resume in the menu bar when you’re ready.") }
        let saving = awaitingSetup ? String(localized: "CopyFrost starts saving new copies when you finish.")
            : String(localized: "CopyFrost saves new copies automatically.")
        return [saving, String(localized: "Choose Pause in the menu bar to take a break.")].asSentences
    }
}

/// Shown once after the guide closes.
public enum SetupOutcome: Equatable, Sendable {
    case finished, skipped(basic: Bool), closed

    public func message(paused: Bool, historyFull: Bool) -> String {
        let saving = paused ? String(localized: "Monitoring is still paused.") :
            historyFull ? String(localized: "Not enough storage. Saving is paused.")
            : String(localized: "New copies are saved automatically.")
        switch self {
        case .finished: return [String(localized: "Setup complete."), saving].asSentences
        case .skipped(basic: true): return [String(localized: "Basic is active."), saving].asSentences
        case .skipped: return [String(localized: "Setup skipped."), saving].asSentences
        case .closed: return String(localized: "Setup closed. Your earlier choices are intact.")
        }
    }
}

extension SetupSnapshot {
    /// What gets weaker, in the words of the choice that changes it.
    func privacyEffects(from old: AppSettings) -> [String] {
        var effects: [String] = []
        if old.lockOnScreenLock && !settings.lockOnScreenLock {
            effects.append(String(localized: "Locking macOS will no longer lock CopyFrost."))
        }
        if old.credentialRevealPolicy == .everyTime && settings.credentialRevealPolicy == .onceUntilLock {
            effects.append(String(localized: "One verification will cover further reveals until CopyFrost locks."))
        }
        if old.recordingMode.requestsExclusion && !settings.recordingMode.requestsExclusion {
            effects.append(String(localized: "CopyFrost will no longer ask recorders to leave it out."))
        }
        if old.maskWhileRecording && !settings.maskWhileRecording && settings.recordingMode != .manualMask {
            effects.append(String(localized: "CopyFrost will no longer mask items when it detects a recording."))
        }
        return effects.isEmpty ? [String(localized: "These changes reduce protection for History or secrets.")] : effects
    }

    /// Several activities are saved together as Custom.
    func savesAsCustom(_ library: SetupLibrary) -> Bool {
        self[library].usesCustom || (self[library].suggestedBy ?? activities).count > 1
    }

    /// The set a list uses after applying.
    func setName(_ library: SetupLibrary, catalog: SetupCatalog) -> String {
        if savesAsCustom(library) { return String(localized: "Custom") }
        let group = self[library].suggestedBy ?? activities
        return group.first.flatMap { catalog.activity($0)?.choice.name } ?? catalog.basic.choice.name
    }
}
