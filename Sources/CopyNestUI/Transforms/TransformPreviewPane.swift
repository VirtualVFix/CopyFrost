// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI
import CopyNestCore

struct TerminalWidthPicker: View {
    @Binding var width: TerminalWidth
    @State private var custom = ""
    @State private var editing = false

    private var valid: Int? {
        guard custom.allSatisfy({ $0.isASCII && $0.isNumber }),
              let n = Int(custom), n > 0 else { return nil }
        return n
    }

    var body: some View {
        LabeledContent("Line width") {
            Menu {
                Button("Keep paragraphs") { width = .keepParagraphs }
                ForEach([72, 80, 100, 120], id: \.self) { n in
                    Button("\(n) columns") { width = .columns(n) }
                }
                Button("Custom…") {
                    custom = String(width.columnCount ?? 80)
                    editing = true
                }
            } label: {
                Text(width.columnCount.map { "\($0) columns" } ?? "Keep paragraphs")
            }
            .fixedSize()
            .accessibilityLabel("Line width")
        }
        .sheet(isPresented: $editing) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Custom line width").font(.headline)
                TextField("Columns", text: $custom)
                Text(valid == nil ? "Enter a positive whole number." : "Words and links stay intact.")
                    .foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button("Cancel") { editing = false }.keyboardShortcut(.cancelAction)
                    Button("Apply") {
                        if let valid { width = .columns(valid); editing = false }
                    }
                    .disabled(valid == nil)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding().frame(width: 310)
        }
    }
}

struct ColorFormatPicker: View {
    @Binding var format: TransformColorFormat

    var body: some View {
        Picker("Output format", selection: $format) {
            ForEach(TransformColorFormat.allCases, id: \.self) { value in
                Text(value.rawValue).tag(value)
            }
        }
        .fixedSize()
    }
}

struct TransformTextBox: View {
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading) {
            Text(title).font(.headline)
            ScrollView {
                Text(verbatim: text).font(.system(.body, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
            .background(.background, in: RoundedRectangle(cornerRadius: 6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A confirmation applies only to the exact comparison the user opened.
struct TransformReview: Equatable {
    let source: Data
    let result: Data
    let transform: Transform
    let options: TransformOptions

    init?(original: String, output: String, transform: Transform, options: TransformOptions) {
        guard !output.isEmpty, !original.utf8.elementsEqual(output.utf8) else { return nil }
        source = Data(original.utf8)
        result = Data(output.utf8)
        self.transform = transform
        self.options = options
    }
}

public struct TransformPreviewPane: View {
    private let original: String
    private let transform: Transform
    private let onUse: (String, TransformOptions) -> Void
    private let onReplace: (String) -> Void
    private let onCancel: () -> Void
    private let canPaste: Bool
    @State private var options: TransformOptions
    @State private var rendered: Preview?
    @State private var comparison: TransformReview?
    private var confirming: Bool { comparison != nil }
    @State private var submitted = false

    private struct Input: Equatable {
        let text: Data
        let transform: Transform
        let options: TransformOptions
    }

    private struct Preview {
        let input: Input
        let output: String?
        let failure: String?
    }

    private var input: Input { Input(text: Data(original.utf8), transform: transform, options: options) }

    public init(original: String, transform: Transform, options: TransformOptions,
                onUse: @escaping (String, TransformOptions) -> Void, onReplace: @escaping (String) -> Void,
                onCancel: @escaping () -> Void, canPaste: Bool = true) {
        self.original = original
        self.transform = transform
        _options = State(initialValue: options)
        self.onUse = onUse
        self.onReplace = onReplace
        self.onCancel = onCancel
        self.canPaste = canPaste
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(confirming ? "Replace stored item?" : transform.displayTitle).font(.title2.bold())
            if !confirming {
                if transform.id == BuiltinTransform.terminalLayout.id {
                    TerminalWidthPicker(width: $options.terminalWidth)
                    Text("List breaks are estimated. Check the preview before applying.")
                } else if transform.id == BuiltinTransform.colorFormat.id {
                    ColorFormatPicker(format: $options.colorFormat)
                }
            }
            TransformTextBox(title: "Original", text: original)
            if let rendered, rendered.input == input {
                if let output = rendered.output {
                    TransformTextBox(title: "Result", text: output)
                    if output.hasPrefix("device-cmyk(") {
                        Text("Approximate CMYK. No printer profile applied.").foregroundStyle(.secondary)
                    }
                    Text(confirming
                         ? "Only stored text changes. Pin, position, expiration and attached media stay the same. Nothing will be pasted."
                         : "Using the result keeps the original in History.")
                    buttons(output)
                } else {
                    Text(rendered.failure ?? "Unable to transform this item.").foregroundStyle(.red)
                    Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                }
            } else {
                ProgressView()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
            }
        }
        .padding(20).frame(minWidth: 450, idealWidth: 560, minHeight: 420, idealHeight: 520)
        .disabled(submitted)
        .onDisappear {
            comparison = nil
            rendered = nil
        }
        .task(id: input) {
            let request = input
            comparison = nil
            rendered = nil
            let result: Preview
            do {
                let output = try await TransformEngine().apply(transform, to: original, options: request.options)
                result = Preview(input: request, output: output, failure: nil)
            } catch {
                let failure = (error as? TransformFailure)?.errorDescription ?? "Invalid input. Nothing was pasted or saved."
                result = Preview(input: request, output: nil, failure: failure)
            }
            if !Task.isCancelled && request == input { rendered = result }
        }
    }

    private func buttons(_ output: String) -> some View {
        let current = TransformReview(original: original, output: output, transform: transform, options: options)
        return HStack {
            Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
            Spacer()
            if confirming {
                Button("Back") { comparison = nil }.keyboardShortcut(.defaultAction)
                Button("Replace stored item", role: .destructive) {
                    guard !submitted, rendered?.input == input, let current, comparison == current else { return }
                    submitted = true
                    comparison = nil
                    onReplace(output)
                }
            } else {
                Button("Replace stored item…") { comparison = current }
                    .disabled(current == nil)
                Button(canPaste ? "Paste result" : "Copy result") {
                    guard !submitted, !confirming, rendered?.input == input else { return }
                    submitted = true
                    onUse(output, options)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}
