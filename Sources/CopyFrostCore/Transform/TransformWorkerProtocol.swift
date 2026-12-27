// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Security

public enum RecipeMode: String, Codable, CaseIterable, Sendable {
    case steps = "Steps", code = "Code"
}

public struct TransformFailure: LocalizedError, Equatable, Sendable {
    public let line: Int?
    public let reason: String
    public var errorDescription: String? {
        line.map { "Line \($0) · \(reason)" } ?? reason
    }

    public init(_ reason: String, line: Int? = nil) {
        self.line = line
        self.reason = reason
    }

    static let workerUnavailable = TransformFailure("The isolated transform service is unavailable.")
    static let workerTimeout = TransformFailure("The transform service timed out.")
}

public enum TransformLimits {
    public static let bytes = 64 * 1024
    public static let sourceBytes = 4 * 1024

    public static func check(_ text: String) throws {
        guard text.utf8.count <= bytes else { throw TransformFailure("Text exceeds 64 KiB.") }
    }

    public static func result(_ text: String) throws -> String {
        try check(text)
        guard !text.isEmpty else { throw TransformFailure("The result is empty.") }
        return text
    }
}

/// Primitive values only. Neither endpoint exports any host object or accepts a callback interface.
@objc(CopyFrostRecipeServiceV1)
protocol TransformWorkerProtocol {
    func ready(withReply reply: @escaping @Sendable (Int) -> Void)
    func evaluate(_ mode: Int, source: Data, input: Data,
                  withReply reply: @escaping @Sendable (Int, Int, Data) -> Void)
}

struct RecipeRequest: Sendable {
    let mode: Int
    let source: Data
    let input: Data

    init(source: String, mode: RecipeMode, input: String) throws {
        guard !source.isEmpty, source.utf8.count <= TransformLimits.sourceBytes else {
            throw TransformFailure("Use 1–4,096 UTF-8 bytes of source.")
        }
        try TransformLimits.check(input)
        self.mode = mode == .steps ? 1 : 2
        self.source = Data(source.utf8)
        self.input = Data(input.utf8)
    }
}

/// Only a closed diagnostic code and an optional line number cross the error boundary.
public struct RecipeReply: Sendable {
    public let code: Int
    public let line: Int
    public let output: Data

    public init(code: Int, line: Int = 0, output: Data = Data()) {
        self.code = code
        self.line = line
        self.output = output
    }

    public static let invalid = RecipeReply(code: 1)
    public static let unavailable = RecipeReply(code: 2)

    // Append only. The first entry denotes a successful response.
    private static let messages = [
        "", "Check the recipe and its input.", "The isolated transform service is unavailable.",
        "The result is empty.", "Text exceeds 64 KiB.", "Source exceeds 4 KiB.",
        "Use at most 16 instructions.", "Use at most 100 instructions.",
        "Execution exceeded 150 ms.", "Execution limit reached. Simplify the transform.",
        "Use at most 1,000 loop iterations in total.", "Use at most 1,000 iterations.",
        "Use a pattern of 1–160 UTF-8 bytes.", "Use literals, anchors, classes, dot and simple quantifiers only.",
        "A replacement must match at least one character.", "Result exceeds 64 KiB.",
        "Value exceeds 64 KiB.", "Joined result exceeds 64 KiB.", "List exceeds 1,000 values.",
        "List size limit reached.", "Nested lists are unavailable.", "Return a single text string.",
        "Use a HEX, RGB, HSL, HSV or CMYK color with valid channels.", "Unknown variable.", "Unknown list.",
        "Expected text.", "Expected a list.", "Check the operation and its arguments.",
        "Check the expression.", "Simplify this expression.", "Align the indentation.",
        "Start with def transform(text):", "Unsupported function.", "Unsupported method.",
        "Unsupported symbol.", "Choose a supported step.", "Close the quoted string.",
        "Check punctuation.", "Incomplete escape.", "Unsupported escape. Use a raw string for patterns.",
        "Use quoted text arguments.", "Unexpected text after the expression.",
        "Indent the body and use at most eight nested blocks.", "Use for name in values.",
        "Only list append is allowed here.", "Integer is too large.", "Compare whole numbers.",
        "Enter nonempty text to replace.", "Keep all statements inside transform.",
        "Add at least one operation.", "Expected a variable name.",
        "Enter the text to add."
    ]

    public static func failure(_ error: TransformFailure) -> Self {
        let index = messages.firstIndex(of: error.reason) ?? invalid.code
        return Self(code: max(1, index), line: error.line ?? 0)
    }

    func validatedOutput() throws -> String {
        guard Self.messages.indices.contains(code), (0...TransformLimits.sourceBytes).contains(line)
        else { throw TransformFailure.workerUnavailable }
        if code != 0 {
            guard output.isEmpty else { throw TransformFailure.workerUnavailable }
            throw TransformFailure(Self.messages[code], line: line == 0 ? nil : line)
        }
        guard line == 0, !output.isEmpty, output.count <= TransformLimits.bytes,
              let text = String(data: output, encoding: .utf8) else { throw TransformFailure.workerUnavailable }
        return try TransformLimits.result(text)
    }
}

enum TransformPeer {
    static let applicationID = "ai.copyfrost.CopyFrost"
    static let serviceID = "ai.copyfrost.CopyFrost.TransformService"

    static func permitsServiceEntitlements(_ keys: Set<String>) -> Bool {
        let sandbox = "com.apple.security.app-sandbox"
        let allowed: Set<String> = [sandbox, "application-identifier", "com.apple.application-identifier",
                                    "com.apple.developer.team-identifier"]
        return keys.contains(sandbox) && keys.isSubset(of: allowed)
    }

    // A missing team, ad hoc signature or unsandboxed build disables recipe execution.
    static let requirement: String? = {
        #if TRANSFORM_SERVICE
        let ownID = serviceID, peerID = applicationID
        #else
        let ownID = applicationID, peerID = serviceID
        #endif
        guard Bundle.main.bundleIdentifier == ownID,
              let task = SecTaskCreateFromSelf(nil),
              SecTaskCopyValueForEntitlement(task, "com.apple.security.app-sandbox" as CFString, nil) as? Bool == true
        else { return nil }

        var code: SecCode?
        var file: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
              SecCodeCopySigningInformation(file, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let values = info as? [String: Any],
              values[kSecCodeInfoIdentifier as String] as? String == ownID,
              let team = values[kSecCodeInfoTeamIdentifier as String] as? String,
              team.utf8.count == 10, team.utf8.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) })
        else { return nil }
        #if TRANSFORM_SERVICE
        guard let entitlements = values[kSecCodeInfoEntitlementsDict as String] as? [String: Any],
              permitsServiceEntitlements(Set(entitlements.keys)) else { return nil }
        #endif
        return "anchor apple generic and identifier \"\(peerID)\" and certificate leaf[subject.OU] = \"\(team)\""
    }()
}
