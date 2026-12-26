// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if SWIFT_PACKAGE
import CopyFrostCore
#endif

enum RecipeProcessLimits {
    static let deadline: DispatchTimeInterval = .milliseconds(200)
    static let maxResidentBytes = 96 * 1024 * 1024

    static func permits(now: DispatchTime, deadline: DispatchTime, residentBytes: Int) -> Bool {
        now < deadline && (1...maxResidentBytes).contains(residentBytes)
    }
}

/// The service revalidates the wire values before decoding or allocating any evaluator state.
enum RecipeWorker {
    static func evaluate(mode: Int, source: Data, input: Data) -> RecipeReply {
        guard mode == 1 || mode == 2, !source.isEmpty, source.count <= TransformLimits.sourceBytes,
              input.count <= TransformLimits.bytes,
              let program = String(data: source, encoding: .utf8),
              let text = String(data: input, encoding: .utf8)
        else { return .invalid }
        do {
            try Task.checkCancellation()
            let output = try RecipeProgram.run(program, mode: mode == 1 ? .steps : .code, input: text)
            try Task.checkCancellation()
            return RecipeReply(code: 0, output: Data(try TransformLimits.result(output).utf8))
        } catch let error as TransformFailure {
            return .failure(error)
        } catch {
            return .unavailable
        }
    }
}
