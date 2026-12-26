// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public actor TransformEngine {
    public enum EngineError: Error { case unavailable }

    private let runner: any RecipeExecuting
    private let classifier = Classifier()
    private static let unusableResult = TransformFailure("This result cannot be used.")

    public init() { runner = TransformWorkerClient() }

    // Only the SwiftPM tests link a local evaluator.
    init(runner: any RecipeExecuting) { self.runner = runner }

    func executeRecipe(source: String, mode: RecipeMode, input: String) async throws -> String {
        try Task.checkCancellation()
        let request = try RecipeRequest(source: source, mode: mode, input: input)
        let reply = try await runner.execute(request)
        try Task.checkCancellation()
        return try reply.validatedOutput()
    }

    /// Only legacy built-in tests use the original-request fallback. Live callers use preparePaste.
    func transformedPaste(_ request: PasteRequest, transform: Transform) async -> PasteRequest {
        let rejected = PasteRequest(formats: [], plainText: nil, concealed: request.concealed, sourceBundleID: nil)
        guard case .builtin = transform else { return rejected }
        do { return try await preparePaste(request, transform: transform) }
        catch let failure as TransformFailure where failure == Self.unusableResult { return rejected }
        catch { return request }
    }

    public func preparePaste(_ request: PasteRequest, transform: Transform,
                             options: TransformOptions = .init()) async throws -> PasteRequest {
        guard !request.concealed, let plain = request.plainText else { throw EngineError.unavailable }
        let output = try await apply(transform, to: plain, options: options)
        try Task.checkCancellation()
        // Even a deterministic conversion can turn ordinary prose into a sensitive-looking token.
        // Eligibility for preview never relaxes the publication policy for the resulting bytes.
        let classification = classifier.classify(text: output, types: [PasteboardUTI.utf8PlainText])
        let protected = classification.rule != .tag || classification.labels.contains(where: \.isCredentialShape)
        return PasteRequest(
            formats: [PasteRequest.Format(uti: PasteboardUTI.utf8PlainText, data: Data(output.utf8))],
            plainText: output,
            concealed: protected,
            sourceBundleID: request.sourceBundleID
        )
    }

    public func apply(_ transform: Transform, to input: String,
                      options: TransformOptions = .init()) async throws -> String {
        try Task.checkCancellation()
        try TransformLimits.check(input)
        let result: String
        switch transform {
        case .builtin(let builtin):
            result = try builtin.apply(input, options: options)
        case .recipe(let recipe):
            guard recipe.enabled else { throw EngineError.unavailable }
            result = try await executeRecipe(source: recipe.source, mode: recipe.mode, input: input)
        case .userScript:
            throw EngineError.unavailable
        }
        try Task.checkCancellation()
        let output = try TransformLimits.result(result)
        guard permitsOutput(output, transform: transform, input: input) else { throw Self.unusableResult }
        try Task.checkCancellation()
        return output
    }

    /// Validate stored-clip results in the host, before either preview or paste can receive them.
    private func permitsOutput(_ output: String, transform: Transform, input: String) -> Bool {
        let types = [PasteboardUTI.utf8PlainText]
        let outcome = classifier.classify(text: output, types: types)
        if outcome.rule == .tag { return !outcome.labels.contains(where: \.isCredentialShape) }

        // These deterministic outputs can look like high-entropy tokens. A padded Base64
        // encoding can also match an assignment exactly. The publication check still
        // treats classifier-positive output as protected regardless of the conversion.
        guard outcome.rule == .shortTTL else { return false }
        switch transform {
        case .builtin(.base64Encode):
            guard outcome.labels == [.highEntropySecret] ||
                    (outcome.labels == [.dotenvLine] && output.hasSuffix("==")) else { return false }
        case .builtin(.jsonMinify) where output.first == "{" || output.first == "[":
            guard outcome.labels == [.highEntropySecret] else { return false }
        default: return false
        }
        let original = classifier.classify(text: input, types: types)
        return original.rule == .tag && !original.labels.contains(where: \.isCredentialShape)
    }
}
