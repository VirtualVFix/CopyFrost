// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

// Read the text in fixture screenshots, one line of text per line, into a .txt file next to each picture.

import Foundation
import Vision

guard CommandLine.arguments.count > 2 else { exit(2) }
let known = try VNRecognizeTextRequest().supportedRecognitionLanguages()
let wanted = CommandLine.arguments[1]
let languages = [known.first { $0 == wanted || $0.hasPrefix(wanted + "-") }, "en-US"].compactMap { $0 }
for path in CommandLine.arguments.dropFirst(2) {
    let picture = URL(fileURLWithPath: path)
    let request = VNRecognizeTextRequest()
    request.recognitionLanguages = languages
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(url: picture).perform([request])
    let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    try (lines.joined(separator: "\n") + "\n").write(to: picture.deletingPathExtension().appendingPathExtension("txt"),
                                                     atomically: true, encoding: .utf8)
}
