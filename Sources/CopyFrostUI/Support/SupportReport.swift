// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
import CopyFrostCore
import Darwin
import Foundation

/// What a bug report says about the Mac. No device name, serial number or user name.
struct SupportEnvironment: Equatable, Sendable {
    let line: String

    init(version: String?, build: String?, system: String, chip: String) {
        let number = version.flatMap { $0.isEmpty ? nil : $0 } ?? "0.0.0"
        let suffix = build.flatMap { $0.isEmpty ? nil : " (build \($0))" } ?? ""
        line = "CopyFrost \(number)\(suffix) · \(system) · \(chip)"
    }

    static var current: Self {
        let info = Bundle.main.infoDictionary
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let patch = system.patchVersion == 0 ? "" : ".\(system.patchVersion)"
        // Asks the hardware, so an Intel build under Rosetta still reports the real chip family.
        var arm: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let known = sysctlbyname("hw.optional.arm64", &arm, &size, nil, 0) == 0
        return Self(version: info?["CFBundleShortVersionString"] as? String,
                    build: info?["CFBundleVersion"] as? String,
                    system: "macOS \(system.majorVersion).\(system.minorVersion)\(patch)",
                    chip: known && arm == 1 ? "Apple silicon" : "Intel")
    }
}

/// One frozen copy of the activity log: what the preview shows is what goes out.
public struct SupportLog: Equatable, Sendable {
    let text: String
    let count: Int

    /// Uses the Logs export, which keeps fixed fields and drops messages, names and identifiers.
    @MainActor
    public init?(entries: [LogEntry]) {
        guard let data = try? ActivityExport.data(from: entries, level: nil, source: nil, search: "")
        else { return nil }
        text = String(decoding: data, as: UTF8.self)
        count = entries.count
    }

    var events: String { count == 1 ? "1 event" : "\(count) events" }
    var summary: String { "App logs attached · " + events }
}

struct SupportReport: Equatable, Sendable {
    let subject: String
    let text: String

    init(form: SupportForm, values: [SupportField.Key: String], environment: SupportEnvironment, log: SupportLog?) {
        func value(_ key: SupportField.Key) -> String {
            (values[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        subject = "CopyFrost \(form.reportName): \(value(.subject))"
        var parts = form.fields.filter { !value($0.id).isEmpty }.map { $0.title + "\n" + value($0.id) }
        if form.takesLogs {
            parts.append("App and system\n" + environment.line)
            if let log { parts.append("App logs (\(log.events))\n" + log.text) }
        }
        text = parts.joined(separator: "\n\n")
    }
}
#endif
