// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore

/// The guide's words follow what the app does right now: a new install saves nothing yet,
/// and neither Finish nor Skip ends a pause.
extension SetupStep {
    func detail(firstRun: Bool, status: SetupStatus = SetupStatus()) -> String {
        switch self {
        case .activities where !firstRun:
            "Choose activities for suggested shortcuts. Your current settings stay in place until you apply changes."
        case .activities:
            "Choose activities for suggested shortcuts or skip setup to use Basic." +
                (status.startsSaving ? " CopyFrost starts saving new copies when you finish or skip." : "")
        case .filters: "Filters help you find saved copies. Choose which shortcuts appear above the list."
        case .transforms: "A transform makes a new version of a copy, like plain text from a formatted paragraph."
        case .layout: "Choose how to browse saved copies and what happens when you click one."
        case .capture: "Choose which media to keep\(AppSettings.offersAutoPaste ? " and how to paste saved items" : "")."
        case .privacy: "Protect History when you step away, reveal secrets or share your screen."
        case .review: firstRun ? "Choose Edit to revisit a step. Finish setup applies these choices."
            : "Choose Edit to revisit a step. Your current settings stay in place until you apply changes."
        }
    }
}

extension SetupStatus {
    /// Finish or Skip is what starts saving. A pause stays a pause.
    var startsSaving: Bool { awaitingSetup && !paused }

    var captureTitle: String { paused ? "Monitoring paused" : "Automatic history" }

    var captureNote: String {
        if paused { return "Resume from the menu bar to save new copies." }
        return (awaitingSetup ? "CopyFrost starts saving when you finish or skip setup. " : "") +
            "Choose Pause in the menu bar to stop saving new copies. Your History stays available."
    }

    var finishNote: String {
        if paused { return "Monitoring will stay paused. Choose Resume in the menu bar when you’re ready." }
        return (awaitingSetup ? "CopyFrost starts saving new copies when you finish." : "CopyFrost saves new copies automatically.") +
            " Choose Pause in the menu bar to take a break."
    }
}

/// Shown once after the guide closes.
public enum SetupOutcome: Equatable, Sendable {
    case finished, skipped(basic: Bool), closed

    public func message(paused: Bool, historyFull: Bool) -> String {
        let saving = paused ? "Monitoring is still paused." :
            historyFull ? "Not enough storage. Saving is paused." : "New copies are saved automatically."
        switch self {
        case .finished: return "Setup complete. " + saving
        case .skipped(basic: true): return "Basic is active. " + saving
        case .skipped: return "Setup skipped. " + saving
        case .closed: return "Setup closed. Your earlier choices are intact."
        }
    }
}

extension SetupSnapshot {
    /// What gets weaker, in the words of the choice that changes it.
    func privacyEffects(from old: AppSettings) -> [String] {
        var effects: [String] = []
        if old.lockOnScreenLock && !settings.lockOnScreenLock {
            effects.append("Locking macOS will no longer lock CopyFrost.")
        }
        if old.credentialRevealPolicy == .everyTime && settings.credentialRevealPolicy == .onceUntilLock {
            effects.append("One verification will cover further reveals until CopyFrost locks.")
        }
        if old.recordingMode.requestsExclusion && !settings.recordingMode.requestsExclusion {
            effects.append("CopyFrost will no longer ask recorders to leave it out.")
        }
        if old.maskWhileRecording && !settings.maskWhileRecording && settings.recordingMode != .manualMask {
            effects.append("CopyFrost will no longer mask items when it detects a recording.")
        }
        return effects.isEmpty ? ["These changes reduce protection for History or secrets."] : effects
    }

    /// The set a list uses after applying. Several activities are saved together as Custom.
    func setName(_ library: SetupLibrary, catalog: SetupCatalog) -> String {
        let pins = self[library], group = pins.suggestedBy ?? activities
        if pins.usesCustom || group.count > 1 { return "Custom" }
        return group.first.flatMap { catalog.activity($0)?.choice.name } ?? catalog.basic.choice.name
    }
}
